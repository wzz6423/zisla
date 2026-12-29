import Combine
import Foundation
import IOKit.pwr_mgt
import SwiftUI
import Testing
import ZislaCore

@testable import Zisla
@testable import ZislaKit

@MainActor
struct KeepDisplayAwakeNoticeTests {
    private let enableError = "无法开启合盖亮屏，请检查管理员授权后重试。"
    private let restoreError = "无法恢复休眠设置，请重试关闭保持亮屏。"

    @Test(arguments: [false, true])
    func disabledToolboxCompletesTimedKeepAwakeOrKeepsRecoveryAvailable(restoreFails: Bool) async throws {
        let name = "TimedIdleSleepSettings.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        let settingsStore = FeatureSettingsStore(defaults: defaults)
        defer { defaults.removePersistentDomain(forName: name) }
        let manager = AssertionManager()
        let session = SleepSession()
        let controller = PowerAssertionController(manager: manager, startLidClosedSession: { _ in session })
        let observation = AppModel.observeTimedIdleSleepSettings(settingsStore, powerAssertions: controller)
        defer { observation.cancel(); controller.releaseAll() }
        #expect(controller.timedIdleSleepPreventionEnabled)
        #expect(controller.timedIdleSleepDeadline == nil)
        #expect(manager.activeIDs.isEmpty, "The default setting must not start a timer")
        controller.setPreventIdleSystemSleep(true)
        #expect(await controller.startTimedIdleSleepPrevention(for: 1_800))
        let deadline = try #require(controller.timedIdleSleepDeadline)
        #expect(manager.activeIDs.count == 3)
        let keyPath = \FeatureSettings.toolboxEnabled
        session.failStop = restoreFails

        let changes = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let watch = controller.objectWillChange.sink { changes.continuation.yield(()) }
        let timeout = Task {
            try? await Task.sleep(for: .seconds(2))
            changes.continuation.finish()
        }
        defer { watch.cancel(); timeout.cancel() }
        settingsStore.settings[keyPath: keyPath] = false
        controller.releaseAll(preservingTimedSleepRestore: true)
        for await _ in changes.stream {
            if controller.timedIdleSleepDeadline == nil || controller.displayAwakeError != nil { break }
        }

        if restoreFails {
            #expect(controller.timedIdleSleepDeadline == deadline)
            #expect(controller.displayAwakeError == "无法恢复休眠设置，请重试结束计时。")
            #expect(manager.activeIDs.isEmpty)
            session.failStop = false
            await controller.cancelTimedIdleSleepPrevention()
            #expect(!settingsStore.settings[keyPath: keyPath], "Recovery must not re-enable the setting")
        }

        #expect(controller.timedIdleSleepDeadline == nil)
        #expect(manager.activeIDs.isEmpty)
        #expect(!controller.preventIdleSystemSleep)
        #expect(await !controller.startTimedIdleSleepPrevention(for: 1_800))
        settingsStore.settings[keyPath: keyPath] = true
        #expect(controller.timedIdleSleepDeadline == nil, "A settings change must not restart a previous session")
    }

    @Test func legacyTimedKeepAwakeSwitchCannotHideTheToolboxAction() throws {
        let name = "TimedIdleSleepLegacySettings.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = FeatureSettingsStore(defaults: defaults)
        store.settings.timedIdleSleepPreventionEnabled = false
        let controller = PowerAssertionController(manager: AssertionManager(), startLidClosedSession: { _ in SleepSession() })
        let observation = AppModel.observeTimedIdleSleepSettings(store, powerAssertions: controller)
        defer { observation.cancel(); controller.releaseAll() }
        #expect(controller.timedIdleSleepPreventionEnabled, "Toolbox alone controls whether timed keep-awake is available")
        #expect(controller.timedIdleSleepDeadline == nil)
    }

