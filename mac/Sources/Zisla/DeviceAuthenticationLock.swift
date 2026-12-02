@preconcurrency import AVFoundation
import Combine
import Foundation
import LocalAuthentication
import ZislaCore

enum DeviceAuthenticationMethod: Hashable {
    case deviceOwner
    case touchID

    var policy: LAPolicy {
        switch self {
        case .deviceOwner: .deviceOwnerAuthentication
        case .touchID: .deviceOwnerAuthenticationWithBiometrics
        }
    }
}

@MainActor
protocol DeviceAuthenticationContext: AnyObject {
    func canEvaluate(_ method: DeviceAuthenticationMethod) -> Bool
    func evaluate(
        _ method: DeviceAuthenticationMethod,
        reason: String,
        reply: @escaping @MainActor @Sendable (Bool) -> Void
    )
    func invalidate()
}

@MainActor
private final class LocalDeviceAuthenticationContext: DeviceAuthenticationContext {
    private let context = LAContext()

    func canEvaluate(_ method: DeviceAuthenticationMethod) -> Bool {
        context.canEvaluatePolicy(method.policy, error: nil)
            && (method != .touchID || context.biometryType == .touchID)
    }

    func evaluate(
        _ method: DeviceAuthenticationMethod,
        reason: String,
        reply: @escaping @MainActor @Sendable (Bool) -> Void
    ) {
        if method == .touchID { context.localizedFallbackTitle = "" }
        context.evaluatePolicy(method.policy, localizedReason: reason) { success, _ in
            Task { @MainActor in reply(success) }
        }
    }

    func invalidate() { context.invalidate() }
}

@MainActor
final class DeviceAuthenticationLock: ObservableObject {
    enum Interruption: Hashable {
        case screenLocked
        case inactiveSession
        case asleep
    }

    enum Status: Equatable {
        case idle
        case systemPrompt
        case cameraPrompt(FacePose)
        case failed(String)
    }

    private enum Request {
        case unlock
        case unlockAfterCamera
        case configure(Bool)
        case enrollFace
        case deleteFace

        var reason: String {
            switch self {
            case .unlock, .unlockAfterCamera: "解锁 Zisla 内容"
            case .configure: "更改 Zisla 内容锁设置"
            case .enrollFace: "登记本机人脸"
            case .deleteFace: "删除本机人脸"
            }
        }
    }

    private final class Attempt {
        let deadline: ContinuousClock.Instant
        var context: (any DeviceAuthenticationContext)?
        var usesCamera = false
        var expiration: Task<Void, Never>?

        init(deadline: ContinuousClock.Instant) {
            self.deadline = deadline
        }
    }

    static let enabledKey = "zisla-device-authentication-lock-v1"

    @Published private(set) var isEnabled: Bool
    @Published private(set) var isLocked: Bool
    @Published private(set) var isFaceEnrolled: Bool
    @Published private(set) var status: Status = .idle
    var onVisibilityChange: (() -> Void)?

    private let defaults: UserDefaults
    private let camera: any DeviceFaceCamera
    private let templates: any DeviceFaceTemplateStore
    private let makeContext: () -> any DeviceAuthenticationContext
    private let isAppActive: () -> Bool
    private let language: () -> AppLanguage
    private let now: () -> ContinuousClock.Instant
    private var interruptions: Set<Interruption> = []
    private var attempt: Attempt?

    init(
        defaults: UserDefaults = .standard,
        camera: any DeviceFaceCamera = LocalDeviceFaceCamera(),
        templates: any DeviceFaceTemplateStore = KeychainFaceTemplateStore(),
        makeContext: @escaping () -> any DeviceAuthenticationContext = { LocalDeviceAuthenticationContext() },
        isAppActive: @escaping () -> Bool,
        language: @escaping () -> AppLanguage,
        now: @escaping () -> ContinuousClock.Instant = { ContinuousClock.now }
    ) {
        self.defaults = defaults
        self.camera = camera
        self.templates = templates
        self.makeContext = makeContext
        self.isAppActive = isAppActive
        self.language = language
        self.now = now
        let enabled = defaults.bool(forKey: Self.enabledKey)
        isEnabled = enabled
        isLocked = enabled
        isFaceEnrolled = templates.containsEnrollment()
    }

    var canOfferUnlock: Bool { isLocked && interruptions.isEmpty }
    var isTouchIDAvailable: Bool { makeContext().canEvaluate(.touchID) }
    var isBusy: Bool { attempt != nil }
    var cameraPreviewSession: AVCaptureSession? { camera.previewSession }

    func setInterruption(_ interruption: Interruption, active: Bool) {
        if active {
            guard interruptions.insert(interruption).inserted else { return }
            lock()
        } else {
            interruptions.remove(interruption)
        }
    }

