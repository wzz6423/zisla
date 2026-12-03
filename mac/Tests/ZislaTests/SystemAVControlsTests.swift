import AppKit
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

@MainActor
struct SystemAVControlsTests {
    @Test(arguments: SystemAVHUDStyle.allCases)
    func supportedKeysVerifyTheDeviceAndRouteToTheSelectedHUD(style: SystemAVHUDStyle) {
        let fake = AVFixture()
        let service = fake.service()
        var settings = SystemAVControlSettings(enabled: false)
        settings.outputVolumeEnabled = true
        settings.displayBrightnessEnabled = true
        settings.replacesSystemHUD = true
        settings.hudStyle = style
        service.configure(settings)

        #expect(service.handle(.volumeUp, filtering: true))
        #expect(fake.volume?.level == 0.5625)
        #expect(service.hud == SystemAVHUD(value: .outputVolume(0.5625, muted: false), style: style, displayID: nil))

        #expect(service.handle(.brightnessDown, filtering: true))
        #expect(fake.brightness?.level == 0.4375)
        #expect(service.hud == SystemAVHUD(value: .displayBrightness(0.4375), style: style, displayID: 7))

        #expect(service.handle(.outputMute, filtering: true))
        #expect(service.hud?.value.level == 0)
        #expect(!service.handle(.outputMute, repeating: true, filtering: true))
        #expect(fake.volume?.isMuted == true)
        #expect(!service.handle(.volumeUp, filtering: true))
        #expect(fake.volume?.level == 0.5625)
        service.stop()
        #expect(service.hud == nil)
    }

    @Test
    func permissionLossFailuresAndUnsupportedDevicesLeaveSystemKeysUnclaimed() {
        let fake = AVFixture()
        fake.listening = false
        let service = fake.service()
        var settings = SystemAVControlSettings(enabled: false)
        settings.outputVolumeEnabled = true
        settings.displayBrightnessEnabled = true
        settings.replacesSystemHUD = true
        settings.capsLockHUDEnabled = true
        service.configure(settings)

        #expect(service.keyAccess == .inputMonitoringRequired)
        #expect(!service.handle(.volumeUp, filtering: true))
        #expect(fake.writeCount == 0)
        fake.listening = true
        fake.filtering = false
        service.refresh()
        #expect(service.keyAccess == .accessibilityRequired)
        #expect(fake.lastTapMode == .observing)
        #expect(!service.handle(.capsLock(true), filtering: false))
        #expect(service.hud?.value == .capsLock(true))

        fake.filtering = true
        fake.tapCreationWorks = false
        service.refresh()
        #expect(service.keyAccess == .unavailable)
        #expect(fake.lastTapMode == .observing)
        fake.tapCreationWorks = true
        service.refresh()
        #expect(service.keyAccess == .active)
        #expect(fake.lastTapMode == .filtering)
        fake.filtering = false
        #expect(!service.handle(.volumeUp, filtering: true))
        #expect(fake.writeCount == 0)
        fake.filtering = true
        fake.volume = nil
        service.clearHUD()
        #expect(!service.handle(.volumeUp, filtering: true))
        #expect(!service.handle(.brightnessUp, filtering: false))
        #expect(fake.writeCount == 0)
        fake.mutationWorks = false
        #expect(!service.handle(.brightnessUp, filtering: true))
        #expect(fake.brightness?.level == 0.5)
        #expect(service.hud == nil)
        fake.mutationWorks = true
        service.canPresentHUD = { _ in false }
        #expect(!service.handle(.brightnessUp, filtering: true))
        #expect(fake.writeCount == 1)

        service.configure(.init(enabled: false))
        #expect(service.keyAccess == .inactive)
        #expect(fake.lastTapMode == nil)
    }

