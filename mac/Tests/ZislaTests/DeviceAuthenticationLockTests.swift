import AppKit
@preconcurrency import AVFoundation
import SwiftUI
import Foundation
import LocalAuthentication
import Security
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

private let openEyes = FaceChallenge.EyeOpenness(left: 0.28, right: 0.26)
private let closedEyes = FaceChallenge.EyeOpenness(left: 0.08, right: 0.07)

@MainActor
struct DeviceAuthenticationLockTests {
    @Test
    func enablingKeepsSettingsUsableWithoutPromptAndRestartStartsLocked() throws {
        let fixture = Fixture()
        let lock = fixture.lock()
        #expect(!lock.isEnabled && !lock.isLocked)
        lock.lock()
        #expect(!lock.isLocked)

        lock.setEnabled(true)
        try #require(lock.isEnabled && !lock.isLocked && !lock.isBusy && fixture.requests.isEmpty)
        #expect(lock.status == .idle && lock.showsSettings)

        let restarted = fixture.lock()
        #expect(restarted.isLocked)
        restarted.setEnabled(false)
        #expect(restarted.isEnabled && restarted.isLocked && fixture.requests.isEmpty)
        restarted.unlock(using: .deviceOwner)
        fixture.resolve(true)
        #expect(!restarted.isLocked)
        restarted.setEnabled(false)
        #expect(restarted.isEnabled && fixture.requests.last?.method == .deviceOwner)
        fixture.resolve(false)
        #expect(restarted.isEnabled && !restarted.isLocked && !restarted.isBusy)
        restarted.setEnabled(false)
        fixture.resolve(true)
        #expect(!fixture.lock().isEnabled && !restarted.showsSettings)
    }

    @Test
    func enablingRequiresAnAvailableNativeUnlockMethod() {
        let fixture = Fixture()
        fixture.available.remove(.deviceOwner)
        let lock = fixture.lock()
        lock.setEnabled(true)
        #expect(!lock.isEnabled && !fixture.lock().isEnabled && !lock.isBusy)
        #expect(lock.status == .failed("系统验证不可用") && fixture.requests.isEmpty)

        fixture.available.insert(.deviceOwner)
        lock.setEnabled(true)
        #expect(lock.isEnabled && lock.status == .idle && fixture.requests.isEmpty)
    }

    @Test
    func nativePromptSurvivesFocusLossAndCancellationAllowsRetry() {
        let fixture = Fixture(enabled: true)
        let lock = fixture.lock()
        lock.unlock(using: .touchID)
        let first = fixture.requests.last
        fixture.isActive = false
        lock.deactivate()
        #expect(lock.status == .systemPrompt && lock.isBusy && first?.invalidated == false)
        fixture.resolve(false)
        #expect(lock.isLocked && !lock.isBusy && lock.status == .failed("系统验证未完成"))

        fixture.isActive = true
        lock.unlock(using: .deviceOwner)
        fixture.resolve(true)
        #expect(!lock.isLocked)
    }

    @Test
    func nativeSuccessOnlyRevealsContentOnceZislaRegainsFocus() {
        let fixture = Fixture(enabled: true)
        let lock = fixture.lock()
        var visibilityChanges = 0
        lock.onVisibilityChange = { visibilityChanges += 1 }

        lock.unlock(using: .touchID)
        fixture.isActive = false
        lock.deactivate()
        fixture.resolve(true)
        lock.completePendingSystemAuthentication()
        #expect(lock.isLocked && lock.isBusy && visibilityChanges == 0)

        fixture.isActive = true
        lock.completePendingSystemAuthentication()
        #expect(!lock.isLocked && !lock.isBusy && visibilityChanges == 1)
        lock.completePendingSystemAuthentication()
        #expect(visibilityChanges == 1)
    }

    enum DeferredAuthenticationFailure: CaseIterable {
        case cancel, sleep, timeout, screenLocked, methodUnavailable
    }

    @Test(arguments: DeferredAuthenticationFailure.allCases)
    func deferredNativeSuccessFailsClosedAndAllowsAnotherAttempt(failure: DeferredAuthenticationFailure) {
        let fixture = Fixture(enabled: true)
        let lock = fixture.lock()
        lock.unlock(using: .touchID)
        fixture.isActive = false
        lock.deactivate()
        fixture.resolve(true)
        #expect(lock.isLocked && lock.isBusy)

        switch failure {
        case .cancel: lock.cancel()
        case .sleep:
            lock.setInterruption(.asleep, active: true)
            lock.setInterruption(.asleep, active: false)
        case .timeout: fixture.now = fixture.now.advanced(by: .seconds(61))
        case .screenLocked:
            fixture.screenLocked = true
            #expect(!lock.canOfferUnlock)
        case .methodUnavailable: fixture.available.remove(.touchID)
        }
        fixture.isActive = true
        lock.completePendingSystemAuthentication()
        #expect(lock.isLocked && !lock.isBusy)

        fixture.screenLocked = false
        lock.unlock(using: .deviceOwner)
        fixture.resolve(true)
        #expect(!lock.isLocked)
    }

    @Test
    func faceTemplateUsesNonInteractiveKeychainAttributes() throws {
        let attributes = try #require(KeychainQueryInteraction.disallow())
        let context = try #require(attributes[kSecUseAuthenticationContext as String] as? LAContext)
        #expect(context.interactionNotAllowed)
        #expect(attributes[kSecUseAuthenticationUI as String] != nil)
    }

