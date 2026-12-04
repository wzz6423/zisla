import AppKit
@preconcurrency import AVFoundation
import Foundation
import Testing
import ZislaCore

@testable import Zisla

@MainActor
struct ApplicationLockTests {
    @Test
    func applicationRulesPersistWithoutChangingContentLockAndRejectProtectedBundles() throws {
        let fixture = try Fixture()
        let first = try fixture.makeApplication("One", identifier: "test.one")
        fixture.store.add(first)
        fixture.store.add(first)
        #expect(fixture.store.applications.count == 1)
        #expect(fixture.store.applications.first?.method == .system)
        #expect(!fixture.authentication.isEnabled && !fixture.authentication.isLocked)
        for (identifier, name) in [("com.apple.mail", "Mail"), ("com.apple.Notes", "Notes"), ("com.apple.MobileSMS", "Messages")] {
            #expect(ApplicationLockStore.isAllowed(bundleIdentifier: identifier,
                                                   url: URL(fileURLWithPath: "/System/Applications/\(name).app"),
                                                   ownBundleIdentifier: "test.zisla"))
        }
        let restarted = ApplicationLockStore(defaults: fixture.defaults, ownBundleIdentifier: "test.zisla")
        #expect(restarted.applications == fixture.store.applications)
        for identifier in ["test.zisla", "com.apple.finder", "com.apple.loginwindow", "dev.wzz.zisla.debug"] {
            let url = try fixture.makeApplication(UUID().uuidString, identifier: identifier)
            fixture.store.add(url)
            #expect(fixture.store.applications.count == 1)
            #expect(fixture.store.error == "无法锁定此应用")
        }
    }

    @Test
    func corruptRulesAndInvalidApplicationsNeverOverwriteSavedSettings() throws {
        let fixture = try Fixture()
        let damaged = Data("invalid".utf8)
        fixture.defaults.set(damaged, forKey: ApplicationLockStore.storageKey)
        let store = ApplicationLockStore(defaults: fixture.defaults)
        #expect(store.applications.isEmpty && store.error == "无法读取应用锁设置")
        store.add(URL(fileURLWithPath: "/tmp/invalid.txt"))
        store.add(try fixture.makeApplication("Valid", identifier: "test.valid"))
        #expect(!store.canEdit && store.applications.isEmpty)
        #expect(fixture.defaults.data(forKey: ApplicationLockStore.storageKey) == damaged)
    }

    @Test
    func activationHidesTheCorrectApplicationAndOnlyAuthenticationRestoresIt() throws {
        let fixture = try Fixture()
        let process = try fixture.process("One", identifier: "test.one", pid: 42)
        fixture.controller.activated(process)
        #expect(process.isHidden && fixture.request?.id == "test.one" && process.restored == 0)
        fixture.controller.authenticatePending()
        fixture.context.reply(false)
        #expect(process.isHidden && process.restored == 0)
        fixture.controller.authenticatePending()
        fixture.context.reply(true)
        #expect(!process.isHidden && process.restored == 1 && process.activated == 1)
        fixture.controller.activated(process)
        #expect(!process.isHidden && process.restored == 1)
        fixture.controller.deactivated(process.processIdentifier)
        fixture.controller.activated(process)
        #expect(process.isHidden)
        fixture.controller.stop()
        #expect(!process.isHidden && process.restored == 2 && process.activated == 1)
    }

    @Test
    func importedApplicationRemainsProtectedAfterRestartWithContentLockOff() throws {
        let fixture = try Fixture()
        let url = try fixture.makeApplication("Mail", identifier: "com.apple.mail")
        fixture.store.add(url)
        let restarted = ApplicationLockStore(defaults: fixture.defaults, ownBundleIdentifier: "test.zisla")
        let process = Process(pid: 44, identifier: "com.apple.mail", url: url)
        let controller = ApplicationLockController(store: restarted, authentication: fixture.authentication,
                                                   center: NotificationCenter(), frontmost: { process })
        defer { controller.stop() }
        #expect(!fixture.authentication.isEnabled && !fixture.authentication.isLocked)
        controller.start()
        #expect(process.isHidden && process.restored == 0)
        controller.authenticatePending()
        fixture.context.reply(false)
        #expect(process.isHidden && process.restored == 0)
        controller.authenticatePending()
        fixture.context.reply(true)
        #expect(!process.isHidden && process.activated == 1)
        controller.deactivated(process.processIdentifier)
        controller.checkFrontmost()
        #expect(process.isHidden)
    }

    @Test
    func relockingMatchesTheSameApplicationThroughASymbolicLink() throws {
        let fixture = try Fixture()
        let original = try fixture.process("One", identifier: "test.one", pid: 42)
        let alias = fixture.root.appendingPathComponent("Alias.app")
        try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: try #require(original.bundleURL))
        let process = Process(pid: 42, identifier: "test.one", url: alias)
        let controller = ApplicationLockController(store: fixture.store, authentication: fixture.authentication,
                                                   center: NotificationCenter(), frontmost: { process })
        defer { controller.stop() }
        controller.activated(process)
        controller.authenticatePending()
        fixture.context.reply(true)
        #expect(!process.isHidden && process.restored == 1)
        controller.relock()
        #expect(process.isHidden, "Locking the session must protect the same resolved application path")
        controller.checkFrontmost()
        controller.authenticatePending()
        fixture.context.reply(true)
        #expect(!process.isHidden && process.restored == 2)
    }

    @Test
    func cancelAndOutOfOrderSuccessCannotRevealAnotherApplication() throws {
        let fixture = try Fixture()
        let one = try fixture.process("One", identifier: "test.one", pid: 42)
        let two = try fixture.process("Two", identifier: "test.two", pid: 43)
        fixture.controller.activated(one)
        fixture.controller.authenticatePending()
        let stale = fixture.context.callback
        fixture.controller.activated(two)
        stale?(true)
        #expect(one.isHidden && two.isHidden && one.restored == 0 && two.restored == 0)
        fixture.controller.authenticatePending()
        let canceled = fixture.context.callback
        fixture.controller.cancel()
        canceled?(true)
        #expect(one.isHidden && two.isHidden)
        fixture.controller.activated(two)
        fixture.controller.authenticatePending()
        fixture.context.reply(true)
        #expect(!two.isHidden && one.isHidden)
        fixture.controller.stop()
        #expect(!one.isHidden)
    }

    @Test
    func forgedIdentityBackgroundProcessAndFailedHideNeverReceiveAnUnlock() throws {
        let fixture = try Fixture()
        let genuine = try fixture.process("One", identifier: "test.one", pid: 42)
        let forged = Process(pid: 43, identifier: "test.one", url: fixture.root.appendingPathComponent("Other.app"))
        fixture.controller.activated(forged)
        #expect(!forged.isHidden && fixture.request == nil)
        genuine.isRegular = false
        fixture.controller.activated(genuine)
        #expect(!genuine.isHidden && fixture.request == nil)
        genuine.isRegular = true
        genuine.hideSucceeds = false
        fixture.controller.activated(genuine)
        #expect(!genuine.isHidden && fixture.request == nil)
    }

    @Test
    func editingAndRemovingRequireTheExistingMethodAndUnavailableChoicePreservesRule() throws {
        let fixture = try Fixture()
        let process = try fixture.process("One", identifier: "test.one", pid: 42)
        let initial = try #require(fixture.store.applications.first)
        fixture.context.touchIDAvailable = false
        fixture.controller.change(initial, method: .touchID)
        #expect(fixture.store.applications.first?.method == .system && fixture.request == nil)
        fixture.context.touchIDAvailable = true
        fixture.controller.change(initial, method: .touchID)
        fixture.controller.authenticatePending()
        #expect(fixture.context.method == .deviceOwner)
        fixture.context.reply(true)
        let changed = try #require(fixture.store.applications.first)
        #expect(changed.method == .touchID)
        fixture.controller.activated(process)
        fixture.controller.cancel()
        fixture.controller.remove(changed)
        fixture.controller.authenticatePending()
        #expect(fixture.context.method == .touchID)
        fixture.context.reply(false)
        #expect(fixture.store.applications.count == 1 && process.isHidden)
        fixture.controller.authenticatePending()
        fixture.context.reply(true)
        #expect(fixture.store.applications.isEmpty && !process.isHidden)
    }

    @Test
    func losingTheNewMethodDuringAuthenticationPreservesThePreviousRule() throws {
        let fixture = try Fixture()
        _ = try fixture.process("One", identifier: "test.one", pid: 42)
        let initial = try #require(fixture.store.applications.first)
        fixture.controller.change(initial, method: .touchID)
        fixture.controller.authenticatePending()
        fixture.context.touchIDAvailable = false
        fixture.context.reply(true)
        #expect(fixture.store.applications.first?.method == .system)
    }

    @Test
    func processTerminationInvalidatesInFlightAuthenticationAndStopIsRepeatable() throws {
        let fixture = try Fixture()
        let process = try fixture.process("One", identifier: "test.one", pid: 42)
        fixture.controller.activated(process)
        fixture.controller.authenticatePending()
        let stale = fixture.context.callback
        process.isTerminated = true
        fixture.controller.terminated(process.processIdentifier)
        stale?(true)
        fixture.controller.stop()
        fixture.controller.stop()
        #expect(process.restored == 0 && !fixture.authentication.isBusy)
    }

    @Test(arguments: AppLanguage.allCases)
    func appLockSettingsRemainReachableWithContentLockDisabled(language: AppLanguage) {
        let results = SettingsSearchIndex.results(for: AppLocalization.string("应用锁", language: language),
                                                  settings: .default, locale: language.locale, displayCount: 1)
        #expect(SettingsSection.applicationLock.isVisible(settings: .default))
        #expect(results.first?.section == .applicationLock)
        #expect(results.first?.anchor == .group("应用锁"))
    }

    @MainActor
    private final class Fixture {
        let root: URL
        let defaults: UserDefaults
        let suite = "ApplicationLockTests.\(UUID())"
        let context = Context()
        let store: ApplicationLockStore
        let authentication: DeviceAuthenticationLock
        let controller: ApplicationLockController
        var request: LockedApplication?

        init() throws {
            root = FileManager.default.temporaryDirectory.appendingPathComponent("ApplicationLockTests.\(UUID())")
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            defaults = UserDefaults(suiteName: suite)!
            store = ApplicationLockStore(defaults: defaults, ownBundleIdentifier: "test.zisla")
            let context = context
            authentication = DeviceAuthenticationLock(defaults: defaults, camera: Camera(), templates: Templates(),
                                                      makeContext: { context }, isAppActive: { true }, isScreenLocked: { false },
                                                      notificationsMuted: { true }, playOpenEyesCue: {}, language: { .english })
            controller = ApplicationLockController(store: store, authentication: authentication,
                                                   center: NotificationCenter(), frontmost: { nil })
            controller.onRequest = { [weak self] rule, _ in self?.request = rule }
        }

        isolated deinit {
            controller.stop()
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: root)
        }

        func makeApplication(_ name: String, identifier: String) throws -> URL {
            let url = root.appendingPathComponent(name + ".app")
            let contents = url.appendingPathComponent("Contents")
            try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
            let info: [String: String] = ["CFBundleIdentifier": identifier, "CFBundlePackageType": "APPL", "CFBundleName": name]
            try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
                .write(to: contents.appendingPathComponent("Info.plist"))
            return url
        }

        func process(_ name: String, identifier: String, pid: pid_t) throws -> Process {
            let url = try makeApplication(name, identifier: identifier)
            store.add(url)
            return Process(pid: pid, identifier: identifier, url: url)
        }
    }

    private final class Process: ApplicationLockProcess {
        let processIdentifier: pid_t
        let bundleIdentifier: String?
        let bundleURL: URL?
        var isRegular = true
        var isHidden = false
        var isTerminated = false
        var hideSucceeds = true
        var restored = 0
        var activated = 0

        init(pid: pid_t, identifier: String, url: URL) {
            processIdentifier = pid
            bundleIdentifier = identifier
            bundleURL = url
        }
        func hide() -> Bool {
            isHidden = hideSucceeds
            return hideSucceeds
        }
        func restore(activate: Bool) {
            isHidden = false
            restored += 1
            if activate { activated += 1 }
        }
    }

    private final class Context: DeviceAuthenticationContext {
        var touchIDAvailable = true
        var method: DeviceAuthenticationMethod?
        var callback: (@MainActor @Sendable (Bool) -> Void)?
        func canEvaluate(_ method: DeviceAuthenticationMethod) -> Bool { method != .touchID || touchIDAvailable }
        func evaluate(_ method: DeviceAuthenticationMethod, reason: String, reply: @escaping @MainActor @Sendable (Bool) -> Void) {
            self.method = method
            callback = reply
        }
        func invalidate() {}
        func reply(_ success: Bool) { callback?(success) }
    }

    private final class Camera: DeviceFaceCamera {
        var isAuthorized = false
        var previewSession: AVCaptureSession? { nil }
        func requestAuthorization(_ reply: @escaping @MainActor @Sendable (Bool) -> Void) { reply(false) }
        func start(_ observe: @escaping @MainActor @Sendable (DeviceFaceFrame) -> Void) {}
        func stop() {}
    }

    private struct Templates: DeviceFaceTemplateStore {
        func containsEnrollment() -> Bool { false }
        func load() throws -> FaceTemplate? { nil }
        func save(_ template: FaceTemplate) throws {}
        func remove() throws {}
    }
}
