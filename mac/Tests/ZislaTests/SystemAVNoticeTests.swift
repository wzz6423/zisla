import AppKit
import SwiftUI
import Testing
import ZislaCore
@testable import ZislaKit
@testable import Zisla

@MainActor
struct SystemAVNoticeTests {
    @Test
    func systemFeedbackUsesTransientPriorityAndKeepsNewerAndUrgentNotices() {
        let date = Date(timeIntervalSince1970: 1_000)
        let media = IslandNotice(id: "media-active-fixture", title: "Music", createdAt: date)
        let older = IslandNotice(id: "saved", title: "Saved", createdAt: date)
        let newer = IslandNotice(id: "copied", title: "Copied", createdAt: date.addingTimeInterval(2))
        let urgent = IslandNotice(id: LowBatteryNoticeController.noticeID, title: "Battery", createdAt: date)
        var settings = FeatureSettings.default
        func selected(_ notices: [IslandNotice], systemMonitor: Bool = false) -> Bool {
            SystemAVHUD.isSelected(createdAt: date.addingTimeInterval(1), notices: notices, settings: settings,
                                   systemMonitorAvailable: systemMonitor)
        }
        #expect(selected([]))
        #expect(selected([media, older]))
        #expect(!selected([media, newer]), "Newer transient feedback must replace the volume HUD")
        #expect(!selected([urgent]), "An existing urgent warning must keep its priority")
        settings.compactStatusPriority = [.media, .transient]
        #expect(!selected([media]))
        #expect(selected([older]), "An unavailable higher-priority category must not hide feedback")
        settings.compactStatusPriority = [.systemMonitor, .transient]
        settings.islandLayoutStyle = .pill
        settings.islandPlacement.mode = .custom
        settings.systemMonitorEnabled = true
        settings.statusIconDestination = .island
        #expect(!selected([], systemMonitor: true))
        #expect(selected([], systemMonitor: false))
    }

    @Test(arguments: [IslandEdge.left, .right], SystemAVHUDStyle.allCases)
    func verticalVolumeHUDKeepsTheCompletePercentageInsideItsPill(edge: IslandEdge, style: SystemAVHUDStyle) throws {
        let screen = ScreenSnapshot(displayID: 1, frame: CGRect(x: 0, y: 0, width: 1_440, height: 900),
                                    visibleFrame: CGRect(x: 0, y: 0, width: 1_440, height: 875))
        let settings = FeatureSettings(islandLayoutStyle: .pill,
                                       islandPlacement: IslandPlacement(mode: .custom, edge: edge))
        let layout = ScreenLayoutEngine(configuration: settings.islandScreenConfiguration).layout(for: screen)
        let placement = SystemAVHUDPlacement(layout: layout, style: style, showsLevel: true)
        let renderer = ImageRenderer(content: SystemAVHUDView(value: .outputVolume(1, muted: false), placement: placement,
                                                              edge: edge, layoutStyle: .pill, settings: settings)
                .environment(\.locale, Locale(identifier: "en_US")).background(.black))
        renderer.scale = 2
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        let reference = ImageRenderer(content: Text(1.0, format: .percent.precision(.fractionLength(0)))
            .font(.system(size: 11, weight: .semibold, design: .monospaced)).foregroundStyle(.white)
            .fixedSize().padding(8).background(.black).environment(\.locale, Locale(identifier: "en_US")))
        reference.scale = 2
        let referenceBitmap = NSBitmapImageRep(cgImage: try #require(reference.cgImage))
        let reading = CGRect(x: placement.row.minX, y: placement.row.maxY - 28, width: placement.row.width, height: 20)
        let actualInk = try whiteInk(in: bitmap, rectangle: reading)
        let expectedInk = try whiteInk(in: referenceBitmap,
                                       rectangle: CGRect(x: 0, y: 0, width: referenceBitmap.pixelsWide / 2,
                                                         height: referenceBitmap.pixelsHigh / 2))
        #expect(actualInk >= expectedInk * 9 / 10, "The full 100% reading must fit inside the vertical pill mask")
        #expect(screen.frame.contains(placement.frame))
    }

    @Test(arguments: IslandEdge.allCases, SystemAVHUDStyle.allCases)
    func volumePillKeepsItsIconAndMeterVisible(edge: IslandEdge, style: SystemAVHUDStyle) throws {
        let screen = ScreenSnapshot(displayID: 1, frame: CGRect(x: 0, y: 0, width: 1_440, height: 900),
                                    visibleFrame: CGRect(x: 0, y: 0, width: 1_440, height: 875))
        let settings = FeatureSettings(islandLayoutStyle: .pill,
                                       islandPlacement: IslandPlacement(mode: .custom, edge: edge))
        let layout = ScreenLayoutEngine(configuration: settings.islandScreenConfiguration).layout(for: screen)
        let placement = SystemAVHUDPlacement(layout: layout, style: style, showsLevel: true)
        let progress = try #require(placement.progress)
        func rendered(_ level: Double) throws -> NSBitmapImageRep {
            let renderer = ImageRenderer(content: SystemAVHUDView(value: .outputVolume(level, muted: false), placement: placement,
                                                                  edge: edge, layoutStyle: .pill, settings: settings)
                    .background(.black))
            renderer.scale = 2
            return NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        }
        let full = try rendered(1)
        let empty = try rendered(0)
        let icon = edge.isVertical
            ? CGRect(x: placement.row.minX, y: placement.row.minY, width: placement.row.width, height: 30)
            : CGRect(x: placement.row.minX, y: placement.row.minY, width: 35, height: placement.row.height)
        #expect(try whiteInk(in: full, rectangle: icon) > 50, "The volume icon must remain inside the surface mask")
        #expect(try whiteInk(in: full, rectangle: progress) > whiteInk(in: empty, rectangle: progress) + 40,
                "The visible meter must distinguish zero from full volume")
    }