    @Test
    func touchIDUsesBiometryPolicyAndOwnerCanUseSystemPassword() {
        let fixture = Fixture(enabled: true)
        let lock = fixture.lock()
        fixture.available.remove(.touchID)
        #expect(!lock.isTouchIDAvailable)
        lock.unlock(using: .touchID)
        #expect(fixture.requests.isEmpty && lock.isLocked)
        #expect(lock.status == .failed("系统验证不可用"))
        #expect(DeviceAuthenticationMethod.touchID.policy == .deviceOwnerAuthenticationWithBiometrics)
        #expect(DeviceAuthenticationMethod.deviceOwner.policy == .deviceOwnerAuthentication)

        fixture.available.insert(.touchID)
        lock.unlock(using: .touchID)
        #expect(fixture.requests.last?.method == .touchID)
        fixture.available.remove(.touchID)
        fixture.resolve(true)
        #expect(lock.isLocked)
        lock.unlock(using: .deviceOwner)
        #expect(fixture.requests.last?.method == .deviceOwner)
        fixture.resolve(true)
        #expect(!lock.isLocked)
    }

    @Test
    func overlappingSystemInterruptionsRequireAllResumeEventsAndFreshAuthentication() {
        let fixture = Fixture(enabled: true)
        let lock = fixture.lock()
        lock.unlock(using: .deviceOwner)
        let stale = fixture.requests.last
        lock.setInterruption(.asleep, active: true)
        lock.setInterruption(.screenLocked, active: true)
        lock.setInterruption(.inactiveSession, active: true)
        #expect(stale?.invalidated == true)
        lock.setInterruption(.screenLocked, active: false)
        lock.setInterruption(.inactiveSession, active: false)
        #expect(!lock.canOfferUnlock)
        lock.unlock(using: .deviceOwner)
        #expect(fixture.requests.count == 1)
        lock.setInterruption(.asleep, active: false)
        #expect(lock.canOfferUnlock)
        stale?.reply(true)
        #expect(lock.isLocked)
        lock.unlock(using: .deviceOwner)
        fixture.resolve(true)
        #expect(!lock.isLocked)
        lock.setInterruption(.screenLocked, active: true)
        #expect(lock.isLocked)
        lock.setInterruption(.screenLocked, active: false)
        #expect(lock.isLocked && lock.canOfferUnlock)
    }

    @Test
    func canceledSupersededAndExpiredSuccessesCannotRevealContent() {
        let fixture = Fixture(enabled: true)
        let lock = fixture.lock()

        lock.unlock(using: .touchID)
        let superseded = fixture.requests.last
        lock.unlock(using: .deviceOwner)
        superseded?.reply(true)
        #expect(lock.isLocked && superseded?.invalidated == true)
        let canceled = fixture.requests.last
        lock.cancel()
        canceled?.reply(true)
        #expect(lock.isLocked && canceled?.invalidated == true)

        lock.unlock(using: .deviceOwner)
        fixture.now = fixture.now.advanced(by: .seconds(61))
        fixture.resolve(true)
        #expect(lock.isLocked && lock.status == .failed("验证超时，请重试"))
        lock.unlock(using: .deviceOwner)
        let manuallyRelocked = fixture.requests.last
        lock.lock()
        manuallyRelocked?.reply(true)
        #expect(lock.isLocked && manuallyRelocked?.invalidated == true)
    }

    @Test
    func firstCameraAuthorizationWaitsForFocusBeforeEnrollmentStarts() {
        let fixture = Fixture()
        fixture.camera.isAuthorized = false
        let lock = fixture.lock()
        lock.setEnabled(true)
        lock.enrollFace()
        fixture.resolve(true)
        #expect(fixture.camera.observe == nil, "Camera capture must wait for camera permission")

        fixture.isActive = false
        lock.deactivate()
        #expect(lock.isBusy, "A system camera permission prompt must not cancel enrollment")
        fixture.camera.isAuthorized = true
        fixture.camera.authorizationReply?(true)
        #expect(fixture.camera.observe == nil, "Permission granted in the background must not start capture")

        fixture.isActive = true
        lock.completePendingSystemAuthentication()
        fixture.matchChallenge(lock)
        #expect(lock.isFaceEnrolled && fixture.templates.template?.isValid == true)
        #expect(fixture.camera.observe == nil)
    }

    @Test
    func contentUnlockWaitsForCameraAuthorizationAndFocus() throws {
        let fixture = Fixture(enabled: true, enrolled: true)
        fixture.camera.isAuthorized = false
        let lock = fixture.lock()
        lock.unlockWithCamera()
        #expect(fixture.camera.observe == nil, "Content unlock must wait for camera permission")
        let reply = try #require(fixture.camera.authorizationReply)

        fixture.isActive = false
        lock.deactivate()
        fixture.camera.isAuthorized = true
        reply(true)
        #expect(lock.isBusy && lock.isLocked && fixture.camera.observe == nil)
        #expect(fixture.requests.isEmpty)

        fixture.isActive = true
        lock.completePendingSystemAuthentication()
        fixture.matchChallenge(lock)
        #expect(lock.isLocked && fixture.requests.last?.method == .deviceOwner)
        fixture.resolve(true)
        #expect(!lock.isLocked && !lock.isBusy && fixture.camera.observe == nil)
    }

