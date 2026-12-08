import IOKit.hidsystem
import CoreGraphics
import Testing

@testable import ZislaKit

struct SystemAVHardwareTests {
    @Test @MainActor
    func ordinaryModifiersNeverTriggerCapsLockFeedback() throws {
        let tap = SystemAVKeyTap()
        var received: [SystemAVKey] = []
        tap.handle = { key, _, _ in received.append(key); return false }
        let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: 56, keyDown: true))
        for flags: CGEventFlags in [[], .maskShift, .maskCommand, .maskAlternate, []] {
            event.flags = flags
            #expect(!tap.process(try #require(SystemAVKeyTap.KeyEvent(.flagsChanged, event: event))))
        }
        #expect(received.isEmpty)
        event.flags = [.maskAlphaShift]
        #expect(!tap.process(try #require(SystemAVKeyTap.KeyEvent(.flagsChanged, event: event))))
        for flags: CGEventFlags in [[.maskAlphaShift, .maskShift], [.maskAlphaShift, .maskCommand], .maskAlphaShift] {
            event.flags = flags
            #expect(!tap.process(try #require(SystemAVKeyTap.KeyEvent(.flagsChanged, event: event))))
        }
        #expect(received == [.capsLock(true)])
        event.flags = [.maskShift]
        #expect(!tap.process(try #require(SystemAVKeyTap.KeyEvent(.flagsChanged, event: event))))
        #expect(received == [.capsLock(true), .capsLock(false)])
    }

    @Test
    func capsLockUsesTheActualModifierStateWhenTheKeyIsRemapped() throws {
        let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true))
        event.flags = [.maskAlphaShift]
        guard case .capsLock(true) = SystemAVKeyTap.KeyEvent(.flagsChanged, event: event) else {
            Issue.record("A remapped Caps Lock key must preserve the actual lock state")
            return
        }
        event.flags = []
        guard case .capsLock(false) = SystemAVKeyTap.KeyEvent(.flagsChanged, event: event) else {
            Issue.record("The off transition must use the current lock flag")
            return
        }
        #expect(SystemAVKeyTap.KeyEvent(.keyDown, event: event) == nil)
    }

    @Test
    func writesAllControlsAndRestoresPartialOrUnconfirmedChanges() {
        for failure in 0...2 {
            var levels = [40, 50]
            let wrote = SystemAVHardware.writeControls(
                originals: levels, targets: [60, 70], matches: ==,
                read: { index in failure == 2 && index == 1 ? nil : levels[index] },
                write: { index, value in
                    if failure == 1 && index == 1 && value == 70 { return false }
                    levels[index] = value
                    return true
                }
            )
            #expect(wrote == (failure == 0))
            #expect(levels == (failure == 0 ? [60, 70] : [40, 50]))
        }
    }

    @Test
    func changingTheDefaultDeviceRestoresThePreviousDeviceAndSkipsRemainingWrites() {
        var currentDevice = 1
        var levels = [40, 50]
        var writes = [Int]()
        let wrote = SystemAVHardware.writeControls(
            originals: levels, targets: [60, 70], isSelected: { currentDevice == 1 },
            matches: ==, read: { levels[$0] }, write: { index, value in
                levels[index] = value
                writes.append(value)
                currentDevice = 2
                return true
            }
        )
        #expect(!wrote)
        #expect(levels == [40, 50])
        #expect(writes == [60, 40])
    }

    @Test
    func microphoneActivitySkipsSelfAndKeepsUnknownDistinctFromIdle() {
        let microphoneInUse: ([UInt32], [UInt32: Bool]) -> Bool? = { objects, activity in
            SystemAVHardware.otherMicrophoneIsInUse(objects, currentPID: 42, pid: { $0 == 1 ? 42 : 101 }) { id in
                return activity[id]
            }
        }
        #expect(microphoneInUse([1], [1: true]) == false)
        #expect(microphoneInUse([1, 2], [2: false]) == false)
        #expect(microphoneInUse([1, 2], [:]) == nil)
        #expect(microphoneInUse([1, 2, 3], [3: true]) == true)
    }

    @Test
    func idleMicrophoneProcessesDoNotNeedIdentityQueries() {
        var identityReads = 0
        var stateReads = 0
        let objects = Array(UInt32(1)...100)
        for _ in 0..<120 {
            #expect(SystemAVHardware.otherMicrophoneIsInUse(objects, currentPID: 42, pid: { _ in
                identityReads += 1
                return 101
            }, running: { _ in
                stateReads += 1
                return false
            }) == false)
        }
        #expect(stateReads == 12_000)
        #expect(identityReads == 0, "Idle audio objects need no PID IPC during microphone polling")
        #expect(SystemAVHardware.otherMicrophoneIsInUse([1], currentPID: 42,
                                                        pid: { _ in nil }, running: { _ in true }) == nil)
        #expect(SystemAVHardware.otherMicrophoneIsInUse([1], currentPID: 42,
                                                        pid: { _ in 42 }, running: { _ in nil }) == false)
    }

    @Test
    func decodesOnlySupportedSystemMediaKeysAndBothTransitions() {
        func encoded(_ code: Int32, flags: Int) -> Int { Int(code) << 16 | flags }
        let media = SystemAVKey.auxiliary(subtype: 8, data: encoded(NX_KEYTYPE_SOUND_UP, flags: 0xA01))
        #expect(media?.key == .volumeUp)
        #expect(media?.down == true)
        #expect(media?.repeating == true)
        let brightness = SystemAVKey.auxiliary(subtype: 8, data: encoded(NX_KEYTYPE_BRIGHTNESS_DOWN, flags: 0xB00))
        #expect(brightness?.key == .brightnessDown)
        #expect(brightness?.down == false)
        #expect(SystemAVKey.auxiliary(subtype: 7, data: encoded(NX_KEYTYPE_SOUND_UP, flags: 0xA00)) == nil)
        #expect(SystemAVKey.auxiliary(subtype: 8, data: encoded(NX_KEYTYPE_PLAY, flags: 0xA00)) == nil)
        #expect(SystemAVKey.auxiliary(subtype: 8, data: encoded(NX_KEYTYPE_SOUND_UP, flags: 0x000)) == nil)
    }
}