    @Test
    func microphoneSwitchesTheActualDefaultDeviceAndNeverReportsFailedWritesAsMuted() {
        let fake = AVFixture()
        let service = fake.service()
        var settings = SystemAVControlSettings(enabled: false)
        settings.microphoneMuteEnabled = true
        service.configure(settings)
        #expect(fake.shortcut == settings.microphoneMuteShortcut)
        #expect(service.input?.isMuted == false)

        fake.triggerShortcut?()
        #expect(service.input?.isMuted == true)
        #expect(service.hud?.value == .microphoneMuted(true))

        fake.microphone = SystemAVInputMute(deviceID: 9, isMuted: false, canSetMute: false)
        service.refresh()
        #expect(service.input?.deviceID == 9)
        #expect(service.hud == nil)
        #expect(!service.toggleMicrophone())
        #expect(service.input?.isMuted == false)
        #expect(service.controlFailed)
        #expect(fake.inputMutations == [4])

        fake.microphone = SystemAVInputMute(deviceID: 10, isMuted: false, canSetMute: true)
        fake.microphoneReplacement = SystemAVInputMute(deviceID: 11, isMuted: false, canSetMute: true)
        #expect(!service.toggleMicrophone())
        #expect(service.input?.deviceID == 11)
        #expect(service.hud == nil)
        #expect(service.controlFailed)
        fake.microphoneReplacement = nil
        fake.triggerShortcut?()
        #expect(service.input == SystemAVInputMute(deviceID: 11, isMuted: true, canSetMute: true))
        #expect(fake.inputMutations == [4, 10, 11])
        #expect(!service.controlFailed)

        service.suspend(true)
        #expect(service.input == nil)
        #expect(service.shortcutResult == nil)
        #expect(fake.shortcut == nil)
        #expect(service.hud == nil)
        #expect(!service.toggleMicrophone())
        service.suspend(false)
        #expect(fake.shortcut == settings.microphoneMuteShortcut)
        #expect(service.input?.isMuted == true)
        #expect(service.hud == nil)

        service.configure(settings, allowsMicrophoneShortcut: false)
        #expect(service.shortcutResult == .registrationFailed)
        #expect(fake.shortcut == nil)
        #expect(service.toggleMicrophone())
        #expect(service.input?.isMuted == false)
        service.configure(.init(enabled: false))
        #expect(service.input == nil)
        #expect(service.hud == nil)
    }

    @Test
    func turningOffTheMixerClearsHardwareStateAndHotkeysUntilItIsEnabledAgain() {
        let fake = AVFixture()
        fake.cameraInUse = true
        fake.microphoneInUse = true
        let service = fake.service()
        var changes: [String] = []
        service.onUsageChange = { changes.append("\($0.id):\($1)") }
        var features = FeatureSettings(sideNoticesEnabled: true)
        service.configure(from: features)
        #expect(service.output != nil && service.brightness != nil && service.input != nil)
        #expect(fake.shortcut != nil && fake.lastTapMode == .filtering)
        #expect(service.handle(.volumeUp, filtering: true))
        #expect(service.hud != nil)
        #expect(changes == ["system-av-camera-in-use:true", "system-av-microphone-in-use:true"])

        features.volumeMixerEnabled = false
        service.configure(from: features)
        #expect(service.output == nil && service.brightness == nil && service.input == nil && service.hud == nil)
        #expect(fake.shortcut == nil && fake.lastTapMode == nil && service.keyAccess == .inactive)
        #expect(changes.suffix(2) == ["system-av-camera-in-use:false", "system-av-microphone-in-use:false"])
        let previousReadCount = fake.microphoneReads
        service.refresh()
        #expect(fake.microphoneReads == previousReadCount)
        #expect(!service.handle(.volumeUp, filtering: true))

        features.volumeMixerEnabled = true
        features.sideNoticesEnabled = false
        service.configure(from: features)
        #expect(fake.shortcut != nil && fake.lastTapMode == .filtering)
        #expect(fake.microphoneReads == previousReadCount)
        #expect(changes.count == 4)
        features.sideNoticesEnabled = true
        service.configure(from: features)
        #expect(changes.suffix(2) == ["system-av-camera-in-use:true", "system-av-microphone-in-use:true"])
    }