    @Test(arguments: CameraAuthorizationFailure.allCases)
    func unsuccessfulCameraAuthorizationKeepsContentLocked(failure: CameraAuthorizationFailure) throws {
        let fixture = Fixture(enabled: true, enrolled: true)
        fixture.camera.isAuthorized = false
        let lock = fixture.lock()
        lock.unlockWithCamera()
        let reply = try #require(fixture.camera.authorizationReply)
        switch failure {
        case .denied: break
        case .canceled: lock.cancel()
        case .expired: fixture.now = fixture.now.advanced(by: .seconds(61))
        case .screenLocked: fixture.screenLocked = true
        }
        fixture.camera.isAuthorized = failure != .denied
        reply(failure != .denied)
        lock.completePendingSystemAuthentication()
        #expect(lock.isLocked && !lock.isBusy && fixture.camera.observe == nil)
        #expect(fixture.requests.isEmpty && lock.isFaceEnrolled)

        fixture.screenLocked = false
        lock.unlock(using: .deviceOwner)
        fixture.resolve(true)
        #expect(!lock.isLocked)
    }

    enum CameraAuthorizationFailure: CaseIterable { case denied, canceled, expired, screenLocked }

    @Test(arguments: CameraAuthorizationFailure.allCases)
    func unsuccessfulCameraAuthorizationCannotStartOrPersistEnrollment(failure: CameraAuthorizationFailure) {
        let fixture = Fixture()
        fixture.camera.isAuthorized = false
        let lock = fixture.lock()
        lock.setEnabled(true)
        lock.enrollFace()
        fixture.resolve(true)
        let reply = fixture.camera.authorizationReply
        switch failure {
        case .denied: break
        case .canceled: lock.cancel()
        case .expired: fixture.now = fixture.now.advanced(by: .seconds(61))
        case .screenLocked: fixture.screenLocked = true
        }
        fixture.camera.isAuthorized = failure != .denied
        reply?(failure != .denied)
        lock.completePendingSystemAuthentication()
        #expect(!lock.isBusy && fixture.camera.observe == nil)
        #expect(!lock.isFaceEnrolled && fixture.templates.template == nil)
    }

    @Test
    func faceEnrollmentAndDeletionRequireNativeAuthenticationAndPersistOnlyCompletedTemplate() {
        let fixture = Fixture()
        let lock = fixture.lock()
        lock.enrollFace()
        #expect(fixture.requests.last?.method == .deviceOwner && fixture.camera.observe == nil)
        lock.cancel()
        lock.setEnabled(true)
        lock.enrollFace()
        fixture.resolve(false)
        #expect(fixture.camera.observe == nil && !lock.isFaceEnrolled)

        lock.enrollFace()
        fixture.resolve(true)
        fixture.matchPrompt(lock)
        #expect(!lock.isFaceEnrolled && fixture.templates.template == nil)
        lock.cancel()
        #expect(fixture.camera.observe == nil)
        lock.enrollFace()
        fixture.resolve(true)
        fixture.matchChallenge(lock)
        #expect(lock.isFaceEnrolled && fixture.templates.template?.isValid == true)
        #expect(fixture.lock().isFaceEnrolled && fixture.camera.observe == nil)

        lock.setEnabled(false)
        fixture.resolve(true)
        #expect(!lock.isEnabled && lock.showsSettings)
        #expect(fixture.lock().showsSettings)
        lock.deleteFace()
        fixture.resolve(false)
        #expect(lock.isFaceEnrolled && lock.showsSettings && fixture.templates.template != nil)
        lock.deleteFace()
        fixture.resolve(true)
        #expect(!lock.isFaceEnrolled && !lock.showsSettings && fixture.templates.template == nil && !fixture.lock().isFaceEnrolled)
    }

    @Test
    func dependentFaceApplicationPreventsDeletingItsOnlyTemplate() {
        let fixture = Fixture(enrolled: true)
        let lock = fixture.lock()
        lock.hasDependentFaceLocks = { true }
        lock.deleteFace()
        #expect(lock.isFaceEnrolled && fixture.templates.template != nil && fixture.requests.isEmpty)
        #expect(lock.status == .failed("请先更改应用锁的人脸验证方式"))
    }

    @Test
    func sharedFaceTemplateChangesRefreshTheOtherAuthenticationController() {
        let fixture = Fixture()
        let enrollment = fixture.lock()
        let application = fixture.lock()
        enrollment.onFaceEnrollmentChange = { application.refreshFaceEnrollment() }
        enrollment.enrollFace()
        fixture.resolve(true)
        fixture.matchChallenge(enrollment)
        #expect(enrollment.isFaceEnrolled && application.isFaceEnrolled)
        enrollment.deleteFace()
        fixture.resolve(true)
        #expect(!enrollment.isFaceEnrolled && !application.isFaceEnrolled)
    }

    @Test(arguments: [ApplicationLockMethod.system, .touchID, .face])
    func applicationAuthenticationUsesOnlyItsSelectedMethod(method: ApplicationLockMethod) {
        let fixture = Fixture(enrolled: true)
        let lock = fixture.lock()
        var completions = 0
        lock.authenticateApplication(using: method) { completions += 1 }
        if method == .face {
            #expect(fixture.requests.isEmpty && fixture.camera.observe != nil)
            fixture.matchChallenge(lock)
        }
        #expect(fixture.requests.last?.method == (method == .touchID ? .touchID : .deviceOwner))
        #expect(completions == 0 && !lock.isEnabled && !lock.isLocked)
        fixture.resolve(true)
        #expect(completions == 1 && !lock.isEnabled && !lock.isLocked)
    }

