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
                .frame(width: 236, height: style == .flat ? 136 : 160)
            let host = NSHostingView(rootView: content)
            let panel = NSPanel(contentRect: CGRect(x: -10000, y: -10000, width: 236,
                                                    height: style == .flat ? 136 : 160),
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
                #expect(dial.frame.height == 38)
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
            .frame(width: 236, height: 160)
        let host = NSHostingView(rootView: content)
        let panel = NSPanel(contentRect: CGRect(x: -10000, y: -10000, width: 236, height: 160),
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
    func luminousCardsEmitColoredGlowOnlyWhenActive() throws {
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
            MechanicalPowerSwitch(title: "保持亮屏", isOn: false, isEnabled: true, height: 48) {},
            size: CGSize(width: 170, height: 48)
        )
        let switchOn = try render(
            MechanicalPowerSwitch(title: "保持亮屏", isOn: true, isEnabled: true, height: 48) {},
            size: CGSize(width: 170, height: 48)
        )
        let offRight = try #require(switchOff.colorAt(x: 136, y: 24))
        let onRight = try #require(switchOn.colorAt(x: 136, y: 24))
        #expect(onRight.redComponent > onRight.blueComponent + 0.10,
                "Enabled Keep Display Awake must emit warm golden illumination on the right")
        #expect(onRight.greenComponent > onRight.blueComponent + 0.04)
        #expect(abs(offRight.redComponent - offRight.blueComponent) < 0.04,
                "Keep Display Awake must stay neutral dark when off")

        let toggleOff = try render(
            LuminousToggleCard(title: "防止空闲休眠", symbol: "moon.zzz.fill", isOn: false, isDisabled: false, accentColor: .blue, height: 48) {},
            size: CGSize(width: 170, height: 48)
        )
        let toggleOn = try render(
            LuminousToggleCard(title: "防止空闲休眠", symbol: "moon.zzz.fill", isOn: true, isDisabled: false, accentColor: .blue, height: 48) {},
            size: CGSize(width: 170, height: 48)
        )
        let offGlow = try #require(toggleOff.colorAt(x: 142, y: 24))
        let onGlow = try #require(toggleOn.colorAt(x: 142, y: 24))
        #expect(onGlow.blueComponent > onGlow.redComponent + 0.08,
                "Enabled luminous toggle card must emit its semantic accent glow on the right")
        #expect(abs(offGlow.blueComponent - offGlow.redComponent) < 0.04,
                "Inactive luminous toggle card must stay neutral")

        let cardShape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        let actionIdle = try render(
            LuminousActionCard(title: "清理键盘", symbol: "keyboard", shape: cardShape, accentColor: .orange, isActive: false, height: 48) {},
            size: CGSize(width: 240, height: 48)
        )
        let actionActive = try render(
            LuminousActionCard(title: "结束清洁", symbol: "keyboard", shape: cardShape, accentColor: .orange, isActive: true, height: 48) {},
            size: CGSize(width: 240, height: 48)
        )
        let idleBottom = try #require(actionIdle.colorAt(x: 120, y: 40))
        let activeBottom = try #require(actionActive.colorAt(x: 120, y: 40))
        #expect(activeBottom.redComponent > activeBottom.blueComponent + 0.08,
                "Active luminous action card must emit a warm subsurface bottom glow")
        #expect(abs(idleBottom.redComponent - idleBottom.blueComponent) < 0.04,
                "Idle luminous action card must stay neutral")

        // Verify pointer-following glow tracks mouse position inside the card and hides when disabled or idle without hover.
        let cardSize = CGSize(width: 170, height: 48)
        #expect(LuminousGlowGeometry.focusPoint(pointer: CGPoint(x: -10, y: 80), size: cardSize,
                                                restingNormalized: CGPoint(x: 0.86, y: 0.5)) == CGPoint(x: 0, y: 48))
        #expect(LuminousGlowGeometry.focusPoint(pointer: nil, size: cardSize,
                                                restingNormalized: CGPoint(x: 0.5, y: 0.5)) == CGPoint(x: 85, y: 24))

        func renderGlow(pointer: CGPoint?, isActive: Bool = false, isEnabled: Bool = true) throws -> NSBitmapImageRep {
            try render(
                LuminousGlowOverlay(
                    shape: cardShape,
                    primaryColor: Color(red: 0.98, green: 0.68, blue: 0.12),
                    coreColor: Color(red: 1.0, green: 0.92, blue: 0.60),
                    secondaryColor: Color(red: 0.78, green: 0.44, blue: 0.04),
                    pointer: pointer,
                    isActive: isActive,
                    isEnabled: isEnabled,
                    restingNormalized: CGPoint(x: 0.86, y: 0.50),
                    driftOffset: 0
                ),
                size: cardSize
            )
        }
        let leftHover = try renderGlow(pointer: CGPoint(x: 24, y: 24), isActive: true)
        let rightHover = try renderGlow(pointer: CGPoint(x: 146, y: 24), isActive: true)
        let disabledHover = try renderGlow(pointer: CGPoint(x: 24, y: 24), isActive: true, isEnabled: false)
        let leftAtLeft = try #require(leftHover.colorAt(x: 24, y: 24))
        let rightAtLeft = try #require(leftHover.colorAt(x: 146, y: 24))
        let leftAtRight = try #require(rightHover.colorAt(x: 24, y: 24))
        let rightAtRight = try #require(rightHover.colorAt(x: 146, y: 24))
        let disabledAtLeft = try #require(disabledHover.colorAt(x: 24, y: 24))
        let disabledAtRight = try #require(disabledHover.colorAt(x: 146, y: 24))
        #expect(leftAtLeft.redComponent > rightAtLeft.redComponent + 0.15,
                "Hovering on the left must move the luminous glow to the left side")
        #expect(rightAtRight.redComponent > leftAtRight.redComponent + 0.15,
                "Hovering on the right must move the luminous glow to the right side")
        #expect(disabledAtLeft.redComponent < 0.05 && disabledAtRight.redComponent < 0.05,
                "Disabled controls must not illuminate anywhere")

        if let output = ProcessInfo.processInfo.environment["ZISLA_VISUAL_OUTPUT"] {
            let toolboxPreview = VStack(spacing: 8) {
                HStack(spacing: 8) {
                    MechanicalPowerSwitch(title: "保持亮屏", isOn: true, isEnabled: true, height: 48) {}
                    LuminousToggleCard(title: "防止空闲休眠", symbol: "moon.zzz.fill", isOn: true, isDisabled: false, accentColor: .indigo, height: 48) {}
                    LuminousToggleCard(title: "限时亮屏防休眠", symbol: "timer", isOn: false, isDisabled: false, accentColor: .cyan, height: 48) {}
                }
                HStack(spacing: 8) {
                    LuminousActionCard(title: "清理屏幕", symbol: "rectangle.dashed", shape: cardShape, accentColor: .cyan, isActive: false, height: 48) {}
                    LuminousActionCard(title: "结束清洁", symbol: "keyboard", shape: cardShape, accentColor: .orange, isActive: true, height: 48) {}
                }
                HStack(spacing: 8) {
                    LuminousActionCard(title: "提词器", symbol: "text.viewfinder", shape: cardShape, accentColor: .cyan, height: 48) {}
                    LuminousActionCard(title: "镜子", symbol: "camera.viewfinder", shape: cardShape, accentColor: .indigo, height: 48) {}
                    LuminousActionCard(title: "清理垃圾", symbol: "arrow.3.trianglepath", shape: cardShape, accentColor: .green, height: 48) {}
                    LuminousActionCard(title: "废纸篓", symbol: "trash", shape: cardShape, accentColor: .orange, height: 48) {}
                }
            }
            .padding(14)
            let sheetBitmap = try render(toolboxPreview, size: CGSize(width: 560, height: 188))
            let data = try #require(sheetBitmap.representation(using: .png, properties: [:]))
            let dir = URL(fileURLWithPath: output, isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try data.write(to: dir.appendingPathComponent("skeuomorphic-switches-preview.png"))
        }
    }
}
