import AppKit
import SwiftUI
import Testing
import ZislaCore
@testable import ZislaKit

@testable import Zisla

@MainActor
struct SystemAVControlsTests {
    @Test
    func hardwareStateChangesUseTheSameIslandFeedbackWithoutDedicatedKeys() {
        let fake = AVFixture()
        let service = fake.service()
        var settings = SystemAVControlSettings(enabled: false)
        settings.keyboardBacklightHUDEnabled = true
        settings.capsLockHUDEnabled = true
        service.configure(settings)
        #expect(service.hud == nil)
        fake.backlight = 0.75
        service.refresh()
        #expect(service.hud?.value == .keyboardBacklight(0.75))
        fake.capsLock = true
        service.refresh()
        #expect(service.hud?.value == .capsLock(true))
        service.clearHUD()
        service.refresh()
        #expect(service.hud == nil)
        fake.backlight = nil
        service.refresh()
        #expect(service.hud == nil)
        service.suspend(true)
        fake.backlight = 0.25
        fake.capsLock = false
        service.refresh()
        service.suspend(false)
        #expect(service.hud == nil)
        settings.keyboardBacklightHUDEnabled = false
        settings.capsLockHUDEnabled = false
        service.configure(settings)
        fake.backlight = 1
        fake.capsLock = true
        service.refresh()
        #expect(service.hud == nil)
        service.stop()
    }

    @Test
    func microphoneMeterOnlyCapturesOnThePageWithPermissionAndDropsLateFrames() async throws {
        let fake = AVFixture()
        let capture = AVMeterCapture()
        let spectrum = AudioSpectrumService(capture: capture, now: { 0 }, scheduleAudibilityCheck: { _ in {} })
        let service = fake.service(microphoneSpectrum: spectrum)
        var settings = SystemAVControlSettings(enabled: false)
        settings.microphoneMuteEnabled = true
        service.configure(settings)
        #expect(!capture.active)
        service.setMicrophoneMeterVisible(true)
        #expect(!capture.active)
        fake.microphoneAuthorized = true
        service.refresh()
        #expect(capture.active)
        let silentImage = try #require(ImageRenderer(content: MicrophoneLevelMeterView(spectrum: spectrum)).nsImage?.tiffRepresentation)
        capture.emit?(.init(levels: Array(repeating: 0.7, count: 7), rootMeanSquare: 0.3))
        await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        #expect(spectrum.levels.contains { $0 > 0 })
        #expect(spectrum.rootMeanSquare == 0.3)
        let speakingImage = try #require(ImageRenderer(content: MicrophoneLevelMeterView(spectrum: spectrum)).nsImage?.tiffRepresentation)
        #expect(speakingImage != silentImage, "Incoming microphone loudness must change the filled meter ticks")
        fake.microphoneAuthorized = false
        service.refresh()
        #expect(!capture.active)
        let oldFrame = capture.emit
        oldFrame?(.init(levels: Array(repeating: 1, count: 7), rootMeanSquare: 1))
        await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        #expect(spectrum.levels.allSatisfy { $0 == 0 })
        #expect(spectrum.rootMeanSquare == 0)
        fake.microphoneAuthorized = true
        service.refresh()
        #expect(capture.active)
        #expect(service.toggleMicrophone())
        #expect(!capture.active)
        #expect(service.toggleMicrophone())
        #expect(capture.active)
        service.setMicrophoneMeterVisible(false)
        #expect(!capture.active)
        service.setMicrophoneMeterVisible(true)
        #expect(capture.active)
        service.suspend(true)
        #expect(!capture.active)
        service.suspend(false)
        #expect(capture.active)
        settings.microphoneMuteEnabled = false
        service.configure(settings)
        #expect(!capture.active)
        service.stop()
    }