    enum ApplicationFaceFailure: CaseIterable {
        case missingTemplate, mismatch, liveness
    }

    @Test(arguments: ApplicationFaceFailure.allCases)
    func applicationFaceFailuresOfferOnlyTheConfiguredMethod(failure: ApplicationFaceFailure) {
        let fixture = Fixture(enrolled: true)
        let lock = fixture.lock()
        if failure == .missingTemplate { fixture.templates.template = nil }
        var completions = 0
        lock.authenticateApplication(using: .face) { completions += 1 }
        let expected: String
        switch failure {
        case .missingTemplate:
            expected = "人脸模板不可用"
        case .mismatch:
            fixture.emit(.face(.straight, Fixture.vector(at: 1), eyes: openEyes))
            expected = "人脸不匹配，请重试"
        case .liveness:
            for _ in 0..<3 {
                guard case .cameraPrompt(.pose(_)) = lock.status else { break }
                fixture.matchPrompt(lock)
            }
            fixture.now = fixture.now.advanced(by: .seconds(4))
            fixture.emit(.face(.straight, Fixture.vector(), eyes: openEyes))
            expected = "未完成活体校验，请重试"
        }
        #expect(lock.status == .failed(expected))
        #expect(completions == 0 && fixture.requests.isEmpty && fixture.camera.observe == nil)
    }