    @Test
    func usageNoticesAreIndependentAndOnlyAlertOncePerActivePeriod() {
        let fake = AVFixture()
        let service = fake.service()
        var changes = [String]()
        let queue = SideNoticeQueue()
        defer { queue.removeAll() }
        service.onUsageChange = { use, active in
            changes.append("\(use.id):\(active)")
            use.updateNotice(in: queue, active: active, locale: Locale(identifier: "en"))
        }
        var settings = SystemAVControlSettings(enabled: false)
        fake.cameraInUse = true
        fake.microphoneInUse = false
        settings.cameraNoticeEnabled = true
        service.configure(settings)
        service.refresh()
        #expect(changes == ["system-av-camera-in-use:true"])
        #expect(fake.microphoneReads == 0)
        #expect(SideNoticeLayoutEngine.transientCompactPresentation(for: queue.left + queue.right)?.text == "Camera in Use")
        fake.cameraInUse = nil
        service.refresh()
        fake.cameraInUse = true
        service.refresh()
        #expect(changes.count == 1)

        settings.microphoneNoticeEnabled = true
        fake.microphoneInUse = true
        service.configure(settings)
        #expect(changes.last == "system-av-microphone-in-use:true")
        #expect(SideNoticeLayoutEngine.transientCompactPresentation(for: queue.left + queue.right)?.text == "Microphone in Use")
        fake.microphoneInUse = false
        service.refresh()
        #expect(changes.last == "system-av-microphone-in-use:false")
        #expect(SideNoticeLayoutEngine.transientCompactPresentation(for: queue.left + queue.right)?.text == "Camera in Use")
        settings.cameraNoticeEnabled = false
        service.configure(settings)
        #expect(changes.last == "system-av-camera-in-use:false")
        #expect(changes.count == 4)
        #expect(SideNoticeLayoutEngine.transientCompactPresentation(for: queue.left + queue.right) == nil)
    }

    @Test
    func collapsedAndExpandedLayoutsKeepAVisibleMeterOutsideTheNotch() {
        let frame = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let screen = ScreenSnapshot(
            displayID: 1, frame: frame, visibleFrame: frame.insetBy(dx: 0, dy: 30),
            safeAreaInsets: ScreenInsets(top: 30), auxiliaryTopLeftArea: CGRect(x: 0, y: 870, width: 653, height: 30),
            auxiliaryTopRightArea: CGRect(x: 787, y: 870, width: 653, height: 30)
        )
        let layout = ScreenLayoutEngine().layout(for: screen)
        let collapsed = SystemAVHUDPlacement(layout: layout, style: .collapsed, showsLevel: true)
        let expanded = SystemAVHUDPlacement(layout: layout, style: .compactExpanded, showsLevel: true)
        #expect(collapsed.frame.height == layout.collapsedFrame.height)
        #expect(collapsed.row.maxY <= collapsed.progress?.minY ?? 0)
        #expect(collapsed.notchGap?.width == layout.centerOcclusionWidth)
        #expect(expanded.frame.height == collapsed.frame.height + VoiceRecordingIslandGeometry.transcriptRowHeight)
        #expect(expanded.row.maxY == expanded.progress?.minY)
        #expect(expanded.frame.maxY == collapsed.frame.maxY)
        let marker = SystemAVHUDPlacement.microphoneMarker(layout: layout, collapsedFrame: collapsed.frame)
        #expect(!marker.intersects(collapsed.frame))
        #expect(frame.contains(marker))
    }

    @Test
    func HUDExpiresAndASupersededPresentationCannotClearTheNextOne() async {
        let fake = AVFixture()
        let clock = AVHUDClock()
        let service = fake.service(hudSleeper: { await clock.sleep() })
        var settings = SystemAVControlSettings(enabled: false)
        settings.capsLockHUDEnabled = true
        service.configure(settings)
        #expect(!service.handle(.capsLock(true), filtering: false))
        await clock.waitForSleepCount(1)
        #expect(!service.handle(.capsLock(false), filtering: false))
        await clock.waitForSleepCount(2)
        await clock.resume(0)
        #expect(service.hud?.value == .capsLock(false))
        await clock.resume(1)
        for _ in 0..<50 where service.hud != nil {
            try? await Task.sleep(for: .milliseconds(1))
        }
        #expect(service.hud == nil)
    }
}