    @Test
    func failedMicrophoneCaptureClearsTheMeterAndCanRestart() async throws {
        let fake = AVFixture()
        fake.microphoneAuthorized = true
        let capture = AVMeterCapture()
        let spectrum = AudioSpectrumService(capture: capture, now: { 0 }, scheduleAudibilityCheck: { _ in {} })
        let service = fake.service(microphoneSpectrum: spectrum)
        var settings = SystemAVControlSettings(enabled: false)
        settings.microphoneMuteEnabled = true
        service.configure(settings)
        service.setMicrophoneMeterVisible(true)
        let silentImage = try #require(ImageRenderer(content: MicrophoneLevelMeterView(spectrum: spectrum)).nsImage?.tiffRepresentation)
        capture.fail?()
        await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        #expect(spectrum.levels.allSatisfy { $0 == 0 })
        #expect(spectrum.rootMeanSquare == 0)
        #expect(!spectrum.isAudible)
        #expect(spectrum.captureFailed)
        let failedImage = try #require(ImageRenderer(content: MicrophoneLevelMeterView(spectrum: spectrum)).nsImage?.tiffRepresentation)
        #expect(failedImage != silentImage, "A failed input must show its error instead of a silent live meter")
        let starts = capture.starts
        service.refresh()
        #expect(capture.starts == starts + 1)
        #expect(!spectrum.captureFailed)
        service.stop()
        #expect(!capture.active)
    }