    @Test(arguments: AppLanguage.allCases)
    func applicationCameraWindowFitsLongNamesAndLocalizedInstructions(language: AppLanguage) async throws {
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let fixture = Fixture(enrolled: true)
        fixture.camera.previewSession = AVCaptureSession()
        let lock = fixture.lock()
        let application = LockedApplication(bundleIdentifier: "test.long.application", url: URL(fileURLWithPath: "/Applications/Long.app"),
                                            name: String(repeating: "Long Application Name ", count: 12), method: .face)
        let host = NSHostingView(rootView: DeviceAuthenticationView(lock: lock, enrollment: false, showsTouchID: false,
                                                                    application: application, onAuthenticateApplication: {})
                .environment(\.locale, language.locale)
                .environment(\.layoutDirection, language.isRightToLeft ? .rightToLeft : .leftToRight))
        let window = NSPanel(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { lock.cancel(); window.close() }
        func layout() async {
            for _ in 0..<5 {
                host.layoutSubtreeIfNeeded()
                await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
            }
        }
        func value(_ object: NSObject, _ key: String) -> Any? {
            object.responds(to: NSSelectorFromString(key)) ? object.value(forKey: key) : nil
        }
        func objects(_ object: NSObject) -> [NSObject] {
            [object] + (value(object, "accessibilityChildren") as? [NSObject] ?? []).flatMap(objects)
        }
        await layout()
        lock.authenticateApplication(using: .face) {}
        for _ in 0..<6 {
            await layout()
            guard case let .cameraPrompt(prompt) = lock.status else {
                Issue.record("Expected a camera prompt while checking the application window")
                break
            }
            let screenBounds = window.convertToScreen(host.convert(host.bounds, to: nil)).insetBy(dx: -1, dy: -1)
            let accessible = objects(host)
            let instruction = try #require(accessible.first {
                value($0, "accessibilityValue") as? String == AppLocalization.string(prompt.instruction, language: language)
            })
            let instructionFrame = try #require(value(instruction, "accessibilityFrame") as? NSRect)
            let fullInstruction = NSHostingView(rootView: Text(AppLocalization.string(prompt.instruction, language: language))
                .frame(width: instructionFrame.width).fixedSize(horizontal: false, vertical: true))
            #expect(instructionFrame.height >= fullInstruction.fittingSize.height - 1)
            #expect(abs(host.frame.width - 398) < 1 && abs(host.frame.height - host.fittingSize.height) < 1)
            func previews(in view: NSView) -> [CameraPreviewNSView] {
                (view as? CameraPreviewNSView).map { [$0] } ?? view.subviews.flatMap { previews(in: $0) }
            }
            let preview = try #require(previews(in: host).first)
            let previewFrame = preview.convert(preview.bounds, to: host)
            #expect(abs(previewFrame.height - 130) < 1 && host.bounds.insetBy(dx: -1, dy: -1).contains(previewFrame))
            for object in accessible {
                if let frame = value(object, "accessibilityFrame") as? NSRect, frame.width > 0, frame.height > 0 {
                    #expect(screenBounds.contains(frame), "\(language.rawValue) authentication content exceeds its window")
                }
            }
            fixture.matchPrompt(lock)
        }
        #expect(!fixture.camera.previewSession!.isRunning && !window.isVisible)
    }

    @Test(arguments: [false, true])
    func cameraCheckCancelsWhenZislaLosesFocus(beforeNextFrame: Bool) {
        let fixture = Fixture(enabled: true, enrolled: true)
        let lock = fixture.lock()
        lock.unlockWithCamera()
        let staleFrame = fixture.camera.observe
        fixture.isActive = false
        if beforeNextFrame {
            lock.deactivate()
            #expect(!lock.isBusy && fixture.camera.observe == nil)
        }
        staleFrame?(.observation(.face(.straight, Fixture.vector()), capturedAt: fixture.now))
        #expect(lock.isLocked && !lock.isBusy && fixture.camera.observe == nil)
        #expect(lock.status == .idle && fixture.requests.isEmpty)
    }

    @Test
    func aMatchingChallengeStillRequiresSuccessfulNativeVerification() {
        let fixture = Fixture(enabled: true, enrolled: true)
        let lock = fixture.lock()
        lock.unlockWithCamera()
        fixture.matchChallenge(lock)
        #expect(lock.isLocked && fixture.camera.observe == nil)
        #expect(fixture.requests.last?.method == .deviceOwner)
        fixture.resolve(false)
        #expect(lock.isLocked)

        lock.unlockWithCamera()
        fixture.matchChallenge(lock)
        fixture.camera.isAuthorized = false
        fixture.resolve(true)
        #expect(lock.isLocked && lock.status == .failed("未获得摄像头权限"))

        fixture.camera.isAuthorized = true
        lock.unlockWithCamera()
        fixture.matchChallenge(lock)
        fixture.resolve(true)
        #expect(!lock.isLocked)
    }

    @Test
    func livenessTimeoutStopsCaptureAndKeepsNativeUnlockAvailable() {
        let fixture = Fixture(enabled: true, enrolled: true)
        let lock = fixture.lock()
        lock.unlockWithCamera()
        for _ in 0..<3 {
            guard case .cameraPrompt(.pose(_)) = lock.status else { break }
            fixture.matchPrompt(lock)
        }
        #expect(lock.status == .cameraPrompt(.closeEyes))
        fixture.now = fixture.now.advanced(by: .seconds(4))
        fixture.emit(.face(.straight, Fixture.vector(), eyes: openEyes))
        #expect(lock.status == .failed("未完成活体校验，请重试或使用系统验证"))
        #expect(lock.isLocked && fixture.requests.isEmpty && fixture.camera.observe == nil)

        lock.unlock(using: .deviceOwner)
        fixture.resolve(true)
        #expect(!lock.isLocked)
    }

    @Test(arguments: [false, true])
    func notificationMuteSuppressesTheEyeCueButTheChallengeContinues(muted: Bool) {
        let fixture = Fixture(enabled: true, enrolled: true)
        fixture.notificationsMuted = muted
        let lock = fixture.lock()
        lock.unlockWithCamera()
        fixture.matchChallenge(lock)

        #expect(fixture.openEyesCues == (muted ? 0 : 1))
        #expect(lock.isLocked && fixture.requests.last?.method == .deviceOwner)
        fixture.resolve(true)
        #expect(!lock.isLocked)
    }

    @Test
    func wrongMultipleAndMissingFacesFailClosedWhileNativeUnlockStillWorks() {
        let fixture = Fixture(enabled: true, enrolled: true)
        let lock = fixture.lock()
        lock.unlockWithCamera()
        fixture.emit(.face(.straight, Fixture.vector(at: 1), eyes: openEyes))
        #expect(lock.isLocked && fixture.requests.isEmpty && fixture.camera.observe == nil)
        #expect(lock.status == .failed("人脸不匹配，请重试或使用系统验证"))

        lock.unlockWithCamera()
        fixture.matchPrompt(lock)
        fixture.emit(.multipleFaces)
        #expect(lock.isLocked && fixture.requests.isEmpty && fixture.camera.observe == nil)
        #expect(lock.status == .failed("请确保画面中只有一张脸"))

        lock.unlockWithCamera()
        fixture.emit(.noUsableFace)
        let stale = fixture.camera.observe
        fixture.now = fixture.now.advanced(by: .seconds(26))
        stale?(.observation(.noUsableFace, capturedAt: fixture.now))
        #expect(lock.isLocked && fixture.requests.isEmpty && fixture.camera.observe == nil)
        #expect(lock.status == .failed("验证超时，请重试"))

        lock.unlock(using: .deviceOwner)
        stale?(.observation(.face(.straight, Fixture.vector()), capturedAt: fixture.now))
        #expect(lock.isLocked)
        fixture.resolve(true)
        #expect(!lock.isLocked)
    }

    @Test
    func unavailableStorageAndDeniedCameraLeaveBothNativeChoicesIndependent() {
        let fixture = Fixture(enabled: true, enrolled: true)
        let lock = fixture.lock()
        fixture.templates.template = nil
        lock.unlockWithCamera()
        #expect(lock.status == .failed("人脸模板不可用，请使用系统验证"))
        #expect(fixture.camera.observe == nil && lock.isLocked)
        fixture.templates.template = Fixture.template
        fixture.camera.isAuthorized = false
        lock.unlockWithCamera()
        fixture.camera.observe?(.failure("未获得摄像头权限"))
        #expect(lock.isLocked && fixture.camera.observe == nil)

        lock.unlock(using: .touchID)
        fixture.resolve(true)
        #expect(!lock.isLocked)
    }

    @MainActor
    private final class Fixture {
        let defaults: UserDefaults
        let camera = FakeCamera()
        let templates = FakeTemplates()
        let suiteName = "DeviceAuthenticationLockTests.\(UUID())"
        var requests: [FakeContext] = []
        var available: Set<DeviceAuthenticationMethod> = [.deviceOwner, .touchID]
        var isActive = true
        var screenLocked = false
        var notificationsMuted = false
        var openEyesCues = 0
        var now = ContinuousClock.now

        init(enabled: Bool = false, enrolled: Bool = false) {
            defaults = UserDefaults(suiteName: suiteName)!
            defaults.set(enabled, forKey: DeviceAuthenticationLock.enabledKey)
            if enrolled { templates.template = Self.template }
        }

        isolated deinit { defaults.removePersistentDomain(forName: suiteName) }

        static func vector(at index: Int = 0) -> [Float] {
            (0..<FaceTemplate.size).map { $0 == index ? 1 : 0 }
        }

        static var template: FaceTemplate {
            FaceTemplate(poses: Dictionary(uniqueKeysWithValues: FacePose.allCases.map { ($0, vector()) }))
        }

        func lock() -> DeviceAuthenticationLock {
            DeviceAuthenticationLock(
                defaults: defaults, camera: camera, templates: templates,
                makeContext: { FakeContext(fixture: self) },
                isAppActive: { self.isActive }, isScreenLocked: { self.screenLocked },
                notificationsMuted: { self.notificationsMuted }, playOpenEyesCue: { self.openEyesCues += 1 },
                language: { .english }, now: { self.now }
            )
        }

        func resolve(_ success: Bool) {
            requests.last?.reply(success)
        }

        func emit(_ observation: FaceChallenge.Observation) {
            now = now.advanced(by: .milliseconds(160))
            camera.observe?(.observation(observation, capturedAt: now))
        }

        func matchPrompt(_ lock: DeviceAuthenticationLock) {
            guard case let .cameraPrompt(prompt) = lock.status else {
                Issue.record("Expected an active camera prompt")
                return
            }
            let eyes = prompt == .closeEyes ? closedEyes : openEyes
            for _ in 0..<10 {
                guard lock.status == .cameraPrompt(prompt) else { break }
                emit(.face(prompt.pose, Self.vector(), eyes: eyes))
            }
        }

        func matchChallenge(_ lock: DeviceAuthenticationLock) {
            for _ in 0..<6 { matchPrompt(lock) }
        }
    }

    private final class FakeContext: DeviceAuthenticationContext {
        private unowned let fixture: Fixture
        private(set) var invalidated = false
        private(set) var method: DeviceAuthenticationMethod?
        private(set) var callback: (@MainActor @Sendable (Bool) -> Void)?

        init(fixture: Fixture) { self.fixture = fixture }

        func canEvaluate(_ method: DeviceAuthenticationMethod) -> Bool {
            fixture.available.contains(method)
        }

        func evaluate(_ method: DeviceAuthenticationMethod, reason: String,
                      reply: @escaping @MainActor @Sendable (Bool) -> Void) {
            self.method = method
            callback = reply
            fixture.requests.append(self)
        }

        func reply(_ result: Bool) { callback?(result) }
        func invalidate() { invalidated = true }
    }

    private final class FakeCamera: DeviceFaceCamera {
        var isAuthorized = true
        var previewSession: AVCaptureSession?
        var observe: (@MainActor @Sendable (DeviceFaceFrame) -> Void)?
        var authorizationReply: (@MainActor @Sendable (Bool) -> Void)?

        func requestAuthorization(_ reply: @escaping @MainActor @Sendable (Bool) -> Void) {
            if isAuthorized { reply(true) } else { authorizationReply = reply }
        }
        func start(_ observe: @escaping @MainActor @Sendable (DeviceFaceFrame) -> Void) { self.observe = observe }
        func stop() { observe = nil }
    }

    private final class FakeTemplates: DeviceFaceTemplateStore {
        var template: FaceTemplate?

        func containsEnrollment() -> Bool { template != nil }
        func load() throws -> FaceTemplate? { template }
        func save(_ template: FaceTemplate) throws { self.template = template }
        func remove() throws { template = nil }
    }
}

