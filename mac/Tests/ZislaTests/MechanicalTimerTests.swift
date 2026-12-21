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
                    let preview = ToolboxTimerCard(service: service, timerID: nil, compact: false)
                        .padding(10)
                        .background(Color(white: 0.10))
                        .environment(\.islandControlStyle, .skeuomorphic)
                        .environment(\.colorScheme, .dark)
                        .frame(width: 256, height: 180)
                    let previewHost = NSHostingView(rootView: preview)
                    previewHost.frame = CGRect(x: 0, y: 0, width: 256, height: 180)
                    previewHost.layoutSubtreeIfNeeded()
                    let bitmap = try #require(previewHost.bitmapImageRepForCachingDisplay(in: previewHost.bounds))
                    previewHost.cacheDisplay(in: previewHost.bounds, to: bitmap)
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
            MechanicalPowerSwitch(title: "保持亮屏", isOn: false, isEnabled: true, height: 48) { false },
            size: CGSize(width: 170, height: 48)
        )
        let switchOn = try render(
            MechanicalPowerSwitch(title: "保持亮屏", isOn: true, isEnabled: true, height: 48) { false },
            size: CGSize(width: 170, height: 48)
        )
        let offRight = try #require(switchOff.colorAt(x: 138, y: 24))
        let onRight = try #require(switchOn.colorAt(x: 138, y: 24))
        #expect(onRight.redComponent > onRight.blueComponent + 0.10,
                "Enabled Keep Display Awake must emit warm golden illumination on the right")
        #expect(onRight.greenComponent > onRight.blueComponent + 0.04)
        #expect(abs(offRight.redComponent - offRight.blueComponent) < 0.04,
                "Keep Display Awake must stay neutral dark when off")
        // Verify inactive toolbox cards preserve the exact flat fill with no extra bevel border or switch track,
        // and center their label when off (leaving the far-left margin at flat fill while ON slides left).
        let offTopEdge = try #require(switchOff.colorAt(x: 140, y: 0))
        let offBody = try #require(switchOff.colorAt(x: 140, y: 24))
        #expect(abs(offTopEdge.redComponent - offBody.redComponent) < 0.02,
                "Inactive Keep Display Awake must match the flat background without extra top bevel chrome or a switch track")
        let offLeftMargin = try #require(switchOff.colorAt(x: 20, y: 24))
        let onLeftIcon = try #require(switchOn.colorAt(x: 20, y: 24))
        #expect(abs(offLeftMargin.redComponent - offBody.redComponent) < 0.02,
                "Inactive Keep Display Awake must center its icon and label instead of pinning them to the left edge")
        #expect(onLeftIcon.redComponent > offLeftMargin.redComponent + 0.15,
                "Active Keep Display Awake must align its sun icon to the left to clear room for the right glow")

        let toggleOff = try render(
            LuminousToggleCard(title: "防止空闲休眠", symbol: "moon.zzz.fill", isOn: false, isDisabled: false, accentColor: .blue, height: 48) {},
            size: CGSize(width: 170, height: 48)
        )
        let toggleOn = try render(
            LuminousToggleCard(title: "防止空闲休眠", symbol: "moon.zzz.fill", isOn: true, isDisabled: false, accentColor: .blue, height: 48) {},
            size: CGSize(width: 170, height: 48)
        )
        let offGlow = try #require(toggleOff.colorAt(x: 138, y: 24))
        let onGlow = try #require(toggleOn.colorAt(x: 138, y: 24))
        #expect(onGlow.blueComponent > onGlow.redComponent + 0.08,
                "Enabled luminous toggle card must emit its semantic accent glow on the right")
        #expect(abs(offGlow.blueComponent - offGlow.redComponent) < 0.04,
                "Inactive luminous toggle card must stay neutral")
        let toggleOffTop = try #require(toggleOff.colorAt(x: 140, y: 0))
        #expect(abs(toggleOffTop.redComponent - offGlow.redComponent) < 0.02,
                "Inactive luminous toggle card must match the flat background with no bevel border or switch track")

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

        func renderGlow(pointer: CGPoint?, isActive: Bool = false, isEnabled: Bool = true,
                        driftOffset: CGSize = .zero) throws -> NSBitmapImageRep {
            try render(
                LuminousGlowOverlay(
                    primaryColor: Color(red: 0.98, green: 0.68, blue: 0.12),
                    coreColor: Color(red: 1.0, green: 0.92, blue: 0.60),
                    secondaryColor: Color(red: 0.78, green: 0.44, blue: 0.04),
                    pointer: pointer,
                    isActive: isActive,
                    isEnabled: isEnabled,
                    restingNormalized: CGPoint(x: 0.86, y: 0.50),
                    driftOffset: driftOffset
                ),
                size: cardSize
            )
        }
        // Inactive hover follows the mouse pointer across the card.
        let leftHover = try renderGlow(pointer: CGPoint(x: 24, y: 24), isActive: false)
        let rightHover = try renderGlow(pointer: CGPoint(x: 146, y: 24), isActive: false)
        let leftAtLeft = try #require(leftHover.colorAt(x: 24, y: 24))
        let rightAtLeft = try #require(leftHover.colorAt(x: 146, y: 24))
        let leftAtRight = try #require(rightHover.colorAt(x: 24, y: 24))
        let rightAtRight = try #require(rightHover.colorAt(x: 146, y: 24))
        #expect(leftAtLeft.redComponent > rightAtLeft.redComponent + 0.08,
                "Inactive hover on the left must move the luminous glow to the left side")
        #expect(rightAtRight.redComponent > leftAtRight.redComponent + 0.08,
                "Inactive hover on the right must move the luminous glow to the right side")

        // Active state ignores mouse chasing and stays gently drifting on its resting side.
        let activeWithLeftPointer = try renderGlow(pointer: CGPoint(x: 24, y: 24), isActive: true)
        let activeLeftPixel = try #require(activeWithLeftPointer.colorAt(x: 24, y: 24))
        let activeRightPixel = try #require(activeWithLeftPointer.colorAt(x: 146, y: 24))
        #expect(activeRightPixel.redComponent > activeLeftPixel.redComponent + 0.15,
                "Active controls must stay anchored to their gentle ambient zone instead of chasing the mouse")

        // Verify active drift uses non-uniform independent phase/speed paths across distinct buttons.
        let seedA = LuminousGlowGeometry.driftSeed(for: "keepDisplayAwake.保持亮屏")
        let seedB = LuminousGlowGeometry.driftSeed(for: "toggle.laptopcomputer.防止空闲休眠")
        let driftA = LuminousGlowGeometry.organicDrift(at: 12.5, seed: seedA, amplitudeX: 8, amplitudeY: 3)
        let driftB = LuminousGlowGeometry.organicDrift(at: 12.5, seed: seedB, amplitudeX: 8, amplitudeY: 3)
        #expect(seedA != seedB)
        #expect(abs(driftA.width - driftB.width) > 0.5 || abs(driftA.height - driftB.height) > 0.3,
                "Distinct active controls must drift independently rather than moving in lockstep")

        let disabledHover = try renderGlow(pointer: CGPoint(x: 24, y: 24), isActive: true, isEnabled: false)
        let disabledAtLeft = try #require(disabledHover.colorAt(x: 24, y: 24))
        let disabledAtRight = try #require(disabledHover.colorAt(x: 146, y: 24))
        #expect(disabledAtLeft.redComponent < 0.05 && disabledAtRight.redComponent < 0.05,
                "Disabled controls must not illuminate anywhere")

        if let output = ProcessInfo.processInfo.environment["ZISLA_VISUAL_OUTPUT"] {
            let toolboxPreview = VStack(spacing: 8) {
                HStack(spacing: 8) {
                    MechanicalPowerSwitch(title: "保持亮屏", isOn: true, isEnabled: true, height: 48) { false }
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

    @Test
    func mechanicalTimerKeepsHalfWidthSplitButtonsAndAllowsClosingIdleCountdowns() async throws {
        let suite = "MechanicalTimerTests.SplitButtons.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let service = PomodoroService(
            notificationRequestHandler: { _ in },
            defaults: defaults,
            completionSoundHandler: {},
            now: { Date(timeIntervalSince1970: 10_000) }
        )
        defer { service.stop() }

        func element(_ identifier: String, in host: NSView) -> NSObject? {
            func descendants(_ object: NSObject) -> [NSObject] {
                let children = object.responds(to: NSSelectorFromString("accessibilityChildren"))
                    ? object.value(forKey: "accessibilityChildren") as? [NSObject] ?? [] : []
                return [object] + children.flatMap(descendants)
            }
            return descendants(host).first {
                $0.responds(to: NSSelectorFromString("accessibilityIdentifier"))
                    && $0.value(forKey: "accessibilityIdentifier") as? String == identifier
            }
        }

        let content = ToolboxTimerPanel(service: service)
            .environment(\.islandControlStyle, .skeuomorphic)
            .environment(\.colorScheme, .dark)
            .frame(width: 236, height: 160)
        let host = NSHostingView(rootView: content)
        let panel = NSPanel(contentRect: CGRect(x: -10000, y: -10000, width: 236, height: 160),
                            styleMask: .borderless, backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.contentView = host
        defer { panel.contentView = nil; panel.close() }

        func layout() async {
            for _ in 0..<4 {
                host.layoutSubtreeIfNeeded()
                await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
            }
        }

        await layout()
        let idleToggle = try #require(element("toolbox.toggleTimer.pomodoro", in: host) as? any NSAccessibilityElementProtocol).accessibilityFrame()
        #expect(element("toolbox.cancelTimer.pomodoro", in: host) == nil,
                "A single idle mechanical timer must hide the cancel button until started")

        service.toggleStartPause()
        await layout()
        let runningToggle = try #require(element("toolbox.toggleTimer.pomodoro", in: host) as? any NSAccessibilityElementProtocol).accessibilityFrame()
        let runningCancel = try #require(element("toolbox.cancelTimer.pomodoro", in: host) as? any NSAccessibilityElementProtocol).accessibilityFrame()
        #expect(abs(runningToggle.width - runningCancel.width) < 1.0,
                "Single mechanical timer toggle and cancel buttons must split 50/50 while running")
        #expect(idleToggle.width > runningToggle.width * 1.6,
                "Single idle mechanical timer start button must expand to fill the row without cancel")

        service.toggleStartPause()
        await layout()
        let pausedToggle = try #require(element("toolbox.toggleTimer.pomodoro", in: host) as? any NSAccessibilityElementProtocol).accessibilityFrame()
        let pausedCancel = try #require(element("toolbox.cancelTimer.pomodoro", in: host) as? any NSAccessibilityElementProtocol).accessibilityFrame()
        #expect(abs(pausedToggle.width - pausedCancel.width) < 1.0,
                "Paused single mechanical timer must keep 50/50 split buttons")

        service.reset()
        let addedID = service.addCountdown(name: "Tea", duration: 300)
        await layout()
        #expect(service.countdowns.first { $0.id == addedID }?.engine.phase == .idle)
        let compactToggleObj = try #require(element("toolbox.toggleTimer.\(addedID.uuidString)", in: host))
        let compactCancelObj = try #require(element("toolbox.cancelTimer.\(addedID.uuidString)", in: host))
        let compactToggle = try #require(compactToggleObj as? any NSAccessibilityElementProtocol).accessibilityFrame()
        let compactCancel = try #require(compactCancelObj as? any NSAccessibilityElementProtocol).accessibilityFrame()
        #expect(abs(compactToggle.width - compactCancel.width) < 1.0,
                "Compact mechanical timer cards must keep equal half-width toggle and close buttons")

        _ = compactCancelObj.perform(NSSelectorFromString("accessibilityPerformPress"))
        await layout()
        #expect(service.countdowns.isEmpty,
                "Newly added idle mechanical timers must be closable directly without starting first")
    }

    @Test
    func mechanicalRotaryKnobRotatesClampsAndHandlesAccessibilityAndDisabledInput() throws {
        #expect(abs(MechanicalRotaryKnobView.indicatorAngleRadians(for: 0) - 135 * .pi / 180) < 0.001)
        #expect(abs(MechanicalRotaryKnobView.indicatorAngleRadians(for: 0.5) - 270 * .pi / 180) < 0.001)
        #expect(abs(MechanicalRotaryKnobView.indicatorAngleRadians(for: 1) - 405 * .pi / 180) < 0.001)
        #expect(MechanicalRotaryKnobView.adjustedValue(0.5, deltaX: 0, deltaY: -70) == 1.0)
        #expect(MechanicalRotaryKnobView.adjustedValue(0.5, deltaX: 0, deltaY: 70) == 0.0)
        #expect(MechanicalRotaryKnobView.adjustedValue(0.5, deltaX: 35, deltaY: 0) == 0.75)

        let knob = MechanicalRotaryKnobView(frame: CGRect(x: 0, y: 0, width: 48, height: 48))
        knob.value = 0.5
        knob.accentColor = NSColor(calibratedRed: 0.24, green: 0.78, blue: 0.98, alpha: 1)
        var changes: [Double] = []
        knob.onChange = { changes.append($0) }

        func mouse(_ type: NSEvent.EventType, point: CGPoint) throws -> NSEvent {
            try #require(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                                            timestamp: 0, windowNumber: 0, context: nil, eventNumber: 1,
                                            clickCount: 1, pressure: 1))
        }
        knob.mouseDown(with: try mouse(.leftMouseDown, point: CGPoint(x: 24, y: 24)))
        knob.mouseDragged(with: try mouse(.leftMouseDragged, point: CGPoint(x: 24, y: 38)))
        knob.mouseUp(with: try mouse(.leftMouseUp, point: CGPoint(x: 24, y: 38)))
        #expect(knob.value > 0.5 && !changes.isEmpty)

        let afterDrag = knob.value
        #expect(knob.accessibilityPerformIncrement())
        #expect(abs(knob.value - min(1, afterDrag + 0.05)) < 0.011)
        #expect(knob.accessibilityPerformDecrement())
        #expect(abs(knob.value - afterDrag) < 0.011)

        knob.mouseDown(with: try mouse(.leftMouseDown, point: CGPoint(x: 24, y: 24)))
        knob.isEnabled = false
        let locked = knob.value
        let lockedChanges = changes
        knob.mouseDragged(with: try mouse(.leftMouseDragged, point: CGPoint(x: 24, y: 44)))
        knob.mouseUp(with: try mouse(.leftMouseUp, point: CGPoint(x: 24, y: 44)))
        knob.mouseDown(with: try mouse(.leftMouseDown, point: CGPoint(x: 24, y: 24)))
        knob.mouseDragged(with: try mouse(.leftMouseDragged, point: CGPoint(x: 24, y: 44)))
        #expect(!knob.accessibilityPerformIncrement())
        #expect(!knob.accessibilityPerformDecrement())
        #expect(knob.value == locked && changes == lockedChanges,
                "Disabled rotary knobs must reject mid-drag, fresh drag, and accessibility mutations")

        // Verify lit progress arc & muted dimming change rendered output at top-center (12 o'clock).
        func snapshot(value: Double, isMuted: Bool) throws -> NSBitmapImageRep {
            let view = MechanicalRotaryKnobView(frame: CGRect(x: 0, y: 0, width: 48, height: 48))
            view.value = value
            view.isMuted = isMuted
            view.accentColor = NSColor(calibratedRed: 0.24, green: 0.78, blue: 0.98, alpha: 1)
            let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: bitmap)
            return try #require(bitmap.converting(to: .sRGB, renderingIntent: .default))
        }
        let lowArc = try snapshot(value: 0.0, isMuted: false)
        let highArc = try snapshot(value: 0.95, isMuted: false)
        let mutedArc = try snapshot(value: 0.95, isMuted: true)
        let scale = CGFloat(highArc.pixelsWide) / 48.0
        let sampleX = Int((24.0 * scale).rounded())
        let sampleY = Int((5.0 * scale).rounded())
        let lowTop = try #require(lowArc.colorAt(x: sampleX, y: sampleY))
        let highTop = try #require(highArc.colorAt(x: sampleX, y: sampleY))
        let mutedTop = try #require(mutedArc.colorAt(x: sampleX, y: sampleY))
        #expect(highTop.blueComponent > lowTop.blueComponent + 0.25,
                "High level must illuminate the top progress arc of the rotary knob")
        #expect(highTop.blueComponent > mutedTop.blueComponent + 0.15,
                "Muted rotary knob must dim its luminous progress arc")
    }

    @Test
    func mechanicalMuteButtonAndMicrophoneMeterDistinguishActiveStates() throws {
        func render(_ view: some View, size: CGSize) throws -> NSBitmapImageRep {
            let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height)
                .background(.black)
                .environment(\.colorScheme, .dark)
                .environment(\.islandControlStyle, .skeuomorphic))
            renderer.scale = 1
            let image = try #require(renderer.cgImage)
            return try #require(NSBitmapImageRep(cgImage: image).converting(to: .sRGB, renderingIntent: .default))
        }

        let unmutedButton = try render(
            MechanicalMuteButton(
                isMuted: false,
                mutedSymbol: "speaker.slash.fill",
                unmutedSymbol: "speaker.wave.2.fill",
                isEnabled: true,
                helpText: "静音",
                accessibilityLabelText: "静音"
            ) {},
            size: CGSize(width: 34, height: 28)
        )
        let mutedButton = try render(
            MechanicalMuteButton(
                isMuted: true,
                mutedSymbol: "speaker.slash.fill",
                unmutedSymbol: "speaker.wave.2.fill",
                isEnabled: true,
                helpText: "取消静音",
                accessibilityLabelText: "取消静音"
            ) {},
            size: CGSize(width: 34, height: 28)
        )
        let unmutedCenter = try #require(unmutedButton.colorAt(x: 10, y: 14))
        let mutedCenter = try #require(mutedButton.colorAt(x: 10, y: 14))
        #expect(mutedCenter.redComponent > unmutedCenter.redComponent + 0.12,
                "Muted tactile button must glow with warm amber warning light")

        let silentMeter = try render(
            MechanicalMicrophoneMeterBar(rootMeanSquare: 0, isMuted: false),
            size: CGSize(width: 240, height: 22)
        )
        let speakingMeter = try render(
            MechanicalMicrophoneMeterBar(rootMeanSquare: 0.25, isMuted: false),
            size: CGSize(width: 240, height: 22)
        )
        let mutedMeter = try render(
            MechanicalMicrophoneMeterBar(rootMeanSquare: 0.25, isMuted: true),
            size: CGSize(width: 240, height: 22)
        )
        func maxGreen(in bitmap: NSBitmapImageRep) throws -> CGFloat {
            try (8..<36).map { x in
                try #require(bitmap.colorAt(x: x, y: 11)).greenComponent
            }.max() ?? 0
        }
        let silentLED = try maxGreen(in: silentMeter)
        let speakingLED = try maxGreen(in: speakingMeter)
        let mutedLED = try maxGreen(in: mutedMeter)
        #expect(speakingLED > silentLED + 0.20,
                "Active speech must illuminate emerald LEDs in the skeuomorphic VU meter")
        #expect(speakingLED > mutedLED + 0.20,
                "Muted microphone must suppress illuminated LEDs in the VU meter")

        if let output = ProcessInfo.processInfo.environment["ZISLA_VISUAL_OUTPUT"] {
            let avPreview = VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    HStack(spacing: 12) {
                        MechanicalRotaryKnob(
                            value: 0.49,
                            isEnabled: true,
                            isMuted: false,
                            accentColor: NSColor(calibratedRed: 0.24, green: 0.78, blue: 0.98, alpha: 1),
                            accessibilityLabelText: "系统输出音量"
                        ) { _ in }
                            .frame(width: 48, height: 48)
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Label("系统输出音量", systemImage: "speaker.wave.2.fill")
                                    .font(.system(size: 12, weight: .medium))
                                Spacer(minLength: 4)
                                Text("49%")
                                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                MechanicalMuteButton(
                                    isMuted: false,
                                    mutedSymbol: "speaker.slash.fill",
                                    unmutedSymbol: "speaker.wave.2.fill",
                                    isEnabled: true,
                                    size: CGSize(width: 30, height: 22),
                                    helpText: "静音",
                                    accessibilityLabelText: "静音"
                                ) {}
                            }
                            MechanicalFaderSlider(title: "系统输出音量", value: 0.49, isEnabled: true, accentColor: .cyan) { _ in }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Color.fillCard, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                    HStack(spacing: 12) {
                        MechanicalRotaryKnob(
                            value: 0.99,
                            isEnabled: true,
                            isMuted: false,
                            accentColor: NSColor(calibratedRed: 0.98, green: 0.74, blue: 0.22, alpha: 1),
                            accessibilityLabelText: "屏幕亮度"
                        ) { _ in }
                            .frame(width: 48, height: 48)
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Label("屏幕亮度", systemImage: "sun.max.fill")
                                    .font(.system(size: 12, weight: .medium))
                                Spacer(minLength: 4)
                                Text("99%")
                                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                            MechanicalFaderSlider(
                                title: "屏幕亮度",
                                value: 0.99,
                                isEnabled: true,
                                accentColor: Color(red: 0.98, green: 0.74, blue: 0.22)
                            ) { _ in }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Color.fillCard, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                HStack(spacing: 12) {
                    Label("麦克风静音", systemImage: "mic.fill")
                        .font(.system(size: 12, weight: .medium))
                        .frame(width: 140, alignment: .leading)
                    MechanicalMicrophoneMeterBar(rootMeanSquare: 0.35, isMuted: false)
                    MechanicalMicPlugGraphic(unplugProgress: 0, isEnabled: true, isHovering: false)
                        .frame(width: 66, height: 24)
                    MechanicalMicPlugGraphic(unplugProgress: 1, isEnabled: true, isHovering: false)
                        .frame(width: 66, height: 24)
                }
                .padding(12)
                .background(Color.fillCard, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                HStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.green.opacity(0.8))
                        .frame(width: 32, height: 32)
                    Text("QQ音乐")
                        .font(.system(size: 12, weight: .medium))
                        .frame(width: 90, alignment: .leading)
                    MechanicalFaderSlider(title: "QQ音乐", value: 0.92, isEnabled: true, accentColor: .cyan) { _ in }
                    Text("92%")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .frame(width: 36, alignment: .trailing)
                    MechanicalMuteButton(
                        isMuted: false,
                        mutedSymbol: "speaker.slash.fill",
                        unmutedSymbol: "speaker.wave.2.fill",
                        isEnabled: true,
                        size: CGSize(width: 34, height: 28),
                        helpText: "静音",
                        accessibilityLabelText: "静音"
                    ) {}
                }
                .padding(12)
                .background(Color.fillCard, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .padding(14)
            let host = NSHostingView(rootView: avPreview
                .frame(width: 720, height: 224)
                .background(Color(white: 0.14))
                .environment(\.colorScheme, .dark)
                .environment(\.islandControlStyle, .skeuomorphic))
            host.frame = CGRect(x: 0, y: 0, width: 720, height: 224)
            host.layoutSubtreeIfNeeded()
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let data = try #require(bitmap.representation(using: .png, properties: [:]))
            let dir = URL(fileURLWithPath: output, isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try data.write(to: dir.appendingPathComponent("skeuomorphic-av-controls-preview.png"))
        }
    }

    @Test
    func mechanicalMicPlugAndMicroAnimationsRenderDistinctInteractiveStates() throws {
        func render(
            _ view: some View,
            size: CGSize,
            background: Color = .black,
            usesPureWhiteIdleStyle: Bool = false
        ) throws -> NSBitmapImageRep {
            let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height)
                .background(background)
                .environment(\.colorScheme, .dark)
                .environment(\.islandControlStyle, .skeuomorphic))
            renderer.scale = 1
            let image = try #require(renderer.cgImage)
            return try #require(NSBitmapImageRep(cgImage: image).converting(to: .sRGB, renderingIntent: .default))
        }

        // Plugged vs unplugged mic jack: LED flips green -> red and gold TRS shaft appears in gap.
        let plugged = try render(
            MechanicalMicPlugGraphic(unplugProgress: 0, isEnabled: true, isHovering: false),
            size: CGSize(width: 66, height: 24)
        )
        let unplugged = try render(
            MechanicalMicPlugGraphic(unplugProgress: 1, isEnabled: true, isHovering: false),
            size: CGSize(width: 66, height: 24)
        )
        let pluggedLED = try #require(plugged.colorAt(x: 11, y: 12))
        let unpluggedLED = try #require(unplugged.colorAt(x: 11, y: 12))
        #expect(pluggedLED.greenComponent > pluggedLED.redComponent + 0.15,
                "Plugged microphone jack LED must glow green when live")
        #expect(unpluggedLED.redComponent > unpluggedLED.greenComponent + 0.15,
                "Unplugged microphone jack LED must turn coral red when muted")

        let pluggedGap = try #require(plugged.colorAt(x: 24, y: 12))
        let unpluggedGap = try #require(unplugged.colorAt(x: 24, y: 12))
        #expect(unpluggedGap.redComponent > unpluggedGap.blueComponent + 0.25,
                "Unplugging the microphone cable must reveal the warm gold TRS pin in the gap")
        #expect(abs(pluggedGap.redComponent - pluggedGap.blueComponent) < 0.08,
                "Plugged microphone must hide the gold TRS pin inside the socket")

        // Verify pure micro-animation motion math.
        #expect(abs(MechanicalMicroAnimationMath.broomSweepDegrees(phase: 0.25) - 24) < 0.01)
        #expect(abs(MechanicalMicroAnimationMath.broomSweepDegrees(phase: 0.75) + 24) < 0.01)
        let dumpMid = MechanicalMicroAnimationMath.trashDumpMotion(phase: 0.5)
        #expect(dumpMid.lidOpen > 0.9 && dumpMid.tiltDegrees < -20)
        #expect(MechanicalMicroAnimationMath.screenWipeProgress(phase: 0.5) > 0.99)
        #expect(MechanicalMicroAnimationMath.keyBounce(index: 0, phase: 0.25) > 0.95)
        #expect(MechanicalMicroAnimationMath.ethernetPlugGap(phase: 0.0) < 0.01)
        #expect(MechanicalMicroAnimationMath.ethernetPlugGap(phase: 0.5) > 0.99)
        let writeLine1 = MechanicalMicroAnimationMath.penWriteProgress(phase: 0.25)
        let writeLine2 = MechanicalMicroAnimationMath.penWriteProgress(phase: 0.75)
        #expect(writeLine1.lineIndex == 0 && abs(writeLine1.progress - 0.5) < 0.01)
        #expect(writeLine2.lineIndex == 1 && abs(writeLine2.progress - 0.5) < 0.01)
        let stackFirst = MechanicalMicroAnimationMath.stackedEnvelopeDrop(index: 0, phase: 0.30)
        let stackThirdEarly = MechanicalMicroAnimationMath.stackedEnvelopeDrop(index: 2, phase: 0.30)
        let stackThirdSettled = MechanicalMicroAnimationMath.stackedEnvelopeDrop(index: 2, phase: 0.85)
        #expect(stackFirst.drop < 0.01 && stackFirst.opacity == 1)
        #expect(stackThirdEarly.opacity == 0)
        #expect(stackThirdSettled.drop < 0.01 && stackThirdSettled.opacity == 1)

        // Verify report chart, soundwave equalizer, and universal living icon motion math.
        #expect(MechanicalMicroAnimationMath.reportBarHeight(index: 0, phase: 0) < MechanicalMicroAnimationMath.reportBarHeight(index: 3, phase: 0))
        #expect(abs(MechanicalMicroAnimationMath.reportBarHeight(index: 1, phase: 0.25) - MechanicalMicroAnimationMath.reportBarHeight(index: 1, phase: 0.75)) > 0.05)
        let waveA = MechanicalMicroAnimationMath.soundWaveBarHeight(index: 0, phase: 0.2)
        let waveB = MechanicalMicroAnimationMath.soundWaveBarHeight(index: 2, phase: 0.2)
        #expect(waveA >= 0.20 && waveA <= 1.0 && abs(waveA - waveB) > 0.02)

        #expect(SkeuomorphicSymbolBehavior.behavior(for: "arrow.clockwise") == .spin360)
        #expect(SkeuomorphicSymbolBehavior.behavior(for: "gearshape.fill") == .gearTurn)
        #expect(SkeuomorphicSymbolBehavior.behavior(for: "lock.shield") == .wiggleTilt)
        #expect(SkeuomorphicSymbolBehavior.behavior(for: "doc.on.clipboard") == .liftBounce)
        #expect(SkeuomorphicSymbolBehavior.behavior(for: "plus") == .quarterTurnPop)
        #expect(SkeuomorphicSymbolBehavior.behavior(for: "heart.fill") == .heartbeatPulse)
        #expect(SkeuomorphicSymbolBehavior.behavior(for: "square.and.pencil") == .nudgeWrite)
        let restTf = SkeuomorphicSymbolBehavior.spin360.transform(at: 0)
        let midSpin = SkeuomorphicSymbolBehavior.spin360.transform(at: 0.5)
        let endSpin = SkeuomorphicSymbolBehavior.spin360.transform(at: 1.0)
        #expect(restTf.degrees == 0 && restTf.scale == 1)
        #expect(abs(midSpin.degrees - 180) < 0.01, "One-shot refresh spin must reach 180 degrees halfway through a single turn")
        #expect(endSpin.degrees == 0 && endSpin.scale == 1, "One-shot animations must settle cleanly back to rest")
        #expect(MechanicalMicroAnimationMath.oneShotPhase(elapsed: 0.25, duration: 0.5) == 0.5)
        #expect(MechanicalMicroAnimationMath.oneShotPhase(elapsed: 0.60, duration: 0.5) == 0,
                "Elapsed time past one cycle must return 0 instead of looping indefinitely")
        #expect(SkeuomorphicSymbolBehavior.behavior(for: "arrow.clockwise") == .spin360)
        #expect(SkeuomorphicSymbolBehavior.behavior(for: "arrowshape.turn.up.left") == .nudgeHorizontal)
        #expect(SkeuomorphicSymbolBehavior.behavior(for: "paperclip") == .wiggleTilt)
        #expect(SkeuomorphicSymbolBehavior.behavior(for: "paperplane.fill") == .liftBounce)
        #expect(SkeuomorphicSymbolBehavior.behavior(for: "arrow.left.arrow.right.square") == .nudgeHorizontal)
        #expect(SkeuomorphicSymbolBehavior.behavior(for: "chevron.left") == .nudgeHorizontal)

        // Verify Background Sound soundwave icon lifts its mute slash and turns green when hovered.
        let waveStopped = try render(MechanicalSoundWaveIcon(isPlaying: false, isHovered: false), size: CGSize(width: 24, height: 24))
        let waveHovered = try render(MechanicalSoundWaveIcon(isPlaying: false, isHovered: true), size: CGSize(width: 24, height: 24))
        let stoppedCenter = try #require(waveStopped.colorAt(x: 12, y: 12))
        let hoveredCenter = try #require(waveHovered.colorAt(x: 12, y: 12))
        #expect(hoveredCenter.greenComponent > hoveredCenter.redComponent + 0.15,
                "Hovering Background Sound must wake the soundwave bars in lively green")
        #expect(abs(stoppedCenter.greenComponent - stoppedCenter.redComponent) < 0.05,
                "Stopped non-hovered Background Sound must stay neutral")

        let allActionKinds: [(MechanicalActionIconKind, Color)] = [
            (.broomSweep, .zislaSuccess),
            (.trashDump, .zislaWarning),
            (.screenWipe, .cyan),
            (.keyboardSweep, .zislaWarning),
            (.teleprompterScroll, .cyan),
            (.mirrorReflect, .indigo),
            (.ethernetPlug, .cyan),
            (.penOnEnvelope, .accentColor),
            (.envelopeStack, .zislaSuccess),
            (.penOnPaper, Color(red: 0.98, green: 0.74, blue: 0.22)),
            (.reportChart, .accentColor),
        ]
        let pureWhitePixelMinimums: [MechanicalActionIconKind: Int] = [
            .broomSweep: 15,
            .trashDump: 15,
            .screenWipe: 20,
            .keyboardSweep: 20,
        ]
        let otherActionKinds: Set<MechanicalActionIconKind> = [.penOnEnvelope, .envelopeStack, .penOnPaper]
        for (kind, accent) in allActionKinds {
            let resting = try render(
                MechanicalActionIcon(
                    kind: kind,
                    accentColor: accent,
                    isHovered: false,
                    isActive: false,
                    burstToken: 0,
                    size: 16,
                    usesPureWhiteIdleStyle: false
                ),
                size: CGSize(width: 24, height: 24)
            )
            let hovered = try render(
                MechanicalActionIcon(
                    kind: kind,
                    accentColor: accent,
                    isHovered: true,
                    isActive: false,
                    burstToken: 0,
                    size: 16,
                    usesPureWhiteIdleStyle: false
                ),
                size: CGSize(width: 24, height: 24)
            )
            let restingMaxChroma = maxChroma(in: resting)
            let hoveredMaxChroma = maxChroma(in: hovered)
            #expect(restingMaxChroma < 0.05, "Resting \(kind) icon must stay monochrome white")
            #expect(hoveredMaxChroma > 0.12, "Hovered \(kind) icon must become colored")
            if let minimum = pureWhitePixelMinimums[kind] {
                let pureWhiteResting = try render(
                    MechanicalActionIcon(
                        kind: kind,
                        accentColor: accent,
                        isHovered: false,
                        isActive: false,
                        burstToken: 0,
                        size: 16,
                        usesPureWhiteIdleStyle: true
                    ),
                    size: CGSize(width: 24, height: 24)
                )
                #expect(pureWhitePixelCount(in: pureWhiteResting) >= minimum,
                        "Resting \(kind) icon must render a pure white shape on Toolbox")
            } else if otherActionKinds.contains(kind) {
                #expect(pureWhitePixelCount(in: resting) < 20, "Other circular action icons must keep their existing appearance")
            }
        }

        let transparentBackground = Color(red: 0.19, green: 0.42, blue: 0.71)
        let interiorFillCases: [(kind: MechanicalActionIconKind, accent: Color, point: CGPoint, tolerance: CGFloat)] = [
            (.screenWipe, .cyan, CGPoint(x: 12, y: 12), 0.06),
            (.keyboardSweep, .zislaWarning, CGPoint(x: 12, y: 12), 0.06),
            (.trashDump, .zislaWarning, CGPoint(x: 14, y: 14), 0.10),
        ]
        for (kind, accent, point, tolerance) in interiorFillCases {
            let resting = try render(
                MechanicalActionIcon(
                    kind: kind,
                    accentColor: accent,
                    isHovered: false,
                    isActive: false,
                    burstToken: 0,
                    size: 16,
                    usesPureWhiteIdleStyle: true
                ),
                size: CGSize(width: 24, height: 24),
                background: transparentBackground,
                usesPureWhiteIdleStyle: true
            )
            let hovered = try render(
                MechanicalActionIcon(
                    kind: kind,
                    accentColor: accent,
                    isHovered: true,
                    isActive: false,
                    burstToken: 0,
                    size: 16,
                    usesPureWhiteIdleStyle: true
                ),
                size: CGSize(width: 24, height: 24),
                background: transparentBackground,
                usesPureWhiteIdleStyle: true
            )
            let restingInterior = try #require(resting.colorAt(x: Int(point.x), y: Int(point.y)))
            let hoveredInterior = try #require(hovered.colorAt(x: Int(point.x), y: Int(point.y)))
            #expect(abs(restingInterior.redComponent - 0.19) < tolerance
                && abs(restingInterior.greenComponent - 0.42) < tolerance
                && abs(restingInterior.blueComponent - 0.71) < tolerance,
                "Resting \(kind) icon interior must show the background")
            #expect(abs(hoveredInterior.redComponent - 0.19) > 0.08
                || abs(hoveredInterior.greenComponent - 0.42) > 0.08
                || abs(hoveredInterior.blueComponent - 0.71) > 0.08,
                "Hovered \(kind) icon must keep its highlighted fill")
        }

        if let output = ProcessInfo.processInfo.environment["ZISLA_VISUAL_OUTPUT"] {
            let preview = VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    HStack(spacing: 5) {
                        MechanicalActionIcon(kind: .reportChart, accentColor: .accentColor, isHovered: true, isActive: false, burstToken: 0, size: 15)
                        Text("查看历史记录").font(.system(size: 10, weight: .semibold))
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(Color.fillControl, in: Capsule())

                    HStack(spacing: 2) {
                        MechanicalSoundWaveIcon(isPlaying: false, isHovered: false)
                        Text("背景音").font(.system(size: 10, weight: .semibold))
                    }
                    .padding(.horizontal, 6)
                    .frame(height: 28)
                    .background(Color.fillControl, in: Capsule())

                    HStack(spacing: 2) {
                        MechanicalSoundWaveIcon(isPlaying: false, isHovered: true)
                        Text("背景音").font(.system(size: 10, weight: .semibold))
                    }
                    .padding(.horizontal, 6)
                    .frame(height: 28)
                    .background(Color.fillControl, in: Capsule())

                    SystemMonitorMiniActionButton(title: "释放", help: "释放", iconAnimation: .broomSweep, accentColor: .zislaSuccess) {}
                    SystemMonitorMiniActionButton(title: "清理", help: "清理", iconAnimation: .trashDump, accentColor: .zislaWarning) {}
                    SystemMonitorMiniActionButton(title: "切换网络", help: "切换网络", iconAnimation: .ethernetPlug, accentColor: .cyan) {}
                }
                HStack(spacing: 8) {
                    MechanicalCircularActionButton(flatSymbol: "square.and.pencil", iconAnimation: .penOnEnvelope, accentColor: .accentColor, help: "发邮件") {}
                    MechanicalCircularActionButton(flatSymbol: "checkmark.circle", iconAnimation: .envelopeStack, accentColor: .zislaSuccess, help: "全部已读") {}
                    MechanicalCircularActionButton(flatSymbol: "plus", iconAnimation: .penOnPaper, accentColor: Color(red: 0.98, green: 0.74, blue: 0.22), help: "新建随记") {}
                    ForEach([
                        ("清理屏幕", MechanicalActionIconKind.screenWipe, Color.cyan),
                        ("清理键盘", MechanicalActionIconKind.keyboardSweep, Color.zislaWarning),
                        ("提词器", MechanicalActionIconKind.teleprompterScroll, Color.cyan),
                        ("镜子", MechanicalActionIconKind.mirrorReflect, Color.indigo),
                    ], id: \.0) { title, kind, color in
                        HStack(spacing: 4) {
                            MechanicalActionIcon(kind: kind, accentColor: color, isHovered: true, isActive: false, burstToken: 0, size: 16)
                            Text(title).font(.system(size: 10, weight: .semibold))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(Color.fillCard, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
            }
            .padding(12)
            let sheet = try render(preview, size: CGSize(width: 580, height: 104))
            let data = try #require(sheet.representation(using: .png, properties: [:]))
            let dir = URL(fileURLWithPath: output, isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try data.write(to: dir.appendingPathComponent("skeuomorphic-micro-animations-preview.png"))
        }
    }

    private func maxChroma(in bitmap: NSBitmapImageRep) -> CGFloat {
        var peak: CGFloat = 0
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                      color.alphaComponent > 0.1 else { continue }
                let chroma = max(color.redComponent, color.greenComponent, color.blueComponent)
                    - min(color.redComponent, color.greenComponent, color.blueComponent)
                peak = max(peak, chroma)
            }
        }
        return peak
    }

    private func pureWhitePixelCount(in bitmap: NSBitmapImageRep) -> Int {
        var count = 0
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                      color.alphaComponent > 0.9,
                      min(color.redComponent, color.greenComponent, color.blueComponent) > 0.98 else { continue }
                count += 1
            }
        }
        return count
    }
}
