import CoreFoundation
import CoreGraphics
import Testing
import ZislaCore
@testable import ZislaKit
@testable import Zisla

@Suite(.serialized)
@MainActor
struct AgentChatAppshotLifecycleTests {
    private static let combo = VoiceInputHotkeyPreset(
        keyCode: 0,
        carbonModifiers: 0x0800 | 0x0200,
        keyDisplayName: "A"
    )

    private func makeTestMachPort() throws -> CFMachPort {
        var context = CFMachPortContext(
            version: 0,
            info: nil,
            retain: nil,
            release: nil,
            copyDescription: nil
        )
        let port = CFMachPortCreate(
            kCFAllocatorDefault,
            { _, _, _, _ in },
            &context,
            nil
        )
        return try #require(port)
    }

    @Test
    func deinitUnregistersHotkeyWithoutExplicitStop() {
        var unregisterCount = 0
        var monitor: AgentChatAppshotTriggerMonitor? = AgentChatAppshotTriggerMonitor(
            hasInputMonitoringAccess: { false },
            isSystemShortcut: { _ in false },
            registerHotkey: { _, _ in
                (.registered, { unregisterCount += 1 })
            }
        )
        weak let weakMonitor = monitor

        #expect(monitor?.start(hotkey: Self.combo, onTrigger: {}) == .registered)
        #expect(unregisterCount == 0)

        monitor = nil

        #expect(weakMonitor == nil)
        #expect(unregisterCount == 1)
    }

    @Test
    func deinitInvalidatesInstalledEventTapAndRemovesRunLoopSource() throws {
        let port = try makeTestMachPort()
        defer { CFMachPortInvalidate(port) }
        let source = try #require(CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0))
        defer { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }

        var enabledStates: [Bool] = []
        var monitor: AgentChatAppshotTriggerMonitor? = AgentChatAppshotTriggerMonitor(
            hasInputMonitoringAccess: { true },
            isSystemShortcut: { _ in false },
            setEventTapEnabled: { _, enabled in
                enabledStates.append(enabled)
            }
        )
        weak let weakMonitor = monitor

        #expect(monitor?.installEventTap(makeTap: { port }, makeRunLoopSource: { _ in source }) == true)
        #expect(CFMachPortIsValid(port) == true)
        #expect(CFRunLoopContainsSource(CFRunLoopGetMain(), source, .commonModes) == true)

        monitor = nil

        #expect(weakMonitor == nil)
        #expect(CFRunLoopContainsSource(CFRunLoopGetMain(), source, .commonModes) == false)
        #expect(CFMachPortIsValid(port) == false)
        #expect(enabledStates == [true, false])
    }

    @Test
    func stopIsIdempotentForHotkeyAndEventTap() throws {
        var unregisterCount = 0
        var enabledStates: [Bool] = []
        let port = try makeTestMachPort()
        defer { CFMachPortInvalidate(port) }
        let source = try #require(CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0))
        defer { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }

        let monitor = AgentChatAppshotTriggerMonitor(
            hasInputMonitoringAccess: { true },
            isSystemShortcut: { _ in false },
            registerHotkey: { _, _ in
                (.registered, { unregisterCount += 1 })
            },
            setEventTapEnabled: { _, enabled in
                enabledStates.append(enabled)
            }
        )

        #expect(monitor.start(hotkey: Self.combo, onTrigger: {}) == .registered)
        monitor.stop()
        monitor.stop()
        #expect(unregisterCount == 1)

        #expect(monitor.installEventTap(makeTap: { port }, makeRunLoopSource: { _ in source }) == true)
        monitor.stop()
        monitor.stop()
        #expect(CFRunLoopContainsSource(CFRunLoopGetMain(), source, .commonModes) == false)
        #expect(CFMachPortIsValid(port) == false)
        #expect(enabledStates == [true, false])
    }

    @Test
    func stopInvalidatesEventTapAndRemovesRunLoopSource() throws {
        let port = try makeTestMachPort()
        defer { CFMachPortInvalidate(port) }
        let source = try #require(CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0))
        defer { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }

        var enabledStates: [Bool] = []
        let monitor = AgentChatAppshotTriggerMonitor(
            hasInputMonitoringAccess: { true },
            isSystemShortcut: { _ in false },
            setEventTapEnabled: { _, enabled in
                enabledStates.append(enabled)
            }
        )

        #expect(monitor.installEventTap(makeTap: { port }, makeRunLoopSource: { _ in source }) == true)
        #expect(CFMachPortIsValid(port) == true)
        #expect(CFRunLoopContainsSource(CFRunLoopGetMain(), source, .commonModes) == true)

        monitor.stop()

        #expect(CFRunLoopContainsSource(CFRunLoopGetMain(), source, .commonModes) == false)
        #expect(CFMachPortIsValid(port) == false)
        #expect(enabledStates == [true, false])
    }

    @Test
    func installEventTapReturnsFalseAndInvalidatesPortWhenRunLoopSourceIsNil() throws {
        let port = try makeTestMachPort()
        defer { CFMachPortInvalidate(port) }

        var enabledStates: [Bool] = []
        let monitor = AgentChatAppshotTriggerMonitor(
            hasInputMonitoringAccess: { true },
            isSystemShortcut: { _ in false },
            setEventTapEnabled: { _, enabled in
                enabledStates.append(enabled)
            }
        )

        let installed = monitor.installEventTap(
            makeTap: { port },
            makeRunLoopSource: { _ in nil }
        )

        #expect(installed == false)
        #expect(CFMachPortIsValid(port) == false)
        #expect(enabledStates == [false])
    }

    @Test
    func installEventTapReturnsFalseWhenTapCreationReturnsNil() {
        var sourceFactoryCalled = false
        var enabledStates: [Bool] = []
        let monitor = AgentChatAppshotTriggerMonitor(
            hasInputMonitoringAccess: { true },
            isSystemShortcut: { _ in false },
            setEventTapEnabled: { _, enabled in
                enabledStates.append(enabled)
            }
        )

        let installed = monitor.installEventTap(
            makeTap: { nil },
            makeRunLoopSource: { _ in
                sourceFactoryCalled = true
                return nil
            }
        )

        #expect(installed == false)
        #expect(sourceFactoryCalled == false)
        #expect(enabledStates.isEmpty)
    }
}