struct DeviceFaceChallengeTests {
    @Test
    func progressUsesOnlyAcceptedFramesAndResetsInterruptedEvidence() {
        var frames = Frames()
        #expect(frames.challenge.progress == 0)
        #expect(frames.send(.noUsableFace) == .waiting)
        #expect(frames.challenge.progress == 0)
        #expect(frames.send(.straight) == .waiting)
        #expect(frames.challenge.progress == 0.5 / 6)
        #expect(frames.send(.noUsableFace) == .waiting)
        #expect(frames.challenge.progress == 0)
        _ = frames.send(.straight)
        _ = frames.send(.straight)
        #expect(frames.challenge.progress == 1.0 / 6)
        #expect(frames.send(.straight, eyes: closedEyes) == .waiting)
        #expect(frames.challenge.progress == 1.0 / 6)
        #expect(frames.send(.straight, eyes: closedEyes) == .waiting)
        #expect(frames.challenge.progress > 1.0 / 6)
        #expect(frames.send(.straight) == .waiting)
        #expect(frames.challenge.progress == 1.0 / 6)
    }

    @Test
    func movingHeadWithoutAnEyeResponseNeverVerifies() {
        var frames = Frames(eyesBeforeFirstTurn: false)
        for pose in [FacePose.straight, .left, .straight, .right] {
            _ = frames.send(pose)
            #expect(frames.send(pose) != .verified)
        }
        #expect(frames.challenge.prompt == .closeEyes)
    }

