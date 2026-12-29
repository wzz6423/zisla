import AppKit
import CoreGraphics
import Foundation
import Testing
import UniformTypeIdentifiers
import ZislaCore
@testable import ZislaKit
@testable import Zisla

@Suite(.serialized)
@MainActor
struct AgentChatAppshotTests {
    private static let sampleModel = AgentChatModel(
        reference: .local(UUID()),
        name: "qwen-test",
        endpoint: "http://127.0.0.1:11434/v1",
        accountID: nil,
        protocolKind: .openAICompatible
    )

    @Test
    func doubleTapDetectorTriggersForCommandAndOptionAndResetsOnInterrupts() {
        var detector = AgentChatAppshotDoubleTap()
        let leftCommand: UInt32 = 55
        let cmdFlag: CGEventFlags = .maskCommand

        // Quick double-tap triggers on the second release.
        let e1 = AgentChatAppshotDoubleTap.event(
            for: .flagsChanged, keyCode: leftCommand, flags: cmdFlag, timestamp: 1.00,
            targetKeyCode: leftCommand, targetFlag: cmdFlag
        )
        let e2 = AgentChatAppshotDoubleTap.event(
            for: .flagsChanged, keyCode: leftCommand, flags: [], timestamp: 1.10,
            targetKeyCode: leftCommand, targetFlag: cmdFlag
        )
        let e3 = AgentChatAppshotDoubleTap.event(
            for: .flagsChanged, keyCode: leftCommand, flags: cmdFlag, timestamp: 1.25,
            targetKeyCode: leftCommand, targetFlag: cmdFlag
        )
        let e4 = AgentChatAppshotDoubleTap.event(
            for: .flagsChanged, keyCode: leftCommand, flags: [], timestamp: 1.35,
            targetKeyCode: leftCommand, targetFlag: cmdFlag
        )
        #expect(detector.handle(e1!) == false)
        #expect(detector.handle(e2!) == false)
        #expect(detector.handle(e3!) == false)
        #expect(detector.handle(e4!) == true)

        // Third tap after a trigger starts over and does not fire immediately.
        #expect(detector.handle(.modifierDown(1.45)) == false)
        #expect(detector.handle(.modifierUp(1.52)) == false)
        #expect(detector.handle(.modifierDown(1.62)) == false)
        #expect(detector.handle(.modifierUp(1.70)) == true)

        // Key-down between taps (e.g. Command-C Command-V) resets the detector.
        let keyDown = AgentChatAppshotDoubleTap.event(
            for: .keyDown, keyCode: 8, flags: cmdFlag, timestamp: 2.05,
            targetKeyCode: leftCommand, targetFlag: cmdFlag
        )
        #expect(keyDown == .interrupt)
        #expect(detector.handle(.modifierDown(2.00)) == false)
        #expect(detector.handle(keyDown!) == false)
        #expect(detector.handle(.modifierUp(2.10)) == false)
        #expect(detector.handle(.modifierDown(2.20)) == false)
        #expect(detector.handle(.modifierUp(2.28)) == false)

        // Holding too long invalidates the tap.
        #expect(detector.handle(.modifierDown(3.00)) == false)
        #expect(detector.handle(.modifierUp(3.50)) == false)
        #expect(detector.handle(.modifierDown(3.60)) == false)
        #expect(detector.handle(.modifierUp(3.70)) == false)

        #expect(detector.handle(.interrupt) == false)
        // Waiting too long between taps treats the second tap as a new first tap.
        #expect(detector.handle(.modifierDown(4.00)) == false)
        #expect(detector.handle(.modifierUp(4.10)) == false)
        #expect(detector.handle(.modifierDown(4.70)) == false)
        #expect(detector.handle(.modifierUp(4.80)) == false)
        #expect(detector.handle(.modifierDown(4.95)) == false)
        #expect(detector.handle(.modifierUp(5.05)) == true)

        // Extra modifier flags (Shift/Option/Control/Fn) interrupt.
        for extra in [CGEventFlags.maskShift, .maskAlternate, .maskControl, .maskSecondaryFn] {
            let mapped = AgentChatAppshotDoubleTap.event(
                for: .flagsChanged, keyCode: leftCommand, flags: [cmdFlag, extra], timestamp: 6.00,
                targetKeyCode: leftCommand, targetFlag: cmdFlag
            )
            #expect(mapped == .interrupt)
        }

        // Works for non-Command modifiers such as Left Option, while rejecting Right Option.
        var optionDetector = AgentChatAppshotDoubleTap()
        let leftOption: UInt32 = 58
        let rightOption: UInt32 = 61
        let optFlag: CGEventFlags = .maskAlternate
        #expect(AgentChatAppshotDoubleTap.event(
            for: .flagsChanged, keyCode: rightOption, flags: optFlag, timestamp: 1.00,
            targetKeyCode: leftOption, targetFlag: optFlag
        ) == .interrupt)
        #expect(optionDetector.handle(AgentChatAppshotDoubleTap.event(
            for: .flagsChanged, keyCode: leftOption, flags: optFlag, timestamp: 1.00,
            targetKeyCode: leftOption, targetFlag: optFlag
        )!) == false)
        #expect(optionDetector.handle(AgentChatAppshotDoubleTap.event(
            for: .flagsChanged, keyCode: leftOption, flags: [], timestamp: 1.10,
            targetKeyCode: leftOption, targetFlag: optFlag
        )!) == false)
        #expect(optionDetector.handle(AgentChatAppshotDoubleTap.event(
            for: .flagsChanged, keyCode: leftOption, flags: optFlag, timestamp: 1.25,
            targetKeyCode: leftOption, targetFlag: optFlag
        )!) == false)
        #expect(optionDetector.handle(AgentChatAppshotDoubleTap.event(
            for: .flagsChanged, keyCode: leftOption, flags: [], timestamp: 1.32,
            targetKeyCode: leftOption, targetFlag: optFlag
        )!) == true)
    }

    @Test
    func tripleTapDetectorCountsCleanPressesAndResets() {
        var detector = AgentChatAppshotTripleTap()
        let keyU: UInt32 = 32
        let keyA: UInt32 = 0

        // Three quick presses trigger on the third keyDown; fourth press restarts from count 1.
        #expect(detector.handle(AgentChatAppshotTripleTap.event(
            for: .keyDown, keyCode: keyU, flags: [], isAutorepeat: false, isOwnAppFrontmost: false,
            timestamp: 1.00, targetKeyCode: keyU
        )!) == false)
        #expect(detector.handle(.keyDown(1.20)) == false)
        #expect(detector.handle(.keyDown(1.40)) == true)
        #expect(detector.handle(.keyDown(1.55)) == false)

        // Gap longer than maximumGap restarts the sequence at 1.
        #expect(detector.handle(.keyDown(2.20)) == false)
        #expect(detector.handle(.keyDown(2.35)) == false)
        #expect(detector.handle(.keyDown(2.50)) == true)

        // Interrupt from another key resets count.
        #expect(detector.handle(.keyDown(3.00)) == false)
        #expect(detector.handle(.keyDown(3.15)) == false)
        let otherKey = AgentChatAppshotTripleTap.event(
            for: .keyDown, keyCode: keyA, flags: [], isAutorepeat: false, isOwnAppFrontmost: false,
            timestamp: 3.25, targetKeyCode: keyU
        )
        #expect(otherKey == .interrupt)
        #expect(detector.handle(otherKey!) == false)
        #expect(detector.handle(.keyDown(3.35)) == false)

        // Autorepeat, modifiers, own app frontmost, flagsChanged, and mouse clicks all interrupt.
        #expect(AgentChatAppshotTripleTap.event(
            for: .keyDown, keyCode: keyU, flags: [], isAutorepeat: true, isOwnAppFrontmost: false,
            timestamp: 4.00, targetKeyCode: keyU
        ) == .interrupt)
        #expect(AgentChatAppshotTripleTap.event(
            for: .keyDown, keyCode: keyU, flags: .maskCommand, isAutorepeat: false, isOwnAppFrontmost: false,
            timestamp: 4.00, targetKeyCode: keyU
        ) == .interrupt)
        #expect(AgentChatAppshotTripleTap.event(
            for: .keyDown, keyCode: keyU, flags: .maskShift, isAutorepeat: false, isOwnAppFrontmost: false,
            timestamp: 4.00, targetKeyCode: keyU
        ) == .interrupt)
        #expect(AgentChatAppshotTripleTap.event(
            for: .keyDown, keyCode: keyU, flags: [], isAutorepeat: false, isOwnAppFrontmost: true,
            timestamp: 4.00, targetKeyCode: keyU
        ) == .interrupt)
        #expect(AgentChatAppshotTripleTap.event(
            for: .flagsChanged, keyCode: 55, flags: .maskCommand, isAutorepeat: false, isOwnAppFrontmost: false,
            timestamp: 4.00, targetKeyCode: keyU
        ) == .interrupt)
        #expect(AgentChatAppshotTripleTap.event(
            for: .leftMouseDown, keyCode: 0, flags: [], isAutorepeat: false, isOwnAppFrontmost: false,
            timestamp: 4.00, targetKeyCode: keyU
        ) == .interrupt)
        #expect(AgentChatAppshotTripleTap.event(
            for: .keyUp, keyCode: keyU, flags: [], isAutorepeat: false, isOwnAppFrontmost: false,
            timestamp: 4.00, targetKeyCode: keyU
        ) == nil)
    }

    @Test
    func triggerMonitorRoutesCombosSystemShortcutsPermissionsAndCleanup() {
        var registerCalls = 0
        var unregisterCalls = 0
        var nextResult: GlobalHotkeyRegistrationResult = .registered
        let monitor = AgentChatAppshotTriggerMonitor(
            hasInputMonitoringAccess: { false },
            isSystemShortcut: { $0.keyCode == 49 },
            registerHotkey: { _, _ in
                registerCalls += 1
                return (nextResult, { unregisterCalls += 1 })
            }
        )

        let combo = VoiceInputHotkeyPreset(keyCode: 0, carbonModifiers: 0x0800 | 0x0200, keyDisplayName: "A")
        let systemCombo = VoiceInputHotkeyPreset(keyCode: 49, carbonModifiers: 0x0100, keyDisplayName: "Space")
        let leftCommand = VoiceInputHotkeyPreset(
            keyCode: 55, carbonModifiers: 0x0100, keyDisplayName: "⌘", modifierSides: [.leftCommand]
        )

        #expect(monitor.start(hotkey: combo, onTrigger: {}) == .registered)
        #expect(registerCalls == 1)
        #expect(unregisterCalls == 0)

        // Starting again unregisters the previous binding before intercepting a system shortcut.
        #expect(monitor.start(hotkey: systemCombo, onTrigger: {}) == .registrationFailed)
        #expect(unregisterCalls == 1)
        #expect(registerCalls == 1)

        // Modifier-only hotkey without Input Monitoring never calls registerHotkey.
        #expect(monitor.start(hotkey: leftCommand, onTrigger: {}) == .inputMonitoringPermissionRequired)
        #expect(registerCalls == 1)

        // Plain single-key hotkey uses the triple-tap tap path, never Carbon registerHotkey.
        #expect(AgentChatAppshot.isTripleTapHotkey(AgentChatPlugin.Options.lumaDefaultAppshotHotkey) == true)
        #expect(AgentChatAppshot.isTripleTapHotkey(combo) == false)
        #expect(AgentChatAppshot.isTripleTapHotkey(leftCommand) == false)
        #expect(monitor.start(hotkey: AgentChatPlugin.Options.lumaDefaultAppshotHotkey, onTrigger: {}) == .inputMonitoringPermissionRequired)
        #expect(registerCalls == 1)

        // Explicit stop unregisters active combo binding.
        nextResult = .registered
        #expect(monitor.start(hotkey: combo, onTrigger: {}) == .registered)
        #expect(registerCalls == 2)
        monitor.stop()
        #expect(unregisterCalls == 2)
    }

    @Test
    func appshotHotkeysFlagsOrbitConflictOnlyWhenMatching() {
        let leftCommand = VoiceInputHotkeyPreset(
            keyCode: 55, carbonModifiers: 0x0100, keyDisplayName: "⌘", modifierSides: [.leftCommand]
        )
        let rightCommand = VoiceInputHotkeyPreset(
            keyCode: 54, carbonModifiers: 0x0100, keyDisplayName: "⌘", modifierSides: [.rightCommand]
        )

        let conflict = AppModel.appshotHotkeys(luma: leftCommand, orbit: leftCommand)
        #expect(conflict.luma == leftCommand)
        #expect(conflict.orbit == nil)
        #expect(conflict.orbitConflicts == true)

        let distinct = AppModel.appshotHotkeys(luma: leftCommand, orbit: rightCommand)
        #expect(distinct.luma == leftCommand)
        #expect(distinct.orbit == rightCommand)
        #expect(distinct.orbitConflicts == false)

        let lumaOnly = AppModel.appshotHotkeys(luma: leftCommand, orbit: nil)
        #expect(lumaOnly.luma == leftCommand)
        #expect(lumaOnly.orbit == nil)
        #expect(lumaOnly.orbitConflicts == false)

        let orbitOnly = AppModel.appshotHotkeys(luma: nil, orbit: rightCommand)
        #expect(orbitOnly.luma == nil)
        #expect(orbitOnly.orbit == rightCommand)
        #expect(orbitOnly.orbitConflicts == false)

        let defaults = AppModel.appshotHotkeys(
            luma: AgentChatPlugin.Options.lumaDefaultAppshotHotkey,
            orbit: AgentChatPlugin.Options.orbitDefaultAppshotHotkey
        )
        #expect(defaults.luma == AgentChatPlugin.Options.lumaDefaultAppshotHotkey)
        #expect(defaults.orbit == AgentChatPlugin.Options.orbitDefaultAppshotHotkey)
        #expect(defaults.orbitConflicts == false)
    }

    @Test
    func optionsDecodingDefaultsAndRoundTripsAppshotHotkey() throws {
        let legacyData = Data(#"{"enabled":true}"#.utf8)
        let legacy = try JSONDecoder().decode(AgentChatPlugin.Options.self, from: legacyData)
        #expect(legacy.enabled == true)
        #expect(legacy.appshotHotkeySetting == .automatic)
        #expect(legacy.appshotHotkey(isOrbit: false) == AgentChatPlugin.Options.lumaDefaultAppshotHotkey)
        #expect(legacy.appshotHotkey(isOrbit: false)?.keyCode == 32)
        #expect(legacy.appshotHotkey(isOrbit: true) == AgentChatPlugin.Options.orbitDefaultAppshotHotkey)
        #expect(legacy.appshotHotkey(isOrbit: true)?.keyCode == 15)

        var disabled = AgentChatPlugin.Options()
        disabled.appshotHotkeySetting = .disabled
        let decodedDisabled = try JSONDecoder().decode(
            AgentChatPlugin.Options.self, from: JSONEncoder().encode(disabled)
        )
        #expect(decodedDisabled.appshotHotkeySetting == .disabled)
        #expect(decodedDisabled.appshotHotkey(isOrbit: false) == nil)
        #expect(decodedDisabled.appshotHotkey(isOrbit: true) == nil)

        let leftCommand = VoiceInputHotkeyPreset(
            keyCode: 55, carbonModifiers: 0x0100, keyDisplayName: "⌘", modifierSides: [.leftCommand]
        )
        var custom = AgentChatPlugin.Options()
        custom.enabled = true
        custom.appshotHotkeySetting = .custom(leftCommand)
        let decodedCustom = try JSONDecoder().decode(
            AgentChatPlugin.Options.self, from: JSONEncoder().encode(custom)
        )
        #expect(decodedCustom == custom)
        #expect(decodedCustom.appshotHotkey(isOrbit: false) == leftCommand)
        #expect(decodedCustom.appshotHotkey(isOrbit: true) == leftCommand)

        let suiteName = "dev.zisla.tests.appshot.options.\(UUID().uuidString)"
        let defaultsStore = UserDefaults(suiteName: suiteName)!
        defer { defaultsStore.removePersistentDomain(forName: suiteName) }
        let plugin = AgentChatPlugin(defaults: defaultsStore, isOrbit: false)
        plugin.appshotHotkey = nil
        #expect(plugin.options.appshotHotkeySetting == .disabled)
        #expect(plugin.appshotHotkey == nil)
    }

    @Test
    func frontWindowSkipsSelfInvisibleAndTinyWindows() {
        let ownPID: pid_t = 100
        let targetPID: pid_t = 200
        let validBounds = CGRect(x: 50, y: 80, width: 640, height: 480)
        let list: [[String: Any]] = [
            [
                kCGWindowOwnerPID as String: ownPID,
                kCGWindowLayer as String: 0,
                kCGWindowAlpha as String: 1.0,
                kCGWindowNumber as String: 1,
                kCGWindowBounds as String: validBounds.dictionaryRepresentation as NSDictionary,
                kCGWindowName as String: "Self",
            ],
            [
                kCGWindowOwnerPID as String: targetPID,
                kCGWindowLayer as String: 25,
                kCGWindowAlpha as String: 1.0,
                kCGWindowNumber as String: 2,
                kCGWindowBounds as String: validBounds.dictionaryRepresentation as NSDictionary,
                kCGWindowName as String: "Menu",
            ],
            [
                kCGWindowOwnerPID as String: targetPID,
                kCGWindowLayer as String: 0,
                kCGWindowAlpha as String: 0.0,
                kCGWindowNumber as String: 3,
                kCGWindowBounds as String: validBounds.dictionaryRepresentation as NSDictionary,
                kCGWindowName as String: "Hidden",
            ],
            [
                kCGWindowOwnerPID as String: targetPID,
                kCGWindowLayer as String: 0,
                kCGWindowAlpha as String: 1.0,
                kCGWindowNumber as String: 4,
                kCGWindowBounds as String: CGRect(x: 0, y: 0, width: 20, height: 20).dictionaryRepresentation as NSDictionary,
                kCGWindowName as String: "Tiny",
            ],
            [
                kCGWindowOwnerPID as String: targetPID,
                kCGWindowLayer as String: 0,
                kCGWindowAlpha as String: 1.0,
                kCGWindowNumber as String: 5,
                kCGWindowBounds as String: validBounds.dictionaryRepresentation as NSDictionary,
                kCGWindowName as String: "  Document  ",
            ],
            [
                kCGWindowOwnerPID as String: targetPID,
                kCGWindowLayer as String: 0,
                kCGWindowAlpha as String: 1.0,
                kCGWindowNumber as String: 6,
                kCGWindowBounds as String: validBounds.dictionaryRepresentation as NSDictionary,
                kCGWindowName as String: "Behind",
            ],
        ]

        let match = AgentChatAppshot.frontWindow(in: list, pid: targetPID, ownPID: ownPID)
        #expect(match?.id == 5)
        #expect(match?.bounds == validBounds)
        #expect(match?.title == "Document")
        #expect(AgentChatAppshot.frontWindow(in: list, pid: ownPID, ownPID: ownPID) == nil)
        #expect(AgentChatAppshot.frontWindow(in: list, pid: 999, ownPID: ownPID) == nil)
    }

    @Test
    func quartzRectRoundTripsNormalizedSelectionOnZeroAndOffsetDisplays() {
        let displays = [
            CGRect(x: 0, y: 0, width: 1440, height: 900),
            CGRect(x: 1440, y: -180, width: 1920, height: 1080),
        ]
        for display in displays {
            let source = CGRect(
                x: display.minX + 120,
                y: display.minY + 95,
                width: 480,
                height: 310
            )
            let normalized = GlideSelection.normalizedRect(from: source, in: display)
            let restored = AgentChatAppshot.quartzRect(normalized: normalized, displayBounds: display)
            #expect(abs(restored.minX - source.minX) <= 1.0)
            #expect(abs(restored.minY - source.minY) <= 1.0)
            #expect(abs(restored.width - source.width) <= 1.0)
            #expect(abs(restored.height - source.height) <= 1.0)
        }
    }

    @Test
    func collectTextFiltersSecureNodesClipBoundsDuplicatesAndLimits() {
        struct FakeNode {
            let info: AgentChatAppshot.AXTextNodeInfo
            let children: [FakeNode]
        }

        let root = FakeNode(
            info: .init(role: "AXWindow", subrole: "", text: "Ignored window title", frame: nil),
            children: [
                FakeNode(
                    info: .init(role: "AXStaticText", subrole: "", text: "  Hello  ", frame: CGRect(x: 10, y: 10, width: 80, height: 20)),
                    children: []
                ),
                FakeNode(
                    info: .init(role: "AXTextArea", subrole: "", text: "Hello", frame: CGRect(x: 10, y: 35, width: 80, height: 20)),
                    children: []
                ),
                FakeNode(
                    info: .init(role: "AXTextArea", subrole: "", text: "Body line", frame: CGRect(x: 10, y: 60, width: 80, height: 20)),
                    children: []
                ),
                FakeNode(
                    info: .init(role: "AXSecureTextField", subrole: "", text: "secret-role", frame: CGRect(x: 10, y: 80, width: 80, height: 20)),
                    children: [
                        FakeNode(info: .init(role: "AXStaticText", subrole: "", text: "secret-child", frame: CGRect(x: 10, y: 80, width: 40, height: 10)), children: []),
                    ]
                ),
                FakeNode(
                    info: .init(role: "AXTextField", subrole: kAXSecureTextFieldSubrole, text: "secret-subrole", frame: CGRect(x: 10, y: 100, width: 80, height: 20)),
                    children: []
                ),
                FakeNode(
                    info: .init(role: "AXGroup", subrole: "", text: "Outside parent", frame: CGRect(x: 500, y: 500, width: 100, height: 100)),
                    children: [
                        FakeNode(info: .init(role: "AXStaticText", subrole: "", text: "Outside child", frame: CGRect(x: 10, y: 10, width: 40, height: 20)), children: []),
                    ]
                ),
            ]
        )

        let clip = CGRect(x: 0, y: 0, width: 200, height: 200)
        let lines = AgentChatAppshot.collectText(
            root: root,
            clip: clip,
            limits: .init(deadline: 10),
            now: { 0 },
            info: \.info,
            children: \.children
        )
        #expect(lines == ["Hello", "Body line"])

        let nodeLimited = AgentChatAppshot.collectText(
            root: root,
            clip: nil,
            limits: .init(maxNodes: 2, deadline: 10),
            now: { 0 },
            info: \.info,
            children: \.children
        )
        #expect(nodeLimited == ["Hello"])

        let charLimited = AgentChatAppshot.collectText(
            root: root,
            clip: nil,
            limits: .init(maxCharacters: 8, deadline: 10),
            now: { 0 },
            info: \.info,
            children: \.children
        )
        #expect(charLimited.joined(separator: "\n").count <= 8)
        #expect(charLimited == ["Hello", "Bo"])

        var ticks = 0.0
        let timedOut = AgentChatAppshot.collectText(
            root: root,
            clip: nil,
            limits: .init(deadline: 2.0),
            now: {
                defer { ticks += 1.0 }
                return ticks
            },
            info: \.info,
            children: \.children
        )
        #expect(timedOut == ["Hello"])
    }

    @Test
    func contextTextAndAttachmentNameFormatSanitizeAndFallback() {
        let target = AgentChatAppshotTarget(
            displayID: 1,
            window: nil,
            rect: .zero,
            appName: "Xcode",
            windowTitle: "Main.swift",
            selectionLabel: "Editor"
        )
        let full = AgentChatAppshot.contextText(target: target, lines: ["let x = 1", "return x"])
        #expect(full == "App: Xcode\nWindow: Main.swift\nSelection: \"Editor\"\nVisible text:\nlet x = 1\nreturn x")

        let bareTarget = AgentChatAppshotTarget(
            displayID: 1, window: nil, rect: .zero, appName: "Notes", windowTitle: "", selectionLabel: ""
        )
        #expect(AgentChatAppshot.contextText(target: bareTarget, lines: []) == "App: Notes")

        #expect(AgentChatAppshot.attachmentName(appName: "A/B", windowTitle: "C:D") == "A-B — C-D.jpg")
        #expect(AgentChatAppshot.attachmentName(appName: "Safari", windowTitle: "") == "Safari.jpg")
        let fallback = AgentChatAppshot.attachmentName(appName: "", windowTitle: "")
        #expect(fallback == "\(AppLocalization.text("应用快照")).jpg")
        let longName = AgentChatAppshot.attachmentName(appName: String(repeating: "a", count: 120), windowTitle: "")
        #expect(longName.count == AgentChatAppshot.maxAttachmentNameLength + 4)
    }

    @Test
    func jpegDataDownscalesLargeImageAndPassesOrbitAttachmentValidation() throws {
        let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(
            data: nil,
            width: 4000,
            height: 3000,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        context.setFillColor(red: 0.2, green: 0.4, blue: 0.7, alpha: 1.0)
        context.fill(CGRect(x: 0, y: 0, width: 4000, height: 3000))
        let image = try #require(context.makeImage())

        let data = try #require(AgentChatAppshot.jpegData(from: image))
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let props = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        let width = try #require(props[kCGImagePropertyPixelWidth] as? Int)
        let height = try #require(props[kCGImagePropertyPixelHeight] as? Int)
        #expect(max(width, height) <= 2048)
        #expect(width == 2048)
        #expect(height == 1536)

        let attachment = try OrbitAttachment.readImage(
            data, name: "Snapshot.jpg", contentTypeIdentifier: UTType.jpeg.identifier
        )
        #expect(attachment.jpeg == data)
    }

    @Test
    func deliverAppshotCreatesNewChatForBusyLumaRejectsBusyOrbitAndReplacesWhenIdle() {
        let suiteName = "dev.zisla.tests.appshot.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let oldAttachment = OrbitAttachment(name: "old.txt", text: "old")
        let newAttachment = OrbitAttachment(name: "snap.jpg", text: "App: Safari", jpeg: Data([0xFF, 0xD8]))

        // Idle Luma replaces existing attachment.
        let luma = AgentChatPlugin(defaults: defaults, isOrbit: false)
        luma.selected.attachment = oldAttachment
        #expect(AppModel.deliverAppshot(newAttachment, to: luma, defaultModel: Self.sampleModel) == true)
        #expect(luma.selected.attachment == newAttachment)
        #expect(luma.sessions.count == 1)

        // Busy Luma spawns a new chat and leaves the busy chat untouched.
        let busyChat = luma.selected
        busyChat.model = Self.sampleModel
        busyChat.draft = "working"
        busyChat.send(
            locale: AppLanguage.english.locale,
            complete: { _, _, _, _ in
                try await Task.sleep(for: .seconds(5))
                return AIChatResponse(content: "done")
            },
            createNote: { _ in false }
        )
        #expect(busyChat.run != nil)
        defer { busyChat.stop() }
        #expect(AppModel.deliverAppshot(oldAttachment, to: luma, defaultModel: Self.sampleModel) == true)
        #expect(luma.sessions.count == 2)
        #expect(luma.selected !== busyChat)
        #expect(luma.selected.attachment == oldAttachment)
        #expect(busyChat.attachment == nil)

        // Busy Orbit returns false and leaves state unchanged.
        let orbit = AgentChatPlugin(defaults: defaults, isOrbit: true)
        orbit.selected.model = Self.sampleModel
        orbit.selected.draft = "working"
        orbit.selected.attachment = newAttachment
        orbit.selected.send(
            locale: AppLanguage.english.locale,
            complete: { _, _, _, _ in
                try await Task.sleep(for: .seconds(5))
                return AIChatResponse(content: "done")
            },
            createNote: { _ in false }
        )
        #expect(orbit.selected.run != nil)
        defer { orbit.selected.stop() }
        #expect(AppModel.deliverAppshot(oldAttachment, to: orbit, defaultModel: Self.sampleModel) == false)
        #expect(orbit.sessions.count == 1)
        #expect(orbit.selected.attachment == nil)
    }

    @Test
    func everyLanguageTranslatesAllAppshotStrings() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let keys = [
            "应用快照",
            "拾取快照",
            "应用快照快捷键",
            "连按 %@ 截取最前方应用窗口的截图和文字",
            "连按三下 %@ 截取最前方应用窗口的截图和文字",
            "按下 %@ 截取最前方应用窗口的截图和文字",
            "没有可截取的应用窗口",
            "无法截取应用快照",
        ]
        for language in AppLanguage.allCases {
            let table = try #require(NSDictionary(contentsOf: root.appendingPathComponent(
                "Resources/Localization/\(language.rawValue).lproj/Localizable.strings"
            )) as? [String: String])
            for key in keys {
                let translation = try #require(table[key], "Missing \(language.rawValue): \(key)")
                #expect(!translation.isEmpty)
                #expect(AppLocalization.string(key, language: language) == translation)
                if key.contains("%@") {
                    #expect(translation.components(separatedBy: "%@").count == 2)
                }
                if language != .english && language != .simplifiedChinese {
                    #expect(translation != AppLocalization.string(key, language: .english))
                }
            }
        }
    }
}
