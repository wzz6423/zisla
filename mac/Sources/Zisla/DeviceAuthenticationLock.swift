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
        case cameraPrompt(FaceChallenge.Prompt)
        case failed(String)
    }

    private enum Request {
        case unlock
        case unlockAfterCamera
        case disable
        case enrollFace
        case deleteFace
        case application(requiresCamera: Bool, completion: @MainActor @Sendable () -> Void)

        var reason: String {
            switch self {
            case .unlock, .unlockAfterCamera: "解锁 Zisla 内容"
            case .disable: "更改 Zisla 内容锁设置"
            case .enrollFace: "登记本机人脸"
            case .deleteFace: "删除本机人脸"
            case .application: "解锁应用"
            }
        }
    }

    private final class Attempt {
        let deadline: ContinuousClock.Instant
        var context: (any DeviceAuthenticationContext)?
        var verifiedRequest: (DeviceAuthenticationMethod, Request)?
        var cameraPurpose: FaceChallenge.Purpose?
        var cameraCompletion: (@MainActor @Sendable () -> Void)?
        var usesCamera = false
        var expiration: Task<Void, Never>?

        init(deadline: ContinuousClock.Instant) {
            self.deadline = deadline
        }
    }

    static let enabledKey = "zisla-device-authentication-lock-v1"
    static let voiceGuidanceKey = "zisla-face-voice-guidance-v1"

    @Published private(set) var isEnabled: Bool
    @Published private(set) var isLocked: Bool
    @Published private(set) var isFaceEnrolled: Bool
    @Published private(set) var status: Status = .idle
    @Published private(set) var cameraProgress: Double = 0
    @Published private(set) var observedPose: FacePose?
    @Published var enrollmentAppearance: FaceAppearance = .bare
    @Published private(set) var enrolledAppearances: Set<FaceAppearance> = []
    @Published var voiceGuidanceEnabled: Bool {
        didSet {
            defaults.set(voiceGuidanceEnabled, forKey: Self.voiceGuidanceKey)
            if voiceGuidanceEnabled, case let .cameraPrompt(prompt) = status {
                announce(prompt)
            } else {
                guidance.stop()
            }
        }
    }
    var onVisibilityChange: (() -> Void)?
    var onFaceEnrollmentChange: (() -> Void)?
    var hasDependentFaceLocks: () -> Bool = { false }

    private let defaults: UserDefaults
    private let camera: any DeviceFaceCamera
    private let templates: any DeviceFaceTemplateStore
    private let makeContext: () -> any DeviceAuthenticationContext
    private let isAppActive: () -> Bool
    private let isScreenLocked: () -> Bool
    private let notificationsMuted: () -> Bool
    private let playOpenEyesCue: () -> Void
    private let language: () -> AppLanguage
    private let now: () -> ContinuousClock.Instant
    private let guidance: any DeviceFaceGuidance
    private var interruptions: Set<Interruption> = []
    private var attempt: Attempt?

    init(
        defaults: UserDefaults = .standard,
        camera: any DeviceFaceCamera = LocalDeviceFaceCamera(),
        templates: any DeviceFaceTemplateStore = KeychainFaceTemplateStore(),
        makeContext: @escaping () -> any DeviceAuthenticationContext = { LocalDeviceAuthenticationContext() },
        isAppActive: @escaping () -> Bool,
        isScreenLocked: @escaping () -> Bool,
        notificationsMuted: @escaping () -> Bool,
        playOpenEyesCue: @escaping () -> Void,
        language: @escaping () -> AppLanguage,
        now: @escaping () -> ContinuousClock.Instant = { ContinuousClock.now },
        guidance: any DeviceFaceGuidance = LocalDeviceFaceGuidance()
    ) {
        self.defaults = defaults
        self.camera = camera
        self.templates = templates
        self.makeContext = makeContext
        self.isAppActive = isAppActive
        self.isScreenLocked = isScreenLocked
        self.notificationsMuted = notificationsMuted
        self.playOpenEyesCue = playOpenEyesCue
        self.language = language
        self.now = now
        self.guidance = guidance
        voiceGuidanceEnabled = defaults.bool(forKey: Self.voiceGuidanceKey)
        let enabled = defaults.bool(forKey: Self.enabledKey)
        isEnabled = enabled
        isLocked = enabled
        isFaceEnrolled = templates.containsEnrollment()
        if isFaceEnrolled, let template = try? templates.load() { enrolledAppearances = Set(template.variants.keys) }
    }

    var showsSettings: Bool { isEnabled || isFaceEnrolled }
    var canOfferUnlock: Bool { isLocked && isSessionAvailable }
    var isTouchIDAvailable: Bool { makeContext().canEvaluate(.touchID) }
    var hasFaceEnrollment: Bool { templates.containsEnrollment() }
    var isBusy: Bool { attempt != nil }
    var cameraPreviewSession: AVCaptureSession? { camera.previewSession }

    func refreshFaceEnrollment() {
        isFaceEnrolled = templates.containsEnrollment()
        enrolledAppearances = (try? templates.load()).map { Set($0.variants.keys) } ?? []
    }

    private var isSessionAvailable: Bool { interruptions.isEmpty && !isScreenLocked() }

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
        cameraProgress = 0
        observedPose = nil
        guidance.stop()
        status = .idle
    }

    func deactivate() {
        // The macOS authentication dialog may take focus from Zisla.
        if attempt?.usesCamera == true { cancel() }
    }

    func setEnabled(_ enabled: Bool) {
        guard !isLocked, enabled != isEnabled else { return }
        if !enabled {
            authenticate(.deviceOwner, for: .disable)
            return
        }
        guard isSessionAvailable, isAppActive() else { return }
        guard makeContext().canEvaluate(.deviceOwner) else {
            fail("系统验证不可用")
            return
        }
        cancel()
        updateEnabled(true)
    }

    func enrollFace() {
        guard !isLocked else { return }
        authenticate(.deviceOwner, for: .enrollFace)
    }

    func deleteFace() {
        guard !isLocked, isFaceEnrolled else { return }
        guard !hasDependentFaceLocks() else {
            fail("请先更改应用锁的人脸验证方式")
            return
        }
        authenticate(.deviceOwner, for: .deleteFace)
    }

    func authenticateApplication(using method: ApplicationLockMethod, completion: @escaping @MainActor @Sendable () -> Void) {
        switch method {
        case .system: authenticate(.deviceOwner, for: .application(requiresCamera: false, completion: completion))
        case .touchID: authenticate(.touchID, for: .application(requiresCamera: false, completion: completion))
        case .face:
            guard isSessionAvailable, isAppActive(), templates.containsEnrollment() else {
                fail("人脸模板不可用")
                return
            }
            do {
                guard let template = try templates.load(), template.isValid else {
                    fail("人脸模板不可用")
                    return
                }
                authorizeCamera(.verification(template), completion: completion)
            } catch {
                fail("人脸模板不可用")
            }
        }
    }

    func reportUnavailableMethod() { fail("系统验证不可用") }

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
            authorizeCamera(.verification(template))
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
        guard isSessionAvailable else {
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
        guard isSessionAvailable, isAppActive() else { return }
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
            guard success else {
                fail("系统验证未完成")
                return
            }
            current.verifiedRequest = (method, request)
            completePendingSystemAuthentication()
        }
    }

    func completePendingSystemAuthentication() {
        if let current = attempt, let purpose = current.cameraPurpose, isAppActive(),
           acceptCallback(from: current) {
            guard camera.isAuthorized else {
                fail("未获得摄像头权限")
                return
            }
            startCamera(purpose, completion: current.cameraCompletion)
            return
        }
        guard isAppActive(), let current = attempt, let (method, request) = current.verifiedRequest,
              acceptCallback(from: current) else { return }
        guard makeContext().canEvaluate(method) else {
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
        case .disable:
            updateEnabled(false)
        case .enrollFace:
            authorizeCamera(.enrollment)
        case .deleteFace:
            guard !hasDependentFaceLocks() else {
                fail("请先更改应用锁的人脸验证方式")
                return
            }
            do {
                try templates.remove()
                isFaceEnrolled = false
                enrolledAppearances = []
                onFaceEnrollmentChange?()
            } catch {
                fail("无法删除人脸模板")
            }
        case .application(let requiresCamera, let completion):
            guard !requiresCamera || camera.isAuthorized else {
                fail("未获得摄像头权限")
                return
            }
            completion()
        }
    }

    private func updateEnabled(_ enabled: Bool) {
        defaults.set(enabled, forKey: Self.enabledKey)
        isEnabled = enabled
        onVisibilityChange?()
    }

    private func finishUnlock() {
        isLocked = false
        onVisibilityChange?()
    }

    private func authorizeCamera(_ purpose: FaceChallenge.Purpose, completion: (@MainActor @Sendable () -> Void)? = nil) {
        let current = begin(timeout: .seconds(60))
        status = .systemPrompt
        camera.requestAuthorization { [weak self, weak current] granted in
            guard let self, let current, acceptCallback(from: current) else { return }
            guard granted else {
                fail("未获得摄像头权限")
                return
            }
            current.cameraPurpose = purpose
            current.cameraCompletion = completion
            completePendingSystemAuthentication()
        }
    }

    private func startCamera(_ purpose: FaceChallenge.Purpose, completion: (@MainActor @Sendable () -> Void)? = nil) {
        let timeout: Duration = if case .enrollment = purpose { .seconds(60) } else { .seconds(25) }
        let current = begin(timeout: timeout)
        let appearance = enrollmentAppearance
        var challenge = FaceChallenge(purpose: purpose, startedAt: now(), appearance: appearance)
        current.usesCamera = true
        status = .cameraPrompt(challenge.prompt)
        announce(challenge.prompt)
        camera.start { [weak self, weak current] frame in
            guard let self, let current, acceptCallback(from: current) else { return }
            guard isAppActive() else {
                cancel()
                return
            }
            switch frame {
            case let .failure(message):
                fail(message)
            case let .observation(observation, capturedAt):
                guard camera.isAuthorized else {
                    fail("未获得摄像头权限")
                    return
                }
                if case let .face(pose, _, _, _) = observation { observedPose = pose } else { observedPose = nil }
                let result = challenge.receive(observation, capturedAt: capturedAt, now: now())
                cameraProgress = challenge.progress
                switch result {
                case .waiting:
                    break
                case .next(let prompt):
                    status = .cameraPrompt(prompt)
                    announce(prompt)
                    if prompt == .openEyes, !notificationsMuted() { playOpenEyesCue() }
                case .multipleFaces:
                    fail("请确保画面中只有一张脸")
                case .mismatch:
                    fail(completion == nil ? "人脸不匹配，请重试或使用系统验证" : "人脸不匹配，请重试")
                case .livenessFailed:
                    fail(completion == nil ? "未完成活体校验，请重试或使用系统验证" : "未完成活体校验，请重试")
                case .verified:
                    if let completion {
                        authenticate(.deviceOwner, for: .application(requiresCamera: true, completion: completion))
                    } else {
                        authenticate(.deviceOwner, for: .unlockAfterCamera)
                    }
                case .enrolled(let template):
                    do {
                        let combined = try templates.load().map { $0.adding(template) } ?? template
                        try templates.save(combined)
                        enrolledAppearances = Set(combined.variants.keys)
                        isFaceEnrolled = true
                        onFaceEnrollmentChange?()
                        cancel()
                    } catch {
                        fail("无法保存人脸模板")
                    }
                }
            }
        }
    }

    private func announce(_ prompt: FaceChallenge.Prompt) {
        guard voiceGuidanceEnabled, !notificationsMuted() else {
            guidance.stop()
            return
        }
        guidance.speak(AppLocalization.string(prompt.spokenInstruction, language: language()), language: language().locale.identifier)
    }

}

@MainActor
protocol DeviceFaceGuidance {
    func speak(_ instruction: String, language: String)
    func stop()
}

@MainActor
final class LocalDeviceFaceGuidance: DeviceFaceGuidance {
    private let synthesizer = AVSpeechSynthesizer()

    func speak(_ instruction: String, language: String) {
        synthesizer.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: instruction)
        utterance.voice = AVSpeechSynthesisVoice(language: language)
        synthesizer.speak(utterance)
    }

    func stop() { synthesizer.stopSpeaking(at: .immediate) }
}