    @Test(arguments: [false, true])
    func challengeRequiresNeutralFramesBetweenTurnsAndRejectsChangedIdentity(rightFirst: Bool) {
        var frames = Frames(rightFirst: rightFirst, eyesBeforeFirstTurn: false)
        let firstTurn: FacePose = rightFirst ? .right : .left
        let otherTurn: FacePose = rightFirst ? .left : .right
        #expect(frames.send(firstTurn) == .waiting)
        #expect(frames.send(.straight) == .waiting)
        #expect(frames.send(.noUsableFace) == .waiting)
        #expect(frames.send(.straight) == .waiting)
        #expect(frames.send(.straight) == .next(.pose(firstTurn)))
        #expect(frames.send(firstTurn) == .waiting)
        #expect(frames.send(firstTurn) == .next(.pose(.straight)))
        #expect(frames.send(otherTurn) == .waiting)
        #expect(frames.send(.straight) == .waiting)
        #expect(frames.send(.straight) == .next(.closeEyes))
        frames.completeEyePrompts(next: otherTurn)
        #expect(frames.send(otherTurn, vector: Frames.vector(at: 1)) == .mismatch)
    }

    @Test(arguments: [false, true], [false, true])
    func responsiveLivenessPassesWithEitherTurnOrderAndEyePromptPosition(rightFirst: Bool, eyesBeforeFirstTurn: Bool) {
        var frames = Frames(rightFirst: rightFirst, eyesBeforeFirstTurn: eyesBeforeFirstTurn)
        let first: FacePose = rightFirst ? .right : .left
        let second: FacePose = rightFirst ? .left : .right
        #expect(frames.send(.straight) == .waiting)
        #expect(frames.send(.straight) == .next(eyesBeforeFirstTurn ? .closeEyes : .pose(first)))
        if eyesBeforeFirstTurn { frames.completeEyePrompts(next: first) }

        #expect(frames.send(first) == .waiting)
        #expect(frames.send(first) == .next(.pose(.straight)))
        #expect(frames.send(.straight) == .waiting)
        #expect(frames.send(.straight) == .next(eyesBeforeFirstTurn ? .pose(second) : .closeEyes))
        if !eyesBeforeFirstTurn { frames.completeEyePrompts(next: second) }

        #expect(frames.send(second) == .waiting)
        #expect(frames.send(second) == .verified)
    }