    private func whiteInk(in bitmap: NSBitmapImageRep, rectangle: CGRect) throws -> Int {
        var count = 0
        for y in max(0, Int(rectangle.minY * 2))..<min(bitmap.pixelsHigh, Int(rectangle.maxY * 2)) {
            for x in max(0, Int(rectangle.minX * 2))..<min(bitmap.pixelsWide, Int(rectangle.maxX * 2)) {
                let color = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB))
                if min(color.redComponent, color.greenComponent, color.blueComponent) > 0.5 { count += 1 }
            }
        }
        return count
    }

    @Test
    func microphoneUsageRemainsVisibleWhileDefaultInputIsMuted() {
        let fixture = MicrophoneNoticeFixture()
        let service = fixture.service()
        let queue = SideNoticeQueue()
        defer { service.stop(); queue.removeAll() }
        var changes = [Bool]()
        service.onUsageChange = { usage, active in
            changes.append(active)
            usage.updateNotice(in: queue, active: active, locale: Locale(identifier: "en"))
        }
        service.configure(fixture.settings)
        #expect(changes == [true])
        #expect((queue.left + queue.right).contains { $0.id == SystemAVUsage.microphone.id })

        #expect(service.toggleMicrophone())
        #expect(service.input?.isMuted == true)
        #expect(changes == [true], "Muting the default input must not clear an active microphone-use alert")
        #expect((queue.left + queue.right).contains { $0.id == SystemAVUsage.microphone.id })

        fixture.active = false
        service.refresh()
        fixture.now += 2
        service.refresh()
        #expect(changes == [true, false])
        #expect(queue.left.isEmpty && queue.right.isEmpty)

        fixture.active = true
        service.refresh()
        #expect(changes == [true, false, true], "A new microphone-use session must appear while the input is muted")
        #expect((queue.left + queue.right).contains { $0.id == SystemAVUsage.microphone.id })
    }

    @Test
    func briefIdleAndUnknownReadingsDoNotRepeatAnExpiredMicrophoneNotice() {
        let fixture = MicrophoneNoticeFixture()
        let service = fixture.service()
        let queue = SideNoticeQueue()
        defer { service.stop(); queue.removeAll() }
        var changes = [Bool]()
        service.onUsageChange = { usage, active in
            changes.append(active)
            usage.updateNotice(in: queue, active: active, locale: Locale(identifier: "en"))
        }
        service.configure(fixture.settings)
        #expect(changes == [true])
        queue.remove(id: SystemAVUsage.microphone.id)

        fixture.now += 30
        service.refresh()
        fixture.active = false
        service.refresh()
        fixture.now += 1
        fixture.active = true
        service.refresh()
        #expect(changes == [true], "One inactive poll must not create a second usage session")
        #expect(queue.left.isEmpty && queue.right.isEmpty)

        fixture.active = false
        service.refresh()
        fixture.now += 1
        fixture.active = nil
        service.refresh()
        fixture.now += 30
        fixture.active = false
        service.refresh()
        fixture.now += 1
        fixture.active = true
        service.refresh()
        #expect(changes == [true], "Unknown readings must not count toward confirmed idle time")
        #expect(queue.left.isEmpty && queue.right.isEmpty)
    }

    @Test
    func confirmedIdleRearmsImmediatelyAndDisablingClearsPendingIdle() {
        let fixture = MicrophoneNoticeFixture()
        let service = fixture.service()
        let queue = SideNoticeQueue()
        defer { service.stop(); queue.removeAll() }
        var changes = [Bool]()
        service.onUsageChange = { usage, active in
            changes.append(active)
            usage.updateNotice(in: queue, active: active, locale: Locale(identifier: "en"))
        }
        service.configure(fixture.settings)
        fixture.active = false
        service.refresh()
        fixture.now += 1
        service.refresh()
        #expect(changes == [true])
        fixture.now += 1
        service.refresh()
        #expect(changes == [true, false])
        #expect(queue.left.isEmpty && queue.right.isEmpty)
        fixture.active = true
        service.refresh()
        #expect(changes == [true, false, true], "A confirmed new session must not be hidden by a cooldown")

        fixture.active = false
        service.refresh()
        service.configure(.init(enabled: false))
        #expect(changes == [true, false, true, false])
        #expect(queue.left.isEmpty && queue.right.isEmpty)
        let reads = fixture.reads
        fixture.now += 30
        service.refresh()
        #expect(fixture.reads == reads)
        fixture.active = true
        service.configure(fixture.settings)
        fixture.active = false
        service.refresh()
        #expect(changes == [true, false, true, false, true])
        service.stop()
        #expect(changes == [true, false, true, false, true, false])
        #expect(queue.left.isEmpty && queue.right.isEmpty)
        let stoppedReads = fixture.reads
        service.refresh()
        #expect(fixture.reads == stoppedReads)
    }

    @Test(arguments: [AppLanguage.simplifiedChinese, .english, .arabic], [IslandEdge.top, .right])
    func toggleHUDKeepsItsVisibleReadingConsistentWithTheVerifiedState(
        language: AppLanguage, edge: IslandEdge
    ) throws {
        let fixture = MicrophoneNoticeFixture()
        let service = fixture.service()
        defer { service.stop() }
        var controls = fixture.settings
        controls.capsLockHUDEnabled = true
        service.configure(controls)
        let settings = FeatureSettings(islandLayoutStyle: .pill,
                                       islandPlacement: IslandPlacement(mode: .custom, edge: edge))
        let screen = ScreenSnapshot(displayID: 1, frame: CGRect(x: 0, y: 0, width: 1_440, height: 900),
                                    visibleFrame: CGRect(x: 0, y: 0, width: 1_440, height: 875))
        let layout = ScreenLayoutEngine(configuration: settings.islandScreenConfiguration).layout(for: screen)
        let placement = SystemAVHUDPlacement(layout: layout, style: .collapsed, showsLevel: false)
        let transitions: [(SystemAVHUD.Value, String, String, String)] = [
            (.microphoneMuted(true), "已关闭", "麦克风", "mic.slash.fill"),
            (.microphoneMuted(false), "已开启", "麦克风", "mic.fill"),
            (.microphoneMuted(true), "已关闭", "麦克风", "mic.slash.fill"),
            (.microphoneMuted(false), "已开启", "麦克风", "mic.fill"),
            (.capsLock(true), "已开启", "大写锁定", "capslock.fill"),
            (.capsLock(false), "已关闭", "大写锁定", "capslock")
        ]
        for (value, readingKey, labelKey, symbol) in transitions {
            if case .microphoneMuted(let muted) = value {
                #expect(service.toggleMicrophone())
                #expect(service.input?.isMuted == muted)
            } else if case .capsLock(let enabled) = value {
                _ = service.handle(.capsLock(enabled), filtering: false)
            }
            let hud = try #require(service.hud)
            #expect(hud.value == value)
            #expect(hud.value.symbol == symbol)
            #expect(hud.value.label == labelKey)
            let content = SystemAVHUDView(value: hud.value, placement: placement, edge: edge,
                                          layoutStyle: .pill, settings: settings)
                .environment(\.locale, language.locale).background(.black)
            let expectedReading = AppLocalization.string(readingKey, locale: language.locale)
            let renderer = ImageRenderer(content: content)
            renderer.scale = 2
            let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
            let reference = ImageRenderer(content: Text(expectedReading)
                .font(.system(size: 11, weight: .semibold, design: .monospaced)).foregroundStyle(.white)
                .fixedSize().padding(8).background(.black).environment(\.locale, language.locale))
            reference.scale = 2
            let referenceBitmap = NSBitmapImageRep(cgImage: try #require(reference.cgImage))
            let readingFrame = edge.isVertical
                ? CGRect(x: 0, y: placement.row.midY, width: placement.row.width, height: placement.row.height / 2)
                : CGRect(x: placement.row.midX, y: 0, width: placement.row.width / 2, height: placement.row.height)
            let actualInk = try whiteInk(in: bitmap, rectangle: readingFrame)
            let expectedInk = try whiteInk(in: referenceBitmap,
                                           rectangle: CGRect(x: 0, y: 0, width: referenceBitmap.pixelsWide / 2,
                                                             height: referenceBitmap.pixelsHigh / 2))
            #expect(actualInk >= expectedInk * 9 / 10 && actualInk <= expectedInk * 11 / 10,
                    "The visible HUD reading must match \(expectedReading) for \(value)")
        }
    }

    @Test
    func expandedMicrophoneFeedbackReplacesTheHUDAndFailedWritesGiveNoSuccessFeedback() {
        let fixture = MicrophoneNoticeFixture()
        let service = fixture.service()
        defer { service.stop() }
        var expanded = false
        var feedback = [Bool]()
        service.presentExpandedMicrophoneFeedback = { muted in
            guard expanded else { return false }
            feedback.append(muted)
            return true
        }
        service.configure(fixture.settings)
        #expect(service.toggleMicrophone())
        #expect(service.hud?.value == .microphoneMuted(true))
        #expect(feedback.isEmpty)

        expanded = true
        #expect(service.toggleMicrophone())
        #expect(service.hud == nil, "Expanded feedback must also clear an earlier collapsed HUD")
        #expect(feedback == [false])
        #expect(service.toggleMicrophone())
        #expect(service.hud == nil)
        #expect(feedback == [false, true])
        fixture.writeSucceeds = false
        #expect(!service.toggleMicrophone())
        #expect(service.controlFailed)
        #expect(feedback == [false, true])
        #expect(service.hud == nil)

        fixture.writeSucceeds = true
        expanded = false
        #expect(service.toggleMicrophone())
        #expect(service.hud?.value == .microphoneMuted(false))
    }

    @Test(arguments: [IslandEdge.top, .right], [CGFloat(0), 12])
    func microphoneNoticeRendersOnlyAWhiteIconAndLocalizedStatusWithoutDismissal(edge: IslandEdge, leadingInset: CGFloat) throws {
        let queue = SideNoticeQueue()
        defer { queue.removeAll() }
        SystemAVUsage.microphone.updateNotice(in: queue, active: true, locale: Locale(identifier: "zh-Hans"))
        let notices = queue.left + queue.right
        let presentation = try #require(SideNoticeLayoutEngine.transientCompactPresentation(for: notices))
        #expect(presentation.text == AppLocalization.string("使用中", locale: Locale(identifier: "zh-Hans")))
        #expect(presentation.dismissalIDs.isEmpty)
        #expect(!SideNoticeLayoutEngine.isDismissibleCompactNotice(presentation.notice))
        #expect(SideNoticeLayoutEngine.selectedCompactStatusPriority(for: notices, settings: .default) == .transient)

        let settings = FeatureSettings(islandLayoutStyle: .pill,
                                       islandPlacement: IslandPlacement(mode: .custom, edge: edge))
        let screen = ScreenSnapshot(displayID: 1, frame: CGRect(x: 0, y: 0, width: 1_512, height: 982),
                                    visibleFrame: CGRect(x: 0, y: 0, width: 1_512, height: 950))
        let size = try #require(SideNoticeLayoutEngine().compactBarFrame(for: screen, notices: notices, settings: settings)).size
        let thickness = edge.isVertical ? size.width : size.height
        let content = CompactPillStatusContent(
            presentation: presentation, text: presentation.text, edge: edge,
            visualizationStyle: .waveform, item: nil, date: .distantPast, leadingInset: leadingInset, queue: queue
        ).frame(width: size.width, height: size.height).background(.black)
        let renderer = ImageRenderer(content: content)
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        var leadingInk = 0
        var leadingBounds = CGRect.null
        var trailingInk = 0
        var coloredInk = 0
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                let color = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB))
                guard max(color.redComponent, color.greenComponent, color.blueComponent) > 0.2 else { continue }
                let position = edge.isVertical ? y : x
                if CGFloat(position) < leadingInset + thickness - 8 {
                    leadingInk += 1
                    leadingBounds = leadingBounds.union(CGRect(x: x, y: y, width: 1, height: 1))
                } else { trailingInk += 1 }
                if abs(color.redComponent - color.greenComponent) > 0.04
                    || abs(color.greenComponent - color.blueComponent) > 0.04 { coloredInk += 1 }
            }
        }
        #expect(leadingInk > 0 && trailingInk > 0, "Both the microphone and the localized status must remain visible")
        #expect(coloredInk == 0, "The microphone icon and status must be white")
        let iconCenter = edge.isVertical ? leadingBounds.midX : leadingBounds.midY
        #expect(abs(iconCenter - thickness / 2) <= 1, "The microphone must stay centered across the pill thickness")
        let iconStart = edge.isVertical ? leadingBounds.minY : leadingBounds.minX
        #expect(iconStart >= leadingInset && iconStart < leadingInset + 12,
                "Adjacent information must reuse the shared leading inset instead of adding another margin")
        SystemAVUsage.microphone.updateNotice(in: queue, active: false, locale: Locale(identifier: "zh-Hans"))
        #expect(queue.left.isEmpty && queue.right.isEmpty)
    }

    @Test(arguments: [AppLanguage.simplifiedChinese, .french, .arabic], [IslandLayoutStyle.notch, .pill])
    func localizedUsageLabelsFitTheCompactParent(language: AppLanguage, style: IslandLayoutStyle) throws {
        let fixture = try StatusIconDestinationIntegrationTests.IconFixture(edge: .top)
        defer { fixture.close() }
        fixture.settings.settings.sideNoticesEnabled = true
        fixture.settings.settings.islandLayoutStyle = style
        fixture.settings.settings.islandPlacement.mode = .camera
        SystemAVUsage.microphone.updateNotice(in: fixture.queue, active: true, locale: language.locale)
        for physical in [false, true] {
            let screen = ScreenSnapshot(
                displayID: 42, frame: CGRect(x: 0, y: 0, width: 1_512, height: 982),
                visibleFrame: CGRect(x: 0, y: 0, width: 1_512, height: 950),
                safeAreaInsets: ScreenInsets(top: physical ? 32 : 0),
                auxiliaryTopLeftArea: physical ? CGRect(x: 0, y: 950, width: 656, height: 32) : nil,
                auxiliaryTopRightArea: physical ? CGRect(x: 856, y: 950, width: 656, height: 32) : nil
            )
            let layout = ScreenLayoutEngine(configuration: fixture.settings.settings.islandScreenConfiguration).layout(for: screen)
            let frame = try #require(SideNoticeLayoutEngine().compactBarFrame(
                for: screen, notices: fixture.queue.left + fixture.queue.right, settings: fixture.settings.settings
            ))
            let state = SideNoticeDisplayState()
            state.compactWingHeight = frame.height
            state.compactBarCenterInset = style == .pill ? max(120, layout.centerOcclusionWidth)
                : physical ? layout.topology.anchorFrame.width : 0
            let view = CompactStatusBarView(
                queue: fixture.queue, displayState: state, media: fixture.media, browserDownloads: fixture.downloads,
                settingsStore: fixture.settings, resultSweep: fixture.sweep,
                pomodoro: PomodoroService(notificationRequestHandler: { _ in }, defaults: fixture.defaults), onStatusHidden: {}
            )
            let renderer = ImageRenderer(content: view.statusBarContent(at: .distantPast)
                .frame(width: frame.width, height: frame.height)
                .environment(\.locale, language.locale)
                .environment(\.layoutDirection, language.isRightToLeft ? .rightToLeft : .leftToRight))
            renderer.scale = 2
            let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
            let reference = ImageRenderer(content: Text(AppLocalization.string("使用中", locale: language.locale))
                .font(.system(size: 11, weight: .medium)).foregroundStyle(.white).fixedSize()
                .padding(.horizontal, 12).frame(height: frame.height).background(.black)
                .environment(\.locale, language.locale)
                .environment(\.layoutDirection, language.isRightToLeft ? .rightToLeft : .leftToRight))
            reference.scale = 2
            let referenceBitmap = NSBitmapImageRep(cgImage: try #require(reference.cgImage))
            func ink(in bitmap: NSBitmapImageRep, after xStart: Int) throws -> (count: Int, bounds: CGRect) {
                var count = 0
                var bounds = CGRect.null
                for y in 0..<bitmap.pixelsHigh {
                    for x in xStart..<bitmap.pixelsWide {
                        let color = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB))
                        if min(color.redComponent, color.greenComponent, color.blueComponent) > 0.4 {
                            count += 1
                            bounds = bounds.union(CGRect(x: x, y: y, width: 1, height: 1))
                        }
                    }
                }
                return (count, bounds)
            }
            let gapEnd = state.compactBarCenterInset > 0
                ? Int(frame.width + state.compactBarCenterInset) : Int((12 + frame.height - 8) * 2)
            let actual = try ink(in: bitmap, after: gapEnd)
            let fullLabel = try ink(in: bitmap, after: state.compactBarCenterInset > 0 ? bitmap.pixelsWide / 2 : gapEnd)
            let expected = try ink(in: referenceBitmap, after: 0)
            #expect(fullLabel.bounds.minX >= CGFloat(gapEnd), "The complete status must stay outside the camera gap")
            if state.compactBarCenterInset > 0 {
                let gapStart = Int(frame.width - state.compactBarCenterInset)
                #expect(try ink(in: bitmap, after: gapStart).count == actual.count,
                        "Neither the microphone nor the localized status may enter the camera gap")
            }
            #expect(actual.count >= expected.count * 9 / 10, "The compact parent must not crop the localized status")
            #expect(actual.bounds.width >= expected.bounds.width - 1)
            #expect(actual.bounds.maxX <= CGFloat(bitmap.pixelsWide) - 16,
                    "The status must retain its outer inset inside the clipped pill")
            #expect(abs(actual.bounds.midY - expected.bounds.midY) <= 1)
        }
    }
}