@MainActor
private final class AVFixture {
    var volume: SystemAVOutputLevel? = .init(deviceID: 3, level: 0.5, isMuted: false, canSetLevel: true, canSetMute: true)
    var brightness: SystemAVDisplayLevel? = .init(displayID: 7, level: 0.5, canSetLevel: true)
    var microphone: SystemAVInputMute? = .init(deviceID: 4, isMuted: false, canSetMute: true)
    var microphoneReplacement: SystemAVInputMute?
    var inputMutations: [UInt32] = []
    var cameraInUse: Bool?
    var microphoneInUse: Bool?
    var microphoneReads = 0
    var writeCount = 0
    var mutationWorks = true
    var listening = true
    var filtering = true
    var tapCreationWorks = true
    var lastTapMode: SystemAVKeyTap.Mode?
    var shortcut: VoiceInputHotkeyPreset?
    var triggerShortcut: (() -> Void)?

    func service(
        hudSleeper: @escaping @Sendable () async throws -> Void = { try await Task.sleep(for: .seconds(60)) }
    ) -> SystemAVControls {
        var hardware = SystemAVControls.Hardware()
        hardware.readOutput = { self.volume }
        hardware.setOutput = { level, id in
            self.writeCount += 1
            guard self.mutationWorks, self.volume?.deviceID == id else { return nil }
            self.volume = .init(deviceID: id, level: level, isMuted: self.volume?.isMuted, canSetLevel: true, canSetMute: true)
            return self.volume
        }
        hardware.muteOutput = { muted, id in
            guard self.mutationWorks, let volume = self.volume, volume.deviceID == id else { return nil }
            self.volume = .init(deviceID: id, level: volume.level, isMuted: muted, canSetLevel: true, canSetMute: true)
            return self.volume
        }
        hardware.readBrightness = { self.brightness }
        hardware.setBrightness = { level, displayID in
            self.writeCount += 1
            guard self.mutationWorks, self.brightness?.displayID == displayID else { return nil }
            self.brightness = .init(displayID: displayID, level: level, canSetLevel: true)
            return self.brightness
        }
        hardware.readInput = { self.microphone }
        hardware.muteInput = { muted, id in
            self.inputMutations.append(id)
            self.microphone = self.microphoneReplacement ?? .init(deviceID: id, isMuted: muted, canSetMute: true)
            return self.microphone
        }
        hardware.cameraInUse = { self.cameraInUse }
        hardware.microphoneInUse = {
            self.microphoneReads += 1
            return self.microphoneInUse
        }
        let controls = SystemAVControls(hardware: hardware, keys: .init(
            canListen: { self.listening }, canFilter: { self.filtering }, setTap: { mode, _ in
                self.lastTapMode = mode
                return mode != nil && self.tapCreationWorks
            }, setShortcut: { preset, action in
                self.shortcut = preset
                self.triggerShortcut = preset == nil ? nil : action
                return .registered
            }
        ), pollInterval: nil, hudSleeper: hudSleeper)
        controls.canPresentHUD = { _ in true }
        return controls
    }
}

private actor AVHUDClock {
    private var sleepers = [CheckedContinuation<Void, Never>]()
    private var observer: CheckedContinuation<Void, Never>?

    func sleep() async {
        await withCheckedContinuation { continuation in
            sleepers.append(continuation)
            observer?.resume()
            observer = nil
        }
    }

    func waitForSleepCount(_ count: Int) async {
        while sleepers.count < count {
            await withCheckedContinuation { observer = $0 }
        }
    }

    func resume(_ index: Int) {
        sleepers[index].resume()
    }
}