    @Test(arguments: [IslandEdge.top, .left])
    func collapsedPowerIconsDistinguishSingleAndCombinedStates(edge: IslandEdge) throws {
        func foreground(_ view: some View) throws -> IndexSet {
            let renderer = ImageRenderer(content: view.background(.black))
            renderer.scale = 2
            let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
            var pixels = IndexSet()
            for y in 0..<bitmap.pixelsHigh {
                for x in 0..<bitmap.pixelsWide where (bitmap.colorAt(x: x, y: y)?.redComponent ?? 0) > 0.5 {
                    pixels.insert(y * bitmap.pixelsWide + x)
                }
            }
            #expect(!pixels.isEmpty, "The collapsed icon must have visible pixels")
            return pixels
        }

        func iconPixels(_ notice: IslandNotice) throws -> IndexSet {
            let presentation = CompactPillStatusPresentation(priority: .toolboxReminder, notice: notice, text: "")
            let length = presentation.length(thickness: 32, edge: edge)
            let pill = CompactPillStatusContent(presentation: presentation, text: "", edge: edge,
                                                visualizationStyle: .waveform, item: nil, date: .distantPast)
            return try foreground(pill.frame(width: edge.isVertical ? 32 : length, height: edge.isVertical ? length : 32))
        }

        var icons = Set<IndexSet>()
        for (display, system) in [(true, false), (false, true), (true, true)] {
            let reminder = try #require(ToolboxReminder.content(
                isScreenCleaning: false, isKeyboardCleaning: false, pomodoroMode: .focus,
                pomodoroPhase: .idle, pomodoroClock: "25:00", keepDisplayAwake: display, preventIdleSystemSleep: system
            ))
            let notice = reminder.notice(for: .left)
            let pixels = try iconPixels(notice)
            icons.insert(pixels)
            if display && system {
                var changedSun = notice
                changedSun.symbolName = "xmark"
                #expect(try iconPixels(changedSun) != pixels, "The combined icon must draw the sun")
                var changedLaptop = notice
                changedLaptop.metadata?[ToolboxReminder.secondarySymbolKey] = "xmark"
                #expect(try iconPixels(changedLaptop) != pixels, "The combined icon must draw the laptop")
            }
        }
        #expect(icons.count == 3, "The sun, laptop and pair must remain distinguishable in the same icon slot")
    }

    @Test
    func observingToolboxSettingsSyncsExistingManualKeepDisplayAwakeState() async throws {
        let name = "KeepAwakeStartupSync.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        let settingsStore = FeatureSettingsStore(defaults: defaults)
        defer { defaults.removePersistentDomain(forName: name) }
        let manager = AssertionManager()
        let controller = PowerAssertionController(
            manager: manager,
            startLidClosedSession: { _ in SleepSession() },
            applyManualLidSleep: { _ in },
            readSystemSleepDisabled: { true }
        )
        let changes = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let watch = controller.objectWillChange.sink { changes.continuation.yield(()) }
        let timeout = Task {
            try? await Task.sleep(for: .seconds(2))
            changes.continuation.finish()
        }
        let observation = AppModel.observeTimedIdleSleepSettings(settingsStore, powerAssertions: controller)
        defer { observation.cancel(); watch.cancel(); timeout.cancel(); controller.releaseAll() }
        for await _ in changes.stream {
            if controller.keepDisplayAwake { break }
        }
        #expect(controller.keepDisplayAwake)
        #expect(manager.activeIDs.count == 1)
    }

    @Test(arguments: [false, true])
    func authorizationOrAssertionFailureReachesTheNoticeWithoutAToolboxView(assertionFails: Bool) async {
        let manager = AssertionManager(fails: assertionFails)
        let controller = PowerAssertionController(
            manager: manager,
            startLidClosedSession: { _ in SleepSession() },
            applyManualLidSleep: { _ in throw CocoaError(.userCancelled) }
        )
        var messages: [String] = []
        let observation = AppModel.observeDisplayAwakeErrors(controller) { messages.append($0) }
        defer { observation.cancel(); controller.releaseAll() }

        await controller.setKeepDisplayAwakeIncludingLidClose(true)

        #expect(messages == [AppLocalization.text(enableError)], "An operation failure must reach the unified notice once")
        #expect(!controller.keepDisplayAwake)
        #expect(manager.activeIDs.isEmpty)
    }

    @Test
    func failedRestoreShowsANoticeAndSuccessfulRetryDoesNotEraseIt() async {
        let policy = ManualPolicy()
        let controller = PowerAssertionController(
            manager: AssertionManager(),
            startLidClosedSession: { _ in SleepSession() },
            applyManualLidSleep: { try policy.apply(disabled: $0) }
        )
        var messages: [String] = []
        let observation = AppModel.observeDisplayAwakeErrors(controller) { messages.append($0) }
        defer { observation.cancel(); controller.releaseAll() }
        await controller.setKeepDisplayAwakeIncludingLidClose(true)
        policy.failDisable = true

        await controller.setKeepDisplayAwakeIncludingLidClose(false)

        #expect(messages == [AppLocalization.text(restoreError)])
        #expect(controller.keepDisplayAwake, "A failed restore must leave the retry available")
        policy.failDisable = false
        await controller.setKeepDisplayAwakeIncludingLidClose(false)
        #expect(!controller.keepDisplayAwake)
        #expect(messages == [AppLocalization.text(restoreError)], "Clearing a service error must not dismiss the app's notice")
    }

    @Test
    func successfulOperationsDoNotReplaceAnExistingNotice() async {
        let controller = PowerAssertionController(manager: AssertionManager(), startLidClosedSession: { _ in SleepSession() })
        var messages = ["Existing notice"]
        let observation = AppModel.observeDisplayAwakeErrors(controller) { messages.append($0) }
        defer { observation.cancel(); controller.releaseAll() }

        await controller.setKeepDisplayAwakeIncludingLidClose(true)
        await controller.setKeepDisplayAwakeIncludingLidClose(false)

        #expect(messages == ["Existing notice"], "Initial and successful nil values must not present an empty notice")
        #expect(!controller.keepDisplayAwake)
    }

    @Test
    func eachDeniedRetryRefreshesTheSameNotice() async {
        let controller = PowerAssertionController(
            manager: AssertionManager(),
            startLidClosedSession: { _ in SleepSession() },
            applyManualLidSleep: { _ in throw CocoaError(.userCancelled) }
        )
        var messages: [String] = []
        let observation = AppModel.observeDisplayAwakeErrors(controller) { messages.append($0) }
        defer { observation.cancel(); controller.releaseAll() }

        await controller.setKeepDisplayAwakeIncludingLidClose(true)
        await controller.setKeepDisplayAwakeIncludingLidClose(true)

        #expect(messages == Array(repeating: AppLocalization.text(enableError), count: 2),
                "Equal errors from separate attempts must refresh the app's notice lifetime")
    }

    @Test
    func cancellationStopsNoticesAndObservationDoesNotRetainTheController() {
        var controller: PowerAssertionController? = PowerAssertionController(manager: AssertionManager())
        weak var weakController = controller
        var messages: [String] = []
        let observation = AppModel.observeDisplayAwakeErrors(controller!) { messages.append($0) }
        controller?.displayAwakeError = enableError
        observation.cancel()

        controller?.displayAwakeError = restoreError
        controller = nil

        #expect(messages == [AppLocalization.text(enableError)])
        #expect(weakController == nil, "The app's error observation must not extend the power-controller lifetime")
    }

    @Test
    func noticesUseTheCurrentLanguageForEveryEmission() {
        let controller = PowerAssertionController(manager: AssertionManager())
        var messages: [String] = []
        let observation = AppModel.observeDisplayAwakeErrors(controller) { messages.append($0) }
        let defaults = UserDefaults.standard
        let arguments = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        defer {
            observation.cancel()
            defaults.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
        }

        // Override only this test process's argument domain, without writing user preferences.
        for language in AppLanguage.allCases {
            var localizedArguments = arguments
            localizedArguments[AppLocalization.defaultsKey] = language.rawValue
            defaults.setVolatileDomain(localizedArguments, forName: UserDefaults.argumentDomain)
            for key in [enableError, restoreError] {
                controller.displayAwakeError = key
                #expect(messages.last == AppLocalization.string(key, language: language),
                        "The unified notice must use the active \(language.rawValue) translation")
            }
        }
        #expect(messages.count == AppLanguage.allCases.count * 2)
    }
}