@MainActor
private final class MicrophoneNoticeFixture {
    var now = Date(timeIntervalSince1970: 1_000)
    var active: Bool? = true
    var reads = 0
    var muted = false
    var writeSucceeds = true
    var settings: SystemAVControlSettings {
        var value = SystemAVControlSettings(enabled: false)
        value.microphoneNoticeEnabled = true
        value.microphoneMuteEnabled = true
        return value
    }

    func service() -> SystemAVControls {
        var hardware = SystemAVControls.Hardware()
        hardware.readInput = { .init(deviceID: 1, isMuted: self.muted, canSetMute: true) }
        hardware.muteInput = { muted, id in
            guard self.writeSucceeds else { return nil }
            self.muted = muted
            return .init(deviceID: id, isMuted: muted, canSetMute: true)
        }
        hardware.microphoneInUse = { self.reads += 1; return self.active }
        hardware.microphoneAuthorized = { false }
        hardware.capsLock = { false }
        let service = SystemAVControls(
            hardware: hardware,
            keys: .init(canListen: { false }, canFilter: { false }, setTap: { _, _ in false },
                        setShortcut: { _, _ in .registered }),
            microphoneSpectrum: AudioSpectrumService(capture: MicrophoneNoticeCapture(), now: { 0 },
                                                     scheduleAudibilityCheck: { _ in {} }),
            pollInterval: nil, now: { self.now }
        )
        service.canPresentHUD = { _ in true }
        return service
    }
}

private final class MicrophoneNoticeCapture: AudioSpectrumCapturing {
    func setAnalysisMode(_ mode: AudioSpectrumAnalysisMode) {}
    func start(onFrame: @escaping @Sendable (AudioSpectrumFrame) -> Void, onFailure: @escaping @Sendable () -> Void) {
        Issue.record("Notice tests must not start audio capture")
    }
    func stop() {}
}
