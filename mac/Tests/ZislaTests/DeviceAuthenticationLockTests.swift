@preconcurrency import AVFoundation
import Foundation
import LocalAuthentication
import Security
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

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
    func faceEnrollmentAndDeletionRequireNativeAuthenticationAndPersistOnlyCompletedTemplate() {
        let fixture = Fixture()
        let lock = fixture.lock()
        lock.enrollFace()
        #expect(fixture.requests.isEmpty && fixture.camera.observe == nil)

        lock.setEnabled(true)
        lock.enrollFace()
        fixture.resolve(false)
        #expect(fixture.camera.observe == nil && !lock.isFaceEnrolled)

        lock.enrollFace()
        fixture.resolve(true)
        fixture.matchOnePose(lock)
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
        staleFrame?(.observation(.face(.straight, Fixture.vector())))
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
    func wrongMultipleAndMissingFacesFailClosedWhileNativeUnlockStillWorks() {
        let fixture = Fixture(enabled: true, enrolled: true)
        let lock = fixture.lock()
        lock.unlockWithCamera()
        fixture.camera.observe?(.observation(.face(.straight, Fixture.vector(at: 1))))
        #expect(lock.isLocked && fixture.requests.isEmpty && fixture.camera.observe == nil)
        #expect(lock.status == .failed("人脸不匹配，请重试或使用系统验证"))

        lock.unlockWithCamera()
        fixture.matchOnePose(lock)
        fixture.camera.observe?(.observation(.multipleFaces))
        #expect(lock.isLocked && fixture.requests.isEmpty && fixture.camera.observe == nil)
        #expect(lock.status == .failed("请确保画面中只有一张脸"))

        lock.unlockWithCamera()
        fixture.camera.observe?(.observation(.noUsableFace))
        let stale = fixture.camera.observe
        fixture.now = fixture.now.advanced(by: .seconds(26))
        stale?(.observation(.noUsableFace))
        #expect(lock.isLocked && fixture.requests.isEmpty && fixture.camera.observe == nil)
        #expect(lock.status == .failed("验证超时，请重试"))

        lock.unlock(using: .deviceOwner)
        stale?(.observation(.face(.straight, Fixture.vector())))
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
                language: { .english }, now: { self.now }
            )
        }

        func resolve(_ success: Bool) {
            requests.last?.reply(success)
        }

        func matchOnePose(_ lock: DeviceAuthenticationLock) {
            guard case let .cameraPrompt(pose) = lock.status else {
                Issue.record("Expected an active camera pose")
                return
            }
            camera.observe?(.observation(.face(pose, Self.vector())))
            camera.observe?(.observation(.face(pose, Self.vector())))
        }

        func matchChallenge(_ lock: DeviceAuthenticationLock) {
            for _ in 0..<4 { matchOnePose(lock) }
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
        var previewSession: AVCaptureSession? { nil }
        var observe: (@MainActor @Sendable (DeviceFaceFrame) -> Void)?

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
    @Test(arguments: [false, true])
    func challengeRequiresNeutralFramesBetweenTurnsAndRejectsChangedIdentity(rightFirst: Bool) {
        let source = FacePose.allCases
        let primary = (0..<FaceTemplate.size).map { $0 == 0 ? Float(1) : 0 }
        let different = (0..<FaceTemplate.size).map { $0 == 1 ? Float(1) : 0 }
        let template = FaceTemplate(poses: Dictionary(uniqueKeysWithValues: source.map { ($0, primary) }))
        let firstTurn: FacePose = rightFirst ? .right : .left
        let otherTurn: FacePose = rightFirst ? .left : .right
        var challenge = FaceChallenge(purpose: .verification(template), rightFirst: rightFirst)
        #expect(challenge.receive(.face(firstTurn, primary)) == .waiting)
        #expect(challenge.receive(.face(.straight, primary)) == .waiting)
        #expect(challenge.receive(.noUsableFace) == .waiting)
        #expect(challenge.receive(.face(.straight, primary)) == .waiting)
        #expect(challenge.receive(.face(.straight, primary)) == .next(firstTurn))
        #expect(challenge.receive(.face(firstTurn, primary)) == .waiting)
        #expect(challenge.receive(.face(firstTurn, primary)) == .next(.straight))
        #expect(challenge.receive(.face(otherTurn, primary)) == .waiting)
        #expect(challenge.receive(.face(.straight, primary)) == .waiting)
        #expect(challenge.receive(.face(.straight, primary)) == .next(otherTurn))
        #expect(challenge.receive(.face(otherTurn, different)) == .mismatch)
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