struct ExternalDisplayDDCTests {
    @Test
    func acceptsOnlyAValidReplyForTheRequestedCapability() {
        let body: [UInt8] = [0x6E, 0x88, 0x02, 0x00, 0x62, 0, 1, 0, 0, 128]
        let valid = body + [body.reduce(UInt8(0x50), ^)]
        #expect(ExternalDisplayDDC.reading(valid, control: .volume)?.normalized == 0.5)
        #expect(ExternalDisplayDDC.reading(valid, control: .brightness) == nil)
        #expect(ExternalDisplayDDC.reading(Array(valid.dropLast()), control: .volume) == nil)
        #expect(ExternalDisplayDDC.reading(body + [0], control: .volume) == nil)
        for index in [3, 6, 8] {
            var unsupported = body
            unsupported[index] ^= 1
            #expect(ExternalDisplayDDC.reading(unsupported + [unsupported.reduce(UInt8(0x50), ^)], control: .volume) == nil)
        }
    }

    @Test(arguments: [false, true])
    func displayVolumeRequiresAReadableCapabilityAndAConfirmedWrite(acknowledged: Bool) {
        let code = ExternalDisplayControl.volume.rawValue
        var value: UInt8 = 40
        var packets: [[UInt8]] = []
        let exchange: ([UInt8], Bool) -> [UInt8]? = { packet, reads in
            packets.append(packet)
            if reads {
                let data: [UInt8] = [0x6E, 0x88, 0x02, 0x00, code, 0, 0, 100, 0, value]
                return data + [data.reduce(UInt8(0x50), ^)]
            }
            if acknowledged { value = packet[3] }
            return []
        }
        #expect(ExternalDisplayDDC.write(0.7, control: .brightness, exchange: exchange) == nil)
        #expect(packets == [[0x01, ExternalDisplayControl.brightness.rawValue]])
        packets.removeAll()
        #expect(ExternalDisplayDDC.write(0.7, control: .volume, exchange: exchange) == (acknowledged ? 0.7 : nil))
        #expect(packets == [[0x01, code], [0x03, code, 0, 70], [0x01, code]])
    }

    @Test
    func sendsTheExpectedVCPFramesForEachTransport() {
        #expect(ExternalDisplayDDC.request([0x01, 0x10], includesSourceAddress: true) == [0x51, 0x82, 0x01, 0x10, 0xAC])
        #expect(ExternalDisplayDDC.request([0x01, 0x10], includesSourceAddress: false) == [0x82, 0x01, 0x10, 0xFD])
        #expect(ExternalDisplayDDC.request([0x03, 0x62, 0x00, 0x64], includesSourceAddress: false) == [0x84, 0x03, 0x62, 0x00, 0x64, 0xBE])
    }

    @Test
    func skipsAmbiguousMonitorIdentityAndUsesAnExactConnectorLocation() {
        let common = ExternalDisplayDDC.Identity(vendor: 1, model: 2, serial: 0)
        let left = ExternalDisplayDDC.Identity(vendor: 1, model: 2, serial: 0, location: "IOService:/left")
        let right = ExternalDisplayDDC.Identity(vendor: 1, model: 2, serial: 0, location: "IOService:/right")
        #expect(ExternalDisplayDDC.uniqueMatches(displays: [1: common], hardware: [11: left, 12: right]).isEmpty)
        #expect(ExternalDisplayDDC.uniqueMatches(displays: [1: common, 2: left], hardware: [11: left]).isEmpty)
        #expect(ExternalDisplayDDC.uniqueMatches(displays: [1: left, 2: right], hardware: [11: left, 12: right]) == [1: 11, 2: 12])
    }
}
