import AppKit
import Carbon.HIToolbox
import Testing

@testable import ZislaCore
@testable import ZislaKit

@Suite(.serialized)
@MainActor
struct GlobalHotkeyManagerTests {
    @Test(arguments: VoiceInputRecognitionMode.allCases)
    func rightOptionChoosesOneModePerGesture(primary: VoiceInputRecognitionMode) {
        var settings = FeatureSettings.default
        settings.voiceLipReadingEnabled = true
        settings.voiceLipReadingDefaultMode = primary
        var starts: [VoiceInputRecognitionMode] = []
        let keys = VoiceOptionHotkeys(bindings: settings.activeVoiceInputBindings, inputMode: .toggle,
                                      onPress: { starts.append($0) }, onRelease: { Issue.record("Toggle released a hold") })
        let cases: [([UInt32], VoiceInputRecognitionMode?)] = [
            ([], primary), ([37], primary == .lipOnly ? nil : .lipOnly),
            ([46], primary == .voiceOnly ? nil : .voiceOnly),
            ([37, 46], primary == .audioAndLip ? nil : .audioAndLip),
            ([46, 37], primary == .audioAndLip ? nil : .audioAndLip),
        ]
        for (letters, expected) in cases {
            for optionFirst in [true, false] {
                starts.removeAll()
                #expect(!keys.handle(.flagsChanged, keyCode: 61, modifiers: [.rightOption]))
                for code in letters {
                    _ = keys.handle(.keyDown, keyCode: code, modifiers: [.rightOption])
                    _ = keys.handle(.keyDown, keyCode: code, modifiers: [.rightOption])
                }
                #expect(starts.isEmpty)
                if optionFirst { _ = keys.handle(.flagsChanged, keyCode: 61, modifiers: []) }
                for code in letters.reversed() {
                    _ = keys.handle(.keyUp, keyCode: code, modifiers: optionFirst ? [] : [.rightOption])
                }
                if !optionFirst { _ = keys.handle(.flagsChanged, keyCode: 61, modifiers: []) }
                #expect(starts == [expected].compactMap { $0 })
            }
        }
    }

    @Test
    func voiceOptionsIgnoreOtherChordsAndCancelCleanly() {
        var settings = FeatureSettings.default
        settings.voiceLipReadingEnabled = true
        var starts: [VoiceInputRecognitionMode] = []
        let keys = VoiceOptionHotkeys(bindings: settings.activeVoiceInputBindings, inputMode: .toggle,
                                      onPress: { starts.append($0) }, onRelease: {})
        #expect(!keys.handle(.flagsChanged, keyCode: 58, modifiers: [.leftOption]))
        #expect(!keys.handle(.keyDown, keyCode: 37, modifiers: [.leftOption]))
        #expect(!keys.handle(.flagsChanged, keyCode: 58, modifiers: []))
        #expect(!keys.handle(.flagsChanged, keyCode: 61, modifiers: [.rightOption]))
        #expect(!keys.handle(.keyDown, keyCode: 31, modifiers: [.rightOption]))
        #expect(!keys.handle(.flagsChanged, keyCode: 61, modifiers: []))
        _ = keys.handle(.flagsChanged, keyCode: 61, modifiers: [.rightOption])
        #expect(keys.handle(.keyDown, keyCode: 37, modifiers: [.rightOption]))
        _ = keys.handle(.flagsChanged, keyCode: 56, modifiers: [.rightOption, .leftShift])
        #expect(keys.handle(.keyUp, keyCode: 37, modifiers: [.rightOption]))
        _ = keys.handle(.flagsChanged, keyCode: 61, modifiers: [])
        _ = keys.handle(.flagsChanged, keyCode: 61, modifiers: [.rightOption])
        keys.cancel()
        _ = keys.handle(.flagsChanged, keyCode: 61, modifiers: [])
        #expect(starts.isEmpty)
    }