    @Test
    func closedEyesNeedAPrecedingOpenBaselineAndBothEyesMustRespond() {
        var frames = Frames()
        let oneEyeClosed = FaceChallenge.EyeOpenness(left: 0.07, right: 0.26)
        for _ in 0..<3 { #expect(frames.send(.straight, eyes: closedEyes) == .waiting) }
        #expect(frames.send(.straight, eyes: nil) == .waiting)
        #expect(frames.send(.straight) == .waiting)
        #expect(frames.send(.straight) == .next(.closeEyes))
        for _ in 0..<6 { #expect(frames.send(.straight, eyes: oneEyeClosed) == .waiting) }
        #expect(frames.challenge.prompt == .closeEyes)
    }

    @Test
    func earlyOrInterruptedRecordedEyeResponsesCannotAdvanceTheChallenge() {
        var frames = Frames(minimumClosure: .seconds(1.2))
        _ = frames.send(.straight)
        #expect(frames.send(.straight) == .next(.closeEyes))
        let earlier = frames.now
        let closed = FaceChallenge.Observation.face(.straight, Frames.vector(), eyes: closedEyes)

        #expect(frames.send(closed, capturedAt: earlier) == .waiting)
        #expect(frames.send(closed) == .waiting)
        let first = frames.now
        #expect(frames.send(closed, capturedAt: first) == .waiting)
        #expect(frames.send(closed, capturedAt: earlier) == .waiting)
        #expect(frames.send(.straight, eyes: closedEyes, after: .milliseconds(600)) == .waiting)
        #expect(frames.send(.straight, eyes: closedEyes) == .waiting)
        #expect(frames.send(.straight) == .waiting)
        #expect(frames.challenge.prompt == .closeEyes)
    }

    @Test
    func aNewerFrameCapturedBeforeThePromptCannotStartTheHold() {
        var frames = Frames()
        _ = frames.send(.straight)
        let secondFaceTime = frames.now.advanced(by: .milliseconds(170))
        let baseline = FaceChallenge.Observation.face(.straight, Frames.vector(), eyes: openEyes)
        #expect(frames.send(baseline, capturedAt: secondFaceTime, after: .milliseconds(400)) == .next(.closeEyes))

        let buffered = FaceChallenge.Observation.face(.straight, Frames.vector(), eyes: closedEyes)
        let capturedBeforePrompt = secondFaceTime.advanced(by: .milliseconds(200))
        #expect(frames.send(buffered, capturedAt: capturedBeforePrompt, after: .milliseconds(100)) == .waiting)
        for _ in 0..<4 { #expect(frames.send(.straight, eyes: closedEyes) == .waiting) }
        #expect(frames.send(.straight, eyes: closedEyes) == .next(.openEyes))
    }

    @Test
    func reopeningRequiresCurrentEyesFromTheSameFaceAfterTheNewPrompt() {
        var frames = Frames()
        _ = frames.send(.straight)
        _ = frames.send(.straight)
        for _ in 0..<4 { #expect(frames.send(.straight, eyes: closedEyes) == .waiting) }
        #expect(frames.send(.straight, eyes: closedEyes) == .next(.openEyes))
        let issuedAt = frames.now
        let reopened = FaceChallenge.Observation.face(.straight, Frames.vector(), eyes: openEyes)
        #expect(frames.send(reopened, capturedAt: issuedAt) == .waiting)
        #expect(frames.send(reopened) == .waiting)
        #expect(frames.send(.straight, vector: Frames.vector(at: 1)) == .mismatch)
        #expect(frames.send(.noUsableFace) == .livenessFailed)
    }

    @Test
    func visionPrecisionEstimatesDoNotDiscardAnOtherwiseUsableEye() throws {
        let points = [CGPoint(x: -10, y: 0), CGPoint(x: -5, y: 2), CGPoint(x: 5, y: 2),
                      CGPoint(x: 10, y: 0), CGPoint(x: 5, y: -2), CGPoint(x: -5, y: -2)]
        let precision: [Float] = [0.007659912, 0.0074310303, 0.005996704, 0.009262085, 0.0053100586, 0.006713867]
        let opening = try #require(EyeGeometry.opening(points: points, precision: precision),
                                   "Vision placement precision estimates are not confidence probabilities")
        #expect(abs(opening - 0.2) < 0.001)
    }

    @Test
    func eyeMeasurementsRequireConfidentLandmarksAndAccountForHeadRoll() throws {
        let points = [CGPoint(x: -10, y: 0), CGPoint(x: -5, y: 1), CGPoint(x: 0, y: 2), CGPoint(x: 5, y: 1),
                      CGPoint(x: 10, y: 0), CGPoint(x: 5, y: -1), CGPoint(x: 0, y: -2), CGPoint(x: -5, y: -1)]
        let precision = Array(repeating: Float(0.9), count: points.count)
        let upright = try #require(EyeGeometry.opening(points: points, precision: precision))
        let turned = points.map { CGPoint(x: -$0.y, y: $0.x) }
        let rotated = try #require(EyeGeometry.opening(points: turned, precision: precision))
        #expect(abs(upright - 0.2) < 0.001)
        #expect(abs(upright - rotated) < 0.001)
        #expect(EyeGeometry.opening(points: points, precision: nil) == nil)
        var obstructed = precision
        obstructed[0] = -.infinity
        #expect(EyeGeometry.opening(points: points, precision: obstructed) == nil)
        #expect(EyeGeometry.opening(points: points.map { CGPoint(x: $0.x / 4, y: $0.y / 4) }, precision: precision) == nil)
    }

    private struct Frames {
        var now = ContinuousClock.now
        var challenge: FaceChallenge

        init(rightFirst: Bool = false, eyesBeforeFirstTurn: Bool = true, minimumClosure: Duration = .milliseconds(650)) {
            let template = FaceTemplate(poses: Dictionary(uniqueKeysWithValues: FacePose.allCases.map { ($0, Self.vector()) }))
            challenge = FaceChallenge(purpose: .verification(template), startedAt: now, rightFirst: rightFirst,
                                      eyesBeforeFirstTurn: eyesBeforeFirstTurn, minimumClosure: minimumClosure)
        }

        static func vector(at index: Int = 0) -> [Float] {
            (0..<FaceTemplate.size).map { $0 == index ? 1 : 0 }
        }

        mutating func send(_ pose: FacePose, vector: [Float] = Frames.vector(), eyes: FaceChallenge.EyeOpenness? = openEyes,
                           after delay: Duration = .milliseconds(200)) -> FaceChallenge.Result {
            send(.face(pose, vector, eyes: eyes), after: delay)
        }

        mutating func send(_ observation: FaceChallenge.Observation, capturedAt: ContinuousClock.Instant? = nil,
                           after delay: Duration = .milliseconds(200)) -> FaceChallenge.Result {
            now = now.advanced(by: delay)
            return challenge.receive(observation, capturedAt: capturedAt ?? now, now: now)
        }

        mutating func completeEyePrompts(next pose: FacePose) {
            for _ in 0..<4 { #expect(send(.straight, eyes: closedEyes) == .waiting) }
            #expect(send(.straight, eyes: closedEyes) == .next(.openEyes))
            #expect(send(.straight) == .waiting)
            #expect(send(.straight) == .next(.pose(pose)))
        }
    }

    @Test
    func faceModelRunsOnAnInMemoryImageAndReturnsItsEmbeddingShape() throws {
        let model = try FaceEmbeddingModel()
        var pixels: CVPixelBuffer?
        let status = CVPixelBufferCreate(nil, 112, 112, kCVPixelFormatType_32BGRA, nil, &pixels)
        try #require(status == kCVReturnSuccess)
        let image = try #require(pixels)
        CVPixelBufferLockBaseAddress(image, [])
        if let pixels = CVPixelBufferGetBaseAddress(image) {
            memset(pixels, 120, CVPixelBufferGetBytesPerRow(image) * CVPixelBufferGetHeight(image))
        }
        CVPixelBufferUnlockBaseAddress(image, [])
        let vector = try model.predict(pixels: image)
        #expect(vector.count == 128)
        #expect(vector.allSatisfy { $0.isFinite })
        #expect(FaceTemplate.normalized(vector) != nil)
    }
}