    @Test(arguments: [CGFloat(141), 440])
    func microphoneTicksFollowLoudnessAndKeepUnreachedTicksGray(width: CGFloat) async throws {
        let capture = AVMeterCapture()
        let spectrum = AudioSpectrumService(capture: capture, now: { 0 }, scheduleAudibilityCheck: { _ in {} })
        spectrum.startMonitoring(hasActivePlayback: true)
        defer { spectrum.stop() }

        func render() throws -> NSBitmapImageRep {
            let image = try #require(ImageRenderer(content: MicrophoneLevelMeterView(spectrum: spectrum)
                    .frame(width: width)
                    .environment(\.colorScheme, .dark)).nsImage)
            let data = try #require(image.tiffRepresentation)
            return try #require(NSBitmapImageRep(data: data))
        }
        func tickWidths(_ image: NSBitmapImageRep, greenOnly: Bool = false) throws -> [CGFloat] {
            var widths: [CGFloat] = []
            var run = 0
            for x in 0..<image.pixelsWide {
                let color = try #require(image.colorAt(x: x, y: image.pixelsHigh / 2)?.usingColorSpace(.deviceRGB))
                let green = color.greenComponent > color.redComponent + 0.1
                    && color.greenComponent > color.blueComponent + 0.1
                if greenOnly ? green : color.alphaComponent > 0 {
                    run += 1
                } else if run > 0 {
                    widths.append(CGFloat(run) * width / CGFloat(image.pixelsWide))
                    run = 0
                }
            }
            if run > 0 { widths.append(CGFloat(run) * width / CGFloat(image.pixelsWide)) }
            return widths
        }

        let silent = try render()
        let ticks = try tickWidths(silent)
        let segmentCount = ticks.count
        #expect(segmentCount >= Int(width / 6), "Wider meters add ticks instead of stretching them")
        #expect(ticks.allSatisfy { $0 > 0 && $0 <= 4 }, "Ticks remain narrow, including pixel rounding")
        #expect(try tickWidths(silent, greenOnly: true).isEmpty)
        let silentTick = try #require(silent.colorAt(x: 1, y: silent.pixelsHigh / 2)?.usingColorSpace(.deviceRGB))
        #expect(silentTick.alphaComponent > 0, "Unreached ticks remain visible instead of disappearing")
        let lastTick = try #require(silent.colorAt(x: silent.pixelsWide - 2, y: silent.pixelsHigh / 2))
        #expect(lastTick.alphaComponent > 0, "The ticks fill the available meter width")
        capture.emit?(.init(levels: Array(repeating: 1, count: 7), rootMeanSquare: 0.01))
        await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        let quiet = try tickWidths(render(), greenOnly: true).count
        #expect(quiet == Int((Double(segmentCount) * 20 / 54).rounded(.up)))
        capture.emit?(.init(levels: Array(repeating: 0, count: 7), rootMeanSquare: 0.2))
        await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        let loud = try tickWidths(render(), greenOnly: true).count
        #expect(loud > quiet && loud < segmentCount, "Loudness must fill more ticks even when frequency bands fall")
        capture.emit?(.init(levels: nil, rootMeanSquare: 0.01))
        await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        #expect(try tickWidths(render(), greenOnly: true).count == quiet, "Quieter speech must shorten the filled bar immediately")
        for value in [Float.zero, -.infinity, .nan, -0.5] {
            #expect(MicrophoneLevelMeterView.activeSegmentCount(for: value, segmentCount: segmentCount) == 0)
        }
        #expect(MicrophoneLevelMeterView.activeSegmentCount(for: 0.001, segmentCount: segmentCount) == 0)
        #expect(MicrophoneLevelMeterView.activeSegmentCount(for: 0.1, segmentCount: segmentCount)
            == Int((Double(segmentCount) * 40 / 54).rounded(.up)))
        #expect(MicrophoneLevelMeterView.activeSegmentCount(for: 1, segmentCount: segmentCount) == segmentCount)
    }

    @Test(arguments: [CGFloat(400), 752], ["unmuted", "muted", "readOnly", "missing"])
    func microphoneRowFillsTheAvailableWidthAndUsesOnlyAnIconAction(width: CGFloat, state: String) async throws {
        let fake = AVFixture()
        fake.microphone = state == "missing" ? nil : .init(deviceID: 4, isMuted: state == "muted", canSetMute: state != "readOnly")
        let spectrum = AudioSpectrumService(capture: AVMeterCapture(), now: { 0 }, scheduleAudibilityCheck: { _ in {} })
        let service = fake.service(microphoneSpectrum: spectrum)
        defer { service.stop() }
        var settings = SystemAVControlSettings(enabled: false)
        settings.microphoneMuteEnabled = true
        service.configure(settings)
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let host = NSHostingView(rootView: SystemAVControlsView(service: service, settings: settings)
            .environment(\.locale, AppLocalization.currentLanguage.locale))
        host.sizingOptions = []
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: width, height: 80),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        func settle() async {
            for _ in 0..<3 {
                host.layoutSubtreeIfNeeded()
                await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
            }
        }
        func element(_ key: String) -> NSObject? {
            let label = AppLocalization.text(key)
            var visited = Set<ObjectIdentifier>()
            func find(_ object: NSObject) -> NSObject? {
                guard visited.insert(ObjectIdentifier(object)).inserted else { return nil }
                for attribute in ["accessibilityLabel", "accessibilityValue"] where object.responds(to: NSSelectorFromString(attribute)) {
                    if object.value(forKey: attribute) as? String == label { return object }
                }
                if object.responds(to: NSSelectorFromString("accessibilityChildren")) {
                    for child in object.value(forKey: "accessibilityChildren") as? [NSObject] ?? [] {
                        if let result = find(child) { return result }
                    }
                }
                return nil
            }
            return find(host)
        }
        await settle()
        #expect(element("已开启") == nil && element("已关闭") == nil, "The action icon conveys mute state without a second status label")
        let meter = try #require(element("麦克风输入音量") as? any NSAccessibilityElementProtocol)
        let meterFrame = meter.accessibilityFrame()
        if state == "missing" {
            #expect(element("当前设备不支持") != nil)
            #expect(element("静音") == nil && element("取消静音") == nil)
        } else {
            let button = try #require(element(state == "muted" ? "取消静音" : "静音"))
            let buttonFrame = try #require(button as? any NSAccessibilityElementProtocol).accessibilityFrame()
            // Accessibility reports symbol ink bounds rather than the 26-point action frame.
            #expect(buttonFrame.width <= 26 && buttonFrame.height <= 22)
            #expect(abs(buttonFrame.midX - (window.frame.maxX - 25)) < 1, "The icon stays centered in the trailing action")
            #expect(abs(meterFrame.midY - buttonFrame.midY) < 1)
            #expect(buttonFrame.midX - 13 - meterFrame.maxX <= 13, "The meter reaches the action without a blank spacer")
            #expect(meterFrame.width > width - 255, "The meter receives the row's remaining width")
            #expect(button.value(forKey: "accessibilityEnabled") as? Bool == (state != "readOnly"))
            if state != "readOnly" {
                let press = NSSelectorFromString("accessibilityPerformPress")
                try #require(button.responds(to: press))
                _ = button.perform(press)
                await settle()
                #expect(service.input?.isMuted == (state != "muted"))
                #expect(element(state == "muted" ? "静音" : "取消静音") != nil)
                #expect(fake.inputMutations == [4])
            }
        }
        #expect(window.frame.contains(meterFrame))
        #expect(!window.isVisible)
    }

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
        #expect(service.hud == SystemAVHUD(value: .outputVolume(0.5625, muted: false), style: style, displayID: nil, createdAt: fake.now))

        #expect(service.handle(.brightnessDown, filtering: true))
        #expect(fake.brightness?.level == 0.4375)
        #expect(service.hud == SystemAVHUD(value: .displayBrightness(0.4375), style: style, displayID: 7, createdAt: fake.now))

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

    @Test(arguments: [false, true])
    func microphoneMuteUsesTheTransientCategoryPriority(aiFirst: Bool) {
        var settings = FeatureSettings(collapsedIslandBubblesEnabled: true)
        settings.compactStatusPriority = aiFirst ? [.aiActivity, .transient] : [.transient, .aiActivity]
        let notice = IslandNotice(id: "ai-active-mute-priority", title: "AI")
        #expect(SystemAVHUD.isSelected(createdAt: .now, notices: [notice], settings: settings,
                                       systemMonitorAvailable: false) == !aiFirst)
    }

    @Test
    func microphoneMuteHintExpiresAndReappearsWhenAnotherAppUsesTheMicrophone() async throws {
        let fake = AVFixture()
        let clock = AVHUDClock()
        let service = fake.service(hudSleeper: { await clock.sleep() })
        let fixture = try StatusIconDestinationIntegrationTests.IconFixture(edge: .top)
        defer { fixture.close() }
        fixture.reducesMotion = true
        fixture.settings.settings.islandPlacement.mode = .camera
        fixture.settings.settings.collapsedIslandBubblesEnabled = true
        fixture.presenter.setScreenLocked(false)
        var settings = SystemAVControlSettings(enabled: false)
        settings.microphoneMuteEnabled = true
        settings.microphoneNoticeEnabled = true
        service.configure(settings)
        let binding = service.$hud.sink { hud in
            let mutedDisplayID = hud?.value == .microphoneMuted(true) ? fixture.screen.displayID : nil
            fixture.presenter.setSystemAVHUDDisplayID(nil, microphoneMutedOn: mutedDisplayID)
        }
        defer { binding.cancel(); service.clearHUD() }

        #expect(service.hud == nil)
        #expect(service.toggleMicrophone())
        await clock.waitForSleepCount(1)
        let host = try #require(NSApp.windows.compactMap {
            $0.contentView as? NSHostingView<AppLanguageEnvironment<CompactStatusBarView>>
        }.first { $0.rootView.content.settingsStore === fixture.settings })
        let state = host.rootView.content.displayState
        #expect(service.input?.isMuted == true && state.bubbles.map(\.id) == [CollapsedIslandBubbles.microphoneMuteID])
        #expect(state.bubbles.first?.presentation.priority == .transient)
        await clock.resume(0)
        let deadline = ContinuousClock.now + .seconds(1)
        while service.hud != nil, ContinuousClock.now < deadline { await Task.yield() }
        #expect(service.hud == nil && state.bubbles.isEmpty)
        #expect(service.input?.isMuted == true)
        service.refresh()
        #expect(service.hud == nil && state.bubbles.isEmpty)

        fake.microphoneInUse = true
        service.refresh()
        await clock.waitForSleepCount(2)
        #expect(service.hud?.value == .microphoneMuted(true))
        #expect(state.bubbles.map(\.id) == [CollapsedIslandBubbles.microphoneMuteID])
        await clock.resume(1)
        while service.hud != nil, ContinuousClock.now < deadline { await Task.yield() }
        #expect(service.hud == nil && state.bubbles.isEmpty)
        #expect(service.input?.isMuted == true)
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
        #expect(SideNoticeLayoutEngine.transientCompactPresentation(for: queue.left + queue.right)?.text == "In Use")
        fake.microphoneInUse = false
        service.refresh()
        fake.now += 2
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
    func microphoneUseWhileMutedShowsOnlyMutedStateFeedback() {
        let fake = AVFixture()
        let service = fake.service()
        let queue = SideNoticeQueue()
        defer { queue.removeAll() }
        var changes = [String]()
        service.onUsageChange = { use, active in
            changes.append("\(use.id):\(active)")
            use.updateNotice(in: queue, active: active, locale: Locale(identifier: "en"))
        }
        var settings = SystemAVControlSettings(enabled: false)
        settings.microphoneMuteEnabled = true
        settings.microphoneNoticeEnabled = true
        fake.microphoneInUse = true
        fake.microphone = SystemAVInputMute(deviceID: 12, isMuted: true, canSetMute: true)
        service.configure(settings)
        #expect(changes.isEmpty)
        #expect(service.hud?.value == .microphoneMuted(true))
        #expect(queue.left.isEmpty && queue.right.isEmpty)
        let firstPresentation = service.hud?.createdAt

        fake.now += 1
        service.refresh()
        #expect(service.hud?.createdAt == firstPresentation)
        #expect(changes.isEmpty)

        fake.microphone = SystemAVInputMute(deviceID: 12, isMuted: false, canSetMute: true)
        service.refresh()
        #expect(changes == ["system-av-microphone-in-use:true"])
        #expect((queue.left + queue.right).contains { $0.id == SystemAVUsage.microphone.id })
        #expect(service.hud == nil)

        #expect(service.toggleMicrophone())
        #expect(changes == ["system-av-microphone-in-use:true", "system-av-microphone-in-use:false"])
        #expect(service.hud?.value == .microphoneMuted(true))
        #expect(queue.left.isEmpty && queue.right.isEmpty)

        fake.microphoneInUse = false
        service.refresh()
        fake.now += 2
        service.refresh()
        #expect(changes == ["system-av-microphone-in-use:true", "system-av-microphone-in-use:false"])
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
    }

    @Test(arguments: [IslandLayoutStyle.notch, .pill])
    func feedbackKeepsPhysicalNotchClearDuringFullscreenGapsWithoutBorrowingStatusSize(style: IslandLayoutStyle) throws {
        let complete = ScreenSnapshot(
            displayID: 42, frame: CGRect(x: 0, y: 0, width: 1_512, height: 982),
            visibleFrame: CGRect(x: 0, y: 0, width: 1_512, height: 950), safeAreaInsets: ScreenInsets(top: 32),
            auxiliaryTopLeftArea: CGRect(x: 0, y: 950, width: 716, height: 32),
            auxiliaryTopRightArea: CGRect(x: 796, y: 950, width: 716, height: 32)
        )
        var configuration = ScreenLayoutConfiguration(layoutStyle: style)
        configuration.placement.mode = .camera
        let coordinator = OverlayCoordinator(contentView: NSView(), layoutEngine: ScreenLayoutEngine(configuration: configuration))
        coordinator.screenSnapshotProvider = { [complete] }
        defer { coordinator.stop() }
        coordinator.updateScreens([complete], repositionVisiblePanel: false)
        coordinator.updateCompactStatus(for: complete.displayID, expandsForDetailedStatus: true,
                                        compactStatusLength: 500, compactStatusSideWidth: 180,
                                        statusIconSize: CGSize(width: 600, height: 60))
        let expectedLayout = ScreenLayoutEngine(configuration: configuration).layout(for: complete)
        let expected = SystemAVHUDPlacement(layout: expectedLayout, style: .collapsed, showsLevel: true)
        var gap = complete
        gap.visibleFrame = gap.frame
        gap.safeAreaInsets = ScreenInsets()
        gap.auxiliaryTopLeftArea = nil
        gap.auxiliaryTopRightArea = nil
        let layout = try #require(coordinator.layouts(for: [gap], configuration: configuration).first)
        let feedback = SystemAVHUDPlacement(layout: layout, style: .collapsed, showsLevel: true)
        #expect(layout.physicalOcclusionFrame == expectedLayout.physicalOcclusionFrame && layout.physicalOcclusionFrame != nil,
                "Fullscreen transitions must retain the hardware exclusion area in both island modes")
        #expect(feedback.notchGap == expected.notchGap && feedback.notchGap != nil)
        #expect(feedback.frame == expected.frame, "The HUD must use its own size, independent of compact content")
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

    @Test
    func mutingClearsMicrophoneUsageNoticeEvenWhenActivityPollIsNilOrDebounced() {
        let fake = AVFixture()
        fake.microphoneInUse = true
        let service = fake.service()
        var changes: [String] = []
        service.onUsageChange = { changes.append("\($0.id):\($1)") }
        var settings = SystemAVControlSettings(enabled: false)
        settings.microphoneMuteEnabled = true
        settings.microphoneNoticeEnabled = true
        service.configure(settings)
        #expect(changes == ["system-av-microphone-in-use:true"])

        fake.microphone = SystemAVInputMute(deviceID: 4, isMuted: true, canSetMute: true)
        fake.microphoneInUse = nil
        service.refresh()
        #expect(changes == ["system-av-microphone-in-use:true", "system-av-microphone-in-use:false"])

        fake.microphone = SystemAVInputMute(deviceID: 4, isMuted: false, canSetMute: true)
        fake.microphoneInUse = true
        service.refresh()
        #expect(changes.last == "system-av-microphone-in-use:true")

        fake.microphone = SystemAVInputMute(deviceID: 4, isMuted: true, canSetMute: true)
        fake.microphoneInUse = false
        service.refresh()
        #expect(changes.suffix(2) == ["system-av-microphone-in-use:true", "system-av-microphone-in-use:false"])
        service.stop()
    }

    @Test
    func mutedUseHUDPersistsAndClearsWhenMuteControlIsDisabled() {
        let fake = AVFixture()
        fake.microphone = SystemAVInputMute(deviceID: 4, isMuted: true, canSetMute: true)
        fake.microphoneInUse = true
        let service = fake.service()
        var settings = SystemAVControlSettings(enabled: false)
        settings.microphoneMuteEnabled = false
        settings.microphoneNoticeEnabled = true
        service.configure(settings)
        #expect(service.input == nil)
        #expect(service.hud?.value == .microphoneMuted(true))

        service.refresh()
        #expect(service.hud?.value == .microphoneMuted(true))

        fake.microphone = SystemAVInputMute(deviceID: 4, isMuted: false, canSetMute: true)
        service.refresh()
        #expect(service.hud == nil)

        fake.microphone = SystemAVInputMute(deviceID: 4, isMuted: true, canSetMute: true)
        fake.microphoneInUse = false
        service.refresh()
        fake.now = fake.now.addingTimeInterval(3)
        service.refresh()
        fake.microphoneInUse = true
        service.refresh()
        #expect(service.hud?.value == .microphoneMuted(true))

        fake.microphone = SystemAVInputMute(deviceID: 9, isMuted: true, canSetMute: true)
        service.refresh()
        #expect(service.hud == nil)
        service.stop()
    }
}

@MainActor
private final class AVFixture {
    var now = Date(timeIntervalSince1970: 1_000)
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
    var backlight: Double? = 0.5
    var capsLock = false
    var microphoneAuthorized = false

    func service(
        microphoneSpectrum: AudioSpectrumService = .microphone,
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
        hardware.keyboardBacklight = { self.backlight }
        hardware.capsLock = { self.capsLock }
        hardware.microphoneAuthorized = { self.microphoneAuthorized }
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
        ), microphoneSpectrum: microphoneSpectrum, pollInterval: nil, now: { self.now }, hudSleeper: hudSleeper)
        controls.canPresentHUD = { _ in true }
        return controls
    }
}

private final class AVMeterCapture: AudioSpectrumCapturing {
    var active = false
    var starts = 0
    var emit: (@Sendable (AudioSpectrumFrame) -> Void)?
    var fail: (@Sendable () -> Void)?
    func setAnalysisMode(_ mode: AudioSpectrumAnalysisMode) {}
    func start(onFrame: @escaping @Sendable (AudioSpectrumFrame) -> Void,
               onFailure: @escaping @Sendable () -> Void) {
        active = true
        starts += 1
        emit = onFrame
        fail = onFailure
    }
    func stop() { active = false }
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