@MainActor
private final class AssertionManager: PowerAssertionManaging {
    let fails: Bool
    private(set) var activeIDs: Set<IOPMAssertionID> = []

    init(fails: Bool = false) { self.fails = fails }

    func create(
        type: CFString,
        name: CFString,
        level: IOPMAssertionLevel,
        assertionID: inout IOPMAssertionID
    ) -> IOReturn {
        guard !fails else { return kIOReturnNotPermitted }
        assertionID = IOPMAssertionID(activeIDs.count + 1)
        activeIDs.insert(assertionID)
        return kIOReturnSuccess
    }

    func release(assertionID: IOPMAssertionID) -> IOReturn {
        activeIDs.remove(assertionID)
        return kIOReturnSuccess
    }

    func createTimed(type: CFString, name: CFString, timeout: TimeInterval, assertionID: inout IOPMAssertionID) -> IOReturn {
        create(type: type, name: name, level: IOPMAssertionLevel(kIOPMAssertionLevelOn), assertionID: &assertionID)
    }
}

private final class ManualPolicy: @unchecked Sendable {
    private let lock = NSLock()
    private var shouldFailDisable = false
    var failDisable: Bool {
        get { lock.withLock { shouldFailDisable } }
        set { lock.withLock { shouldFailDisable = newValue } }
    }

    func apply(disabled: Bool) throws {
        if !disabled && failDisable { throw CocoaError(.fileWriteNoPermission) }
    }
}

private final class SleepSession: LidClosedDisplaySession, @unchecked Sendable {
    private let lock = NSLock()
    private var shouldFailStop = false
    var failStop: Bool {
        get { lock.withLock { shouldFailStop } }
        set { lock.withLock { shouldFailStop = newValue } }
    }

    func setMode(_: LidClosedDisplaySessionMode) throws {}

    func stop() throws {
        if failStop { throw CocoaError(.fileWriteNoPermission) }
    }

    func cancel() {}
}