    func lock() {
        cancel()
        guard isEnabled, !isLocked else { return }
        isLocked = true
        onVisibilityChange?()
    }

    func cancel() {
        let previous = attempt
        attempt = nil
        previous?.expiration?.cancel()
        previous?.context?.invalidate()
        if previous?.usesCamera == true { camera.stop() }
        status = .idle
    }

    func deactivate() {
        if isBusy { cancel() }
    }

    func setEnabled(_ enabled: Bool) {
        guard !isLocked, enabled != isEnabled else { return }
        authenticate(.deviceOwner, for: .configure(enabled))
    }

    func enrollFace() {
        guard isEnabled, !isLocked else { return }
        authenticate(.deviceOwner, for: .enrollFace)
    }

    func deleteFace() {
        guard !isLocked, isFaceEnrolled else { return }
        authenticate(.deviceOwner, for: .deleteFace)
    }

    func unlock(using method: DeviceAuthenticationMethod) {
        guard canOfferUnlock else { return }
        authenticate(method, for: .unlock)
    }

    func unlockWithCamera() {
        guard canOfferUnlock, isFaceEnrolled, isAppActive() else { return }
        cancel()
        do {
            guard let template = try templates.load(), template.isValid else {
                status = .failed("人脸模板不可用，请使用系统验证")
                return
            }
            startCamera(.verification(template))
        } catch {
            status = .failed("人脸模板不可用，请使用系统验证")
        }
    }

    private func begin(timeout: Duration) -> Attempt {
        cancel()
        let deadline = now().advanced(by: timeout)
        let current = Attempt(deadline: deadline)
        attempt = current
        current.expiration = Task { @MainActor [weak self, weak current] in
            try? await ContinuousClock().sleep(until: deadline)
            guard !Task.isCancelled, let self, let current, attempt === current else { return }
            fail("验证超时，请重试")
        }
        return current
    }

    private func acceptCallback(from current: Attempt) -> Bool {
        guard attempt === current else { return false }
        guard interruptions.isEmpty, isAppActive() else {
            cancel()
            return false
        }
        guard now() < current.deadline else {
            fail("验证超时，请重试")
            return false
        }
        return true
    }

    private func fail(_ message: String) {
        cancel()
        status = .failed(message)
    }

    private func authenticate(_ method: DeviceAuthenticationMethod, for request: Request) {
        guard interruptions.isEmpty, isAppActive() else { return }
        let current = begin(timeout: .seconds(60))
        let context = makeContext()
        guard context.canEvaluate(method) else {
            fail("系统验证不可用")
            return
        }
        current.context = context
        status = .systemPrompt
        context.evaluate(method, reason: AppLocalization.string(request.reason, language: language())) { [weak self, weak current] success in
            guard let self, let current, acceptCallback(from: current) else { return }
            guard success, makeContext().canEvaluate(method) else {
                fail("系统验证未完成")
                return
            }
            cancel()
            switch request {
            case .unlock:
                finishUnlock()
            case .unlockAfterCamera:
                guard camera.isAuthorized else {
                    fail("未获得摄像头权限")
                    return
                }
                finishUnlock()
            case let .configure(enabled):
                defaults.set(enabled, forKey: Self.enabledKey)
                isEnabled = enabled
                onVisibilityChange?()
            case .enrollFace:
                startCamera(.enrollment)
            case .deleteFace:
                do {
                    try templates.remove()
                    isFaceEnrolled = false
                } catch {
                    fail("无法删除人脸模板")
                }
            }
        }
    }

    private func finishUnlock() {
        isLocked = false
        onVisibilityChange?()
    }

    private func startCamera(_ purpose: FaceChallenge.Purpose) {
        let current = begin(timeout: .seconds(25))
        var challenge = FaceChallenge(purpose: purpose)
        current.usesCamera = true
        status = .cameraPrompt(challenge.pose)
        camera.start { [weak self, weak current] frame in
            guard let self, let current, acceptCallback(from: current) else { return }
            switch frame {
            case let .failure(message):
                fail(message)
            case let .observation(observation):
                guard camera.isAuthorized else {
                    fail("未获得摄像头权限")
                    return
                }
                switch challenge.receive(observation) {
                case .waiting:
                    break
                case .next(let pose):
                    status = .cameraPrompt(pose)
                case .multipleFaces:
                    fail("请确保画面中只有一张脸")
                case .mismatch:
                    fail("人脸不匹配，请重试或使用系统验证")
                case .verified:
                    authenticate(.deviceOwner, for: .unlockAfterCamera)
                case .enrolled(let template):
                    do {
                        try templates.save(template)
                        isFaceEnrolled = true
                        cancel()
                    } catch {
                        fail("无法保存人脸模板")
                    }
                }
            }
        }
    }
}
