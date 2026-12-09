import AppKit
import SwiftUI
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

@MainActor
struct MechanicalTimerTests {
    @Test
    func dialTranslationHasDetentsAndPreservesLongDurations() {
        #expect(MechanicalTimerDialView.shiftedDuration(1500, translation: 40) == 1440)
        #expect(MechanicalTimerDialView.shiftedDuration(1500, translation: -40) == 1560)
        #expect(MechanicalTimerDialView.shiftedDuration(1, translation: 8000) == 1)
        let maximum = TimeInterval(ToolboxModuleView.maximumDurationSeconds)
        #expect(MechanicalTimerDialView.shiftedDuration(maximum, translation: -8000) == maximum)
        #expect(MechanicalTimerDialView.shiftedDuration(3723, translation: 0) == 3723)
    }

    @Test
    func pointerDragAndKeyboardChangeDurationAndRunningLocksInput() throws {
        let dial = MechanicalTimerDialView(frame: CGRect(x: 0, y: 0, width: 216, height: 43))
        var changes: [TimeInterval] = []
        dial.onChange = { changes.append($0) }
        func mouse(_ type: NSEvent.EventType, position: CGFloat) throws -> NSEvent {
            try #require(NSEvent.mouseEvent(with: type, location: CGPoint(x: position, y: 20), modifierFlags: [],
                                            timestamp: 0, windowNumber: 0, context: nil, eventNumber: 1,
                                            clickCount: 1, pressure: 1))
        }
        dial.mouseDown(with: try mouse(.leftMouseDown, position: 100))
        dial.mouseDragged(with: try mouse(.leftMouseDragged, position: 140))
        dial.mouseUp(with: try mouse(.leftMouseUp, position: 140))
        #expect(changes == [1440])
        #expect(dial.accessibilityPerformIncrement())
        #expect(dial.duration == 1500)
        #expect(dial.accessibilityPerformDecrement())
        #expect(dial.duration == 1440)
        let key = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                               windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "",
                                               isARepeat: false, keyCode: 126))
        dial.keyDown(with: key)
        #expect(dial.duration == 1500)
        dial.isEditable = false
        let before = changes
        dial.mouseDown(with: try mouse(.leftMouseDown, position: 100))
        dial.mouseDragged(with: try mouse(.leftMouseDragged, position: 60))
        dial.keyDown(with: key)
        #expect(!dial.accessibilityPerformIncrement())
        #expect(!dial.accessibilityPerformDecrement())
        #expect(changes == before, "Running and paused timers must reject every duration editing path")
    }

    @Test
    func scrollMovesThePhysicalDrumAndLocksWithoutLosingTime() throws {
        let dial = MechanicalTimerDialView(frame: CGRect(x: 0, y: 0, width: 216, height: 43))
        let scroll = try #require(CGEvent(scrollWheelEvent2Source: nil, units: .line,
                                         wheelCount: 1, wheel1: 1, wheel2: 0, wheel3: 0))
        let event = try #require(NSEvent(cgEvent: scroll))
        dial.scrollWheel(with: event)
        #expect(dial.duration != 1500)
        dial.isEditable = false
        let locked = dial.duration
        dial.scrollWheel(with: event)
        #expect(dial.duration == locked)
    }

    @Test(arguments: IslandControlStyle.allCases)
    func layoutMatchesTheRealCardAndWindow(style: IslandControlStyle) {
        let resolved = IslandModuleLayout.resolved(for: .toolbox, dashboardCardCount: 0, controlStyle: style)
        let published = AppDelegate.expandedPanelSize(module: .toolbox, isMirrorPresented: false,
                                                      isTeleprompterPresented: false, dashboardCardCount: 0,
                                                      includesPet: false, controlStyle: style)
        #expect(resolved == published)
        #expect(resolved == (style == .flat ? .toolbox : .mechanicalToolbox))
        #expect(resolved.panelSize.height == resolved.islandSize.height + 4)
    }

    @Test
    func mountedTimerUsesTheServiceAndOnlySkeuomorphicGetsADrum() async throws {
        let suite = "MechanicalTimerTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let service = PomodoroService(notificationRequestHandler: { _ in }, defaults: defaults, completionSoundHandler: {})
        defer { service.stop() }
        for style in IslandControlStyle.allCases {
            let content = ToolboxTimerCard(service: service, timerID: nil, compact: false)
                .environment(\.islandControlStyle, style)
                .environment(\.colorScheme, .dark)
                .frame(width: 236, height: style == .flat ? 136 : 196)
            let host = NSHostingView(rootView: content)
            let panel = NSPanel(contentRect: CGRect(x: -10000, y: -10000, width: 236,
                                                    height: style == .flat ? 136 : 196),
                                styleMask: .borderless, backing: .buffered, defer: false)
            panel.isReleasedWhenClosed = false
            panel.contentView = host
            defer { panel.contentView = nil; panel.close() }
            for _ in 0..<4 {
                host.layoutSubtreeIfNeeded()
                await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
            }
            func findDial(_ view: NSView) -> MechanicalTimerDialView? {
                (view as? MechanicalTimerDialView) ?? view.subviews.compactMap(findDial).first
            }
            if style == .flat {
                #expect(findDial(host) == nil)
            } else {
                let dial = try #require(findDial(host))
                #expect(dial.frame.height == 43)
                #expect(dial.isEditable)
                if let output = ProcessInfo.processInfo.environment["ZISLA_VISUAL_OUTPUT"] {
                    let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    let data = try #require(bitmap.representation(using: .png, properties: [:]))
                    try FileManager.default.createDirectory(at: URL(fileURLWithPath: output, isDirectory: true),
                                                            withIntermediateDirectories: true)
                    try data.write(to: URL(fileURLWithPath: output).appendingPathComponent("mechanical-timer.png"))
                }
                _ = dial.accessibilityPerformIncrement()
                #expect(service.engine.focusDuration == 1560)
            }
            #expect(!panel.isVisible)
        }
    }

    @Test
    func pausedTimerReflectsRemainingTimeOnDialAndLocksEdits() async throws {
        let suite = "MechanicalTimerTests.Paused.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var now = Date(timeIntervalSince1970: 10_000)
        let service = PomodoroService(
            notificationRequestHandler: { _ in },
            defaults: defaults,
            completionSoundHandler: {},
            now: { now }
        )
        defer { service.stop() }
        service.setFocusDuration(1500)
        service.toggleStartPause()
        now = now.addingTimeInterval(300)
        service.toggleStartPause()
        #expect(service.engine.phase == .paused)
        #expect(abs(service.engine.remaining(at: now) - 1200) < 1)

        let content = ToolboxTimerCard(service: service, timerID: nil, compact: false)
            .environment(\.islandControlStyle, .skeuomorphic)
            .environment(\.colorScheme, .dark)
            .frame(width: 236, height: 196)
        let host = NSHostingView(rootView: content)
        let panel = NSPanel(contentRect: CGRect(x: -10000, y: -10000, width: 236, height: 196),
                            styleMask: .borderless, backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.contentView = host
        defer { panel.contentView = nil; panel.close() }
        for _ in 0..<4 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }
        func findDial(_ view: NSView) -> MechanicalTimerDialView? {
            (view as? MechanicalTimerDialView) ?? view.subviews.compactMap(findDial).first
        }
        let dial = try #require(findDial(host))
        #expect(!dial.isEditable, "Paused mechanical timers must lock duration editing")
        #expect(abs(dial.duration - 1200) < 1, "The physical drum must reflect remaining time while paused")
        #expect(!dial.accessibilityPerformIncrement())
        #expect(service.engine.focusDuration == 1500)
    }

    @Test
    func mechanicalPowerSwitchShowsGoldenGlowOnlyWhenOnAndRecessedToggleIlluminatesWhenActive() throws {
        func render(_ view: some View, size: CGSize) throws -> NSBitmapImageRep {
            let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height)
                .background(.black)
                .environment(\.colorScheme, .dark)
                .environment(\.islandControlStyle, .skeuomorphic))
            renderer.scale = 1
            let image = try #require(renderer.cgImage)
            return try #require(NSBitmapImageRep(cgImage: image).converting(to: .sRGB, renderingIntent: .default))
        }

        let switchOff = try render(
            MechanicalPowerSwitch(title: "保持亮屏", isOn: false, isEnabled: true, height: 60) {},
            size: CGSize(width: 220, height: 60)
        )
        let switchOn = try render(
            MechanicalPowerSwitch(title: "保持亮屏", isOn: true, isEnabled: true, height: 60) {},
            size: CGSize(width: 220, height: 60)
        )
        let offRight = try #require(switchOff.colorAt(x: 160, y: 30))
        let onRight = try #require(switchOn.colorAt(x: 160, y: 30))
        #expect(onRight.redComponent > onRight.blueComponent + 0.10,
                "Enabled Keep Display Awake must emit warm golden illumination on the right")
        #expect(onRight.greenComponent > onRight.blueComponent + 0.04)
        #expect(abs(offRight.redComponent - offRight.blueComponent) < 0.04,
                "Disabled Keep Display Awake must stay neutral dark when off")

        let toggleOff = try render(
            MechanicalRecessedToggle(title: "防止空闲休眠", symbol: "moon.zzz.fill", isOn: false, isDisabled: false, height: 60) {},
            size: CGSize(width: 220, height: 60)
        )
        let toggleOn = try render(
            MechanicalRecessedToggle(title: "防止空闲休眠", symbol: "moon.zzz.fill", isOn: true, isDisabled: false, height: 60) {},
            size: CGSize(width: 220, height: 60)
        )
        let offLeft = try #require(toggleOff.colorAt(x: 183, y: 30))
        let offRightBead = try #require(toggleOff.colorAt(x: 199, y: 30))
        let onLeft = try #require(toggleOn.colorAt(x: 183, y: 30))
        let onRightBead = try #require(toggleOn.colorAt(x: 199, y: 30))
        func luma(_ c: NSColor) -> CGFloat { (c.redComponent + c.greenComponent + c.blueComponent) / 3 }
        #expect(luma(onRightBead) > luma(offRightBead) + 0.15,
                "Enabled recessed toggle must visibly illuminate its carved trough and move its bead to the right")
        #expect(luma(onRightBead) > luma(onLeft) + 0.15,
                "Active bead must sit on the right end of the recessed trough")
        #expect(luma(offLeft) > luma(offRightBead) + 0.05,
                "Inactive bead must rest on the left end of the recessed trough")

        let ledOff = try render(MechanicalStatusLED(isActive: false, activeColor: .orange), size: CGSize(width: 16, height: 16))
        let ledOn = try render(MechanicalStatusLED(isActive: true, activeColor: .orange), size: CGSize(width: 16, height: 16))
        let ledOffCenter = try #require(ledOff.colorAt(x: 8, y: 8))
        let ledOnCenter = try #require(ledOn.colorAt(x: 8, y: 8))
        let ledOffLuma = (ledOffCenter.redComponent + ledOffCenter.greenComponent + ledOffCenter.blueComponent) / 3
        let ledOnLuma = (ledOnCenter.redComponent + ledOnCenter.greenComponent + ledOnCenter.blueComponent) / 3
        #expect(ledOnLuma > 0.5 && ledOffLuma < 0.30,
                "Hardware status LED must distinguish lit and unlit states")

        if let output = ProcessInfo.processInfo.environment["ZISLA_VISUAL_OUTPUT"] {
            let sheet = VStack(spacing: 12) {
                HStack(spacing: 10) {
                    MechanicalPowerSwitch(title: "保持亮屏", isOn: false, isEnabled: true, height: 60) {}
                    MechanicalPowerSwitch(title: "保持亮屏", isOn: true, isEnabled: true, height: 60) {}
                }
                HStack(spacing: 10) {
                    MechanicalRecessedToggle(title: "防止空闲休眠", symbol: "moon.zzz.fill", isOn: false, isDisabled: false, height: 60) {}
                    MechanicalRecessedToggle(title: "防止空闲休眠", symbol: "moon.zzz.fill", isOn: true, isDisabled: false, height: 60) {}
                }
            }
            .padding(16)
            let sheetBitmap = try render(sheet, size: CGSize(width: 520, height: 168))
            let data = try #require(sheetBitmap.representation(using: .png, properties: [:]))
            let dir = URL(fileURLWithPath: output, isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try data.write(to: dir.appendingPathComponent("skeuomorphic-switches-preview.png"))
        }
    }
}