    @Test
    func pushToTalkStartsAndStopsOnlyTheResolvedChord() async throws {
        var settings = FeatureSettings.default
        settings.voiceLipReadingEnabled = true
        var starts: [VoiceInputRecognitionMode] = []
        var stops = 0
        let keys = VoiceOptionHotkeys(bindings: settings.activeVoiceInputBindings, inputMode: .pushToTalk,
                                      onPress: { starts.append($0) }, onRelease: { stops += 1 })
        _ = keys.handle(.flagsChanged, keyCode: 61, modifiers: [.rightOption])
        #expect(keys.handle(.keyDown, keyCode: 37, modifiers: [.rightOption]))
        #expect(starts.isEmpty)
        #expect(keys.handle(.keyDown, keyCode: 46, modifiers: [.rightOption]))
        #expect(starts == [.audioAndLip])
        #expect(keys.handle(.keyUp, keyCode: 37, modifiers: [.rightOption]))
        #expect(keys.handle(.keyUp, keyCode: 46, modifiers: [.rightOption]))
        _ = keys.handle(.flagsChanged, keyCode: 61, modifiers: [])
        #expect(stops == 1)
        _ = keys.handle(.flagsChanged, keyCode: 61, modifiers: [.rightOption])
        keys.cancel()
        _ = keys.handle(.flagsChanged, keyCode: 61, modifiers: [.rightOption])
        let deadline = ContinuousClock.now + .seconds(2)
        while starts != [.audioAndLip, .voiceOnly], ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(starts == [.audioAndLip, .voiceOnly])
        keys.cancel()
        keys.cancel()
        #expect(stops == 2)
    }

    @Test
    func detectsOnlyEnabledMatchingSystemShortcuts() {
        let hotkey = ClipboardPasteQueueShortcut.defaultHotkey
        let matching: [String: NSNumber] = [
            kHISymbolicHotKeyCode: NSNumber(value: hotkey.keyCode),
            kHISymbolicHotKeyModifiers: NSNumber(value: hotkey.carbonModifiers | UInt32(alphaLock)),
            kHISymbolicHotKeyEnabled: true,
        ]
        #expect(GlobalHotkeyManager.containsSystemShortcut(hotkey, in: [matching]))
        var disabled = matching
        disabled[kHISymbolicHotKeyEnabled] = false
        var differentModifiers = matching
        differentModifiers[kHISymbolicHotKeyModifiers] = NSNumber(value: cmdKey)
        var differentKey = matching
        differentKey[kHISymbolicHotKeyCode] = NSNumber(value: kVK_ANSI_R)
        #expect(!GlobalHotkeyManager.containsSystemShortcut(hotkey, in: [disabled, differentModifiers, differentKey, [:]]))
    }

    @Test
    func recordingAndEditorSuspensionComposeAndResumeTheLatestRegistration() throws {
        _ = NSApplication.shared
        let manager = GlobalHotkeyManager()
        let flags = UInt32(controlKey | optionKey | cmdKey | shiftKey)
        var count = 0
        var releases = 0
        #expect(manager.register(
            hotkey: .init(keyCode: UInt32(kVK_F17), carbonModifiers: flags, keyDisplayName: "F17"),
            onKeyDown: { count += 1 }, onKeyUp: { releases += 1 }
        ) == .registered)
        defer { manager.unregister() }
        try sendHotkeyPressed(keyCode: UInt32(kVK_F17), modifiers: flags)
        let owner = GlobalHotkeyManager.beginRecording()
        #expect(manager.isSuspended)
        #expect(!manager.hasActiveRegistration)
        #expect(releases == 1)
        let nested = GlobalHotkeyManager.beginRecording()
        manager.setSuspended(true, reason: "editor")
        #expect(manager.register(keyCode: UInt32(kVK_F18), modifiers: flags, action: { count += 10 }) == .registered)
        GlobalHotkeyManager.endRecording(owner)
        GlobalHotkeyManager.endRecording(nested)
        #expect(manager.isSuspended)
        #expect(count == 1)
        manager.setSuspended(false, reason: "editor")
        #expect(!manager.isSuspended)
        #expect(manager.hasActiveRegistration)
        try sendHotkeyPressed(keyCode: UInt32(kVK_F18), modifiers: flags)
        #expect(count == 11)
    }

    @Test
    func carbonHandlersForwardEventsToTheMatchingManager() throws {
        _ = NSApplication.shared
        let firstManager = GlobalHotkeyManager()
        let secondManager = GlobalHotkeyManager()
        let modifiers = UInt32(controlKey | optionKey | cmdKey | shiftKey)
        let firstKeyCode = UInt32(kVK_F17)
        let secondKeyCode = UInt32(kVK_F18)
        var firstPressCount = 0
        var secondPressCount = 0

        let firstResult = firstManager.register(
            keyCode: firstKeyCode,
            modifiers: modifiers,
            action: { firstPressCount += 1 }
        )
        let secondResult = secondManager.register(
            keyCode: secondKeyCode,
            modifiers: modifiers,
            action: { secondPressCount += 1 }
        )
        defer {
            secondManager.unregister()
            firstManager.unregister()
        }

        #expect(firstResult == .registered)
        #expect(secondResult == .registered)
        guard firstResult == .registered, secondResult == .registered else { return }

        try sendHotkeyPressed(keyCode: firstKeyCode, modifiers: modifiers)
        #expect(firstPressCount == 1)
        #expect(secondPressCount == 0)

        try sendHotkeyPressed(keyCode: secondKeyCode, modifiers: modifiers)
        #expect(firstPressCount == 1)
        #expect(secondPressCount == 1)
    }

    @Test
    func carbonModifiersIgnoreFlagsThatAreNotPartOfACombination() {
        #expect(GlobalHotkeyManager.carbonModifiers(from: []) == 0)
        #expect(GlobalHotkeyManager.carbonModifiers(from: .control) == UInt32(controlKey))
        #expect(
            GlobalHotkeyManager.carbonModifiers(from: [.command, .shift, .option, .control])
                == UInt32(cmdKey | shiftKey | optionKey | controlKey)
        )
        // Caps lock, Fn and the numeric pad ride along in NSEvent.modifierFlags; letting them through
        // would make the polled comparison miss the registered combination.
        #expect(
            GlobalHotkeyManager.carbonModifiers(from: [.control, .capsLock, .function, .numericPad])
                == UInt32(controlKey)
        )
    }

    @Test
    func flagsChangedTracksRightOptionWithoutGlobalKeyState() {
        let rightOption = VoiceInputModifier.rightOption
        var modifierSides = GlobalHotkeyManager.modifierSides(
            afterFlagsChangedFor: rightOption.keyCode,
            flags: .maskAlternate,
            from: []
        )
        #expect(modifierSides == [rightOption])

        modifierSides = GlobalHotkeyManager.modifierSides(
            afterFlagsChangedFor: rightOption.keyCode,
            flags: [],
            from: modifierSides
        )
        #expect(modifierSides.isEmpty)

        modifierSides = GlobalHotkeyManager.modifierSides(
            afterFlagsChangedFor: rightOption.keyCode,
            flags: .maskAlternate,
            from: [.leftOption]
        )
        #expect(modifierSides == [.leftOption, rightOption])

        modifierSides = GlobalHotkeyManager.modifierSides(
            afterFlagsChangedFor: rightOption.keyCode,
            flags: .maskAlternate,
            from: modifierSides
        )
        #expect(modifierSides == [.leftOption])
    }

    @Test
    func flagsChangedUsesPhysicalModifierBitsWhenAvailable() {
        let rightOption = VoiceInputModifier.rightOption
        let rightOptionFlags = CGEventFlags(rawValue: 0x40 | 0x0008_0000)

        #expect(
            GlobalHotkeyManager.modifierSides(from: rightOptionFlags) == [rightOption]
        )
        #expect(
            GlobalHotkeyManager.modifierSides(
                afterFlagsChangedFor: rightOption.keyCode,
                flags: rightOptionFlags,
                from: [.leftOption]
            ) == [rightOption]
        )
        #expect(
            GlobalHotkeyManager.modifierSides(
                afterFlagsChangedFor: rightOption.keyCode,
                flags: [],
                from: [rightOption]
            ).isEmpty
        )
    }

    @Test
    func observedControlHoldPassesThroughAndEndsAsSoonAsAnotherKeyJoins() {
        let control = VoiceInputModifier.leftControl
        let shortcut = VoiceInputHotkeyPreset(keyCode: control.keyCode, carbonModifiers: control.carbonModifier,
                                              keyDisplayName: control.displayName, modifierSides: [control])
        let manager = GlobalHotkeyManager(observeModifierHold: true)
        var edges: [Bool] = []
        manager.onKeyDown = { edges.append(true) }
        manager.onKeyUp = { edges.append(false) }
        func send(_ type: CGEventType, _ key: UInt32, _ flags: CGEventFlags) {
            #expect(!manager.handleSideSpecificEvent(shortcut, type: type, keyCode: key, flags: flags))
        }

        send(.flagsChanged, control.keyCode, .maskControl)
        #expect(edges == [true])
        send(.keyDown, UInt32(kVK_ANSI_1), .maskControl)
        #expect(edges == [true, false])
        send(.keyUp, UInt32(kVK_ANSI_1), .maskControl)
        send(.flagsChanged, control.keyCode, [])
        #expect(edges == [true, false], "Releasing a chord must not rearm the timer")

        send(.flagsChanged, control.keyCode, .maskControl)
        send(.flagsChanged, UInt32(kVK_Shift), [.maskControl, .maskShift])
        #expect(edges == [true, false, true, false])
        send(.flagsChanged, UInt32(kVK_Shift), .maskControl)
        send(.flagsChanged, control.keyCode, [])
        send(.flagsChanged, control.keyCode, .maskControl)
        send(.flagsChanged, control.keyCode, [])
        #expect(edges == [true, false, true, false, true, false])
    }

    @Test
    func modifierOnlyHotkeySuppressesOnlyItsMatchedPressAndRelease() {
        let rightOption = VoiceInputModifier.rightOption
        let hotkey = VoiceInputHotkeyPreset(
            keyCode: rightOption.keyCode,
            carbonModifiers: rightOption.carbonModifier,
            keyDisplayName: "R⌥",
            modifierSides: [rightOption]
        )

        #expect(GlobalHotkeyManager.shouldSuppressModifierOnlyEvent(
            hotkey: hotkey,
            hotkeyIsPressed: false,
            keyCode: rightOption.keyCode,
            modifierSides: [rightOption]
        ))
        #expect(GlobalHotkeyManager.shouldSuppressModifierOnlyEvent(
            hotkey: hotkey,
            hotkeyIsPressed: true,
            keyCode: rightOption.keyCode,
            modifierSides: []
        ))
        #expect(!GlobalHotkeyManager.shouldSuppressModifierOnlyEvent(
            hotkey: hotkey,
            hotkeyIsPressed: false,
            keyCode: VoiceInputModifier.leftOption.keyCode,
            modifierSides: [.leftOption]
        ))
        #expect(!GlobalHotkeyManager.shouldSuppressModifierOnlyEvent(
            hotkey: hotkey,
            hotkeyIsPressed: false,
            keyCode: rightOption.keyCode,
            modifierSides: [.leftOption, .rightOption]
        ))
    }

    @Test
    func sideSpecificEventTapPortIsInvalidatedOnUnregister() throws {
        let tracker = PortInvalidationTracker()
        let port = try makeTrackedMachPort(tracker: tracker)
        defer { CFMachPortInvalidate(port) }

        var enableCalls: [Bool] = []
        let manager = makeSideSpecificManager(port: port, setEventTapEnabled: { tappedPort, enabled in
            #expect(tappedPort === port)
            if !enabled { #expect(CFMachPortIsValid(tappedPort)) }
            enableCalls.append(enabled)
        })
        let hotkey = makeSideSpecificHotkey()
        #expect(hotkey.requiresInputMonitoring)
        #expect(manager.register(hotkey: hotkey, onKeyDown: {}, onKeyUp: {}) == .registered)
        #expect(CFMachPortIsValid(port))
        #expect(tracker.invalidationCount == 0)

        manager.unregister()

        #expect(!CFMachPortIsValid(port))
        #expect(tracker.invalidationCount == 1)
        #expect(enableCalls == [true, false])
    }

    @Test
    func sideSpecificEventTapPortIsInvalidatedOnSuspend() throws {
        let tracker = PortInvalidationTracker()
        let port = try makeTrackedMachPort(tracker: tracker)
        defer { CFMachPortInvalidate(port) }

        var enableCalls: [Bool] = []
        let manager = makeSideSpecificManager(port: port, setEventTapEnabled: { tappedPort, enabled in
            #expect(tappedPort === port)
            if !enabled { #expect(CFMachPortIsValid(tappedPort)) }
            enableCalls.append(enabled)
        })
        let hotkey = makeSideSpecificHotkey()
        #expect(hotkey.requiresInputMonitoring)
        #expect(manager.register(hotkey: hotkey, onKeyDown: {}, onKeyUp: {}) == .registered)

        manager.setSuspended(true, reason: "recording")

        #expect(!CFMachPortIsValid(port))
        #expect(tracker.invalidationCount == 1)
        #expect(enableCalls == [true, false])
    }

    @Test
    func sideSpecificEventTapPortIsInvalidatedOnDeinit() throws {
        let tracker = PortInvalidationTracker()
        let port = try makeTrackedMachPort(tracker: tracker)
        defer { CFMachPortInvalidate(port) }

        var enableCalls: [Bool] = []
        do {
            let manager = makeSideSpecificManager(port: port, setEventTapEnabled: { tappedPort, enabled in
                #expect(tappedPort === port)
                if !enabled { #expect(CFMachPortIsValid(tappedPort)) }
                enableCalls.append(enabled)
            })
            let hotkey = makeSideSpecificHotkey()
            #expect(hotkey.requiresInputMonitoring)
            #expect(manager.register(hotkey: hotkey, onKeyDown: {}, onKeyUp: {}) == .registered)
            #expect(CFMachPortIsValid(port))
        }

        #expect(!CFMachPortIsValid(port))
        #expect(tracker.invalidationCount == 1)
        #expect(enableCalls == [true, false])
    }

    @Test
    func sideSpecificEventTapPortIsInvalidatedWhenRunLoopSourceCreationFails() throws {
        let tracker = PortInvalidationTracker()
        let port = try makeTrackedMachPort(tracker: tracker)
        defer { CFMachPortInvalidate(port) }

        var enableCalls: [Bool] = []
        let manager = makeSideSpecificManager(
            port: port,
            makeRunLoopSource: { _ in nil },
            setEventTapEnabled: { _, enabled in enableCalls.append(enabled) }
        )
        let hotkey = makeSideSpecificHotkey()
        #expect(hotkey.requiresInputMonitoring)
        let result = manager.register(hotkey: hotkey, onKeyDown: {}, onKeyUp: {})

        #expect(result == .registrationFailed)
        #expect(!manager.hasActiveRegistration)
        #expect(!CFMachPortIsValid(port))
        #expect(tracker.invalidationCount == 1)
        #expect(enableCalls.isEmpty)
    }

    @Test(arguments: [VoiceInputMode.toggle, .pushToTalk])
    func rightOptionTranslationBindingsDispatchTranslatesFlag(inputMode: VoiceInputMode) throws {
        var settings = FeatureSettings.default
        settings.voiceLipReadingEnabled = true
        settings.voiceTranslationEnabled = true
        let rightOptionT = VoiceInputHotkeyPreset(
            keyCode: 17,
            carbonModifiers: 0,
            keyDisplayName: "T",
            modifierSides: [.rightOption]
        )
        settings.voiceTranslationHotkey = rightOptionT
        let bindings = settings.activeVoiceInputBindings.filter { $0.hotkey.voiceOptionKeys != nil }
        #expect(bindings.contains { $0.translates && $0.hotkey == rightOptionT })

        var dispatched: [VoiceInputBinding] = []
        var releases = 0
        let tracker = PortInvalidationTracker()
        let port = try makeTrackedMachPort(tracker: tracker)
        defer { CFMachPortInvalidate(port) }
        let manager = makeSideSpecificManager(port: port)
        defer { manager.unregister() }

        let result = manager.registerVoiceOptions(
            bindings,
            inputMode: inputMode,
            onPressBinding: { dispatched.append($0) },
            onRelease: { releases += 1 }
        )
        #expect(result == .registered)

        let rightOptionFlags = CGEventFlags(rawValue: 0x40 | 0x0008_0000)
        _ = manager.handleSideSpecificEvent(.rightOption, type: .flagsChanged, keyCode: 61, flags: rightOptionFlags)
        #expect(manager.handleSideSpecificEvent(.rightOption, type: .keyDown, keyCode: 17, flags: rightOptionFlags))
        #expect(manager.handleSideSpecificEvent(.rightOption, type: .keyUp, keyCode: 17, flags: rightOptionFlags))
        _ = manager.handleSideSpecificEvent(.rightOption, type: .flagsChanged, keyCode: 61, flags: [])

        #expect(dispatched.count == 1)
        #expect(dispatched.first?.translates == true)
        #expect(dispatched.first?.hotkey == rightOptionT)
        #expect(releases == (inputMode == .pushToTalk ? 1 : 0))
    }

    @Test
    func registerVoiceOptionsSupportsCompoundRightOptionTranslationChord() throws {
        let compound = VoiceInputHotkeyPreset(
            keyCode: 37,
            carbonModifiers: 0,
            keyDisplayName: "L + T",
            modifierSides: [.rightOption],
            additionalKeyCode: 17
        )
        let bindings = [
            VoiceInputBinding(label: "语音输入", hotkey: .rightOption, mode: .voiceOnly),
            VoiceInputBinding(label: "语音直译快捷键", hotkey: compound, mode: .voiceOnly, translates: true),
        ]
        var dispatched: [VoiceInputBinding] = []
        let tracker = PortInvalidationTracker()
        let port = try makeTrackedMachPort(tracker: tracker)
        defer { CFMachPortInvalidate(port) }
        let manager = makeSideSpecificManager(port: port)
        defer { manager.unregister() }

        #expect(manager.register(hotkey: compound, onKeyDown: {}, onKeyUp: {}) == .registrationFailed)
        #expect(manager.registerVoiceOptions(
            bindings,
            inputMode: .toggle,
            onPressBinding: { dispatched.append($0) },
            onRelease: {}
        ) == .registered)

        let rightOptionFlags = CGEventFlags(rawValue: 0x40 | 0x0008_0000)
        _ = manager.handleSideSpecificEvent(.rightOption, type: .flagsChanged, keyCode: 61, flags: rightOptionFlags)
        #expect(manager.handleSideSpecificEvent(.rightOption, type: .keyDown, keyCode: 37, flags: rightOptionFlags))
        #expect(manager.handleSideSpecificEvent(.rightOption, type: .keyDown, keyCode: 17, flags: rightOptionFlags))
        #expect(manager.handleSideSpecificEvent(.rightOption, type: .keyUp, keyCode: 17, flags: rightOptionFlags))
        #expect(manager.handleSideSpecificEvent(.rightOption, type: .keyUp, keyCode: 37, flags: rightOptionFlags))
        _ = manager.handleSideSpecificEvent(.rightOption, type: .flagsChanged, keyCode: 61, flags: [])

        #expect(dispatched.count == 1)
        #expect(dispatched.first?.translates == true)
        #expect(dispatched.first?.hotkey == compound)
    }

    private func makeSideSpecificHotkey() -> VoiceInputHotkeyPreset {
        let rightOption = VoiceInputModifier.rightOption
        return VoiceInputHotkeyPreset(
            keyCode: rightOption.keyCode,
            carbonModifiers: rightOption.carbonModifier,
            keyDisplayName: "R⌥",
            modifierSides: [rightOption]
        )
    }

    private func makeSideSpecificManager(
        port: CFMachPort,
        makeRunLoopSource: @escaping (CFMachPort) -> CFRunLoopSource? = {
            CFMachPortCreateRunLoopSource(kCFAllocatorDefault, $0, 0)
        },
        setEventTapEnabled: @escaping (CFMachPort, Bool) -> Void = { _, _ in }
    ) -> GlobalHotkeyManager {
        GlobalHotkeyManager(
            hasInputMonitoringAccess: { true },
            makeSideSpecificEventTap: { _, _ in (port, true) },
            makeEventTapRunLoopSource: makeRunLoopSource,
            setEventTapEnabled: setEventTapEnabled
        )
    }

    private func makeTrackedMachPort(tracker: PortInvalidationTracker) throws -> CFMachPort {
        var context = CFMachPortContext(
            version: 0,
            info: Unmanaged.passRetained(tracker).toOpaque(),
            retain: { pointer in
                guard let pointer else { return nil }
                _ = Unmanaged<PortInvalidationTracker>.fromOpaque(pointer).retain()
                return UnsafeRawPointer(pointer)
            },
            release: { pointer in
                guard let pointer else { return }
                Unmanaged<PortInvalidationTracker>.fromOpaque(pointer).release()
            },
            copyDescription: nil
        )
        // Balance the initial passRetained whether CFMachPortCreate retains the context or returns nil.
        defer { Unmanaged<PortInvalidationTracker>.fromOpaque(context.info!).release() }
        let port = try #require(
            CFMachPortCreate(kCFAllocatorDefault, { _, _, _, _ in }, &context, nil)
        )
        CFMachPortSetInvalidationCallBack(port) { _, info in
            guard let info else { return }
            Unmanaged<PortInvalidationTracker>.fromOpaque(info).takeUnretainedValue().invalidationCount += 1
        }
        return port
    }

    private func sendHotkeyPressed(keyCode: UInt32, modifiers: UInt32) throws {
        var createdEvent: EventRef?
        let createResult = CreateEvent(
            nil,
            OSType(kEventClassKeyboard),
            UInt32(kEventHotKeyPressed),
            0,
            0,
            &createdEvent
        )
        #expect(createResult == noErr)
        let event = try #require(createdEvent)
        defer { ReleaseEvent(event) }

        var hotkeyID = EventHotKeyID(
            signature: OSType(0x4F524254),
            id: (keyCode << 16) | (modifiers & 0xFFFF)
        )
        let parameterResult = withUnsafePointer(to: &hotkeyID) { pointer in
            SetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                MemoryLayout<EventHotKeyID>.size,
                pointer
            )
        }
        #expect(parameterResult == noErr)
        guard parameterResult == noErr else { return }

        #expect(SendEventToEventTarget(event, GetApplicationEventTarget()) == noErr)
    }
}

private final class PortInvalidationTracker {
    var invalidationCount = 0
}
