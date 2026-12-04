import Foundation
import Security
import ZislaKit

enum FacePose: String, CaseIterable, Codable, Sendable {
    case straight
    case left
    case right

    var instruction: String {
        switch self {
        case .straight: "请直视摄像头"
        case .left: "请慢慢向左转头"
        case .right: "请慢慢向右转头"
        }
    }

    init?(yaw: Double, pitch: Double) {
        guard yaw.isFinite, pitch.isFinite, abs(pitch) <= 0.45 else { return nil }
        switch yaw {
        case -1.05 ... -0.20: self = .left
        case -0.16...0.16: self = .straight
        case 0.20...1.05: self = .right
        default: return nil
        }
    }
}

enum FaceAppearance: String, CaseIterable, Codable, Identifiable, Sendable {
    case bare, glasses, mask, glassesAndMask

    var id: Self { self }
    var usesEyeAlignment: Bool { self == .mask || self == .glassesAndMask }
    var title: String {
        switch self {
        case .bare: "不戴眼镜与口罩"
        case .glasses: "戴眼镜，不戴口罩"
        case .mask: "戴口罩，不戴眼镜"
        case .glassesAndMask: "戴眼镜与口罩"
        }
    }
}

struct FaceTemplate: Codable, Equatable {
    static let size = 128
    let version: Int
    let poses: [FacePose: [Float]]
    let appearances: [FaceAppearance: [FacePose: [Float]]]?

    init(poses: [FacePose: [Float]], appearance: FaceAppearance = .bare) {
        version = 2
        self.poses = poses
        appearances = [appearance: poses]
    }

    private init(appearances: [FaceAppearance: [FacePose: [Float]]]) {
        version = 2
        self.appearances = appearances
        poses = appearances[.bare] ?? FaceAppearance.allCases.compactMap { appearances[$0] }.first ?? [:]
    }

    var variants: [FaceAppearance: [FacePose: [Float]]] { appearances ?? [.bare: poses] }

    func adding(_ template: Self) -> Self {
        Self(appearances: variants.merging(template.variants) { _, new in new })
    }

    var isValid: Bool {
        let validVersion = version == 1 ? appearances == nil : version == 2 && appearances != nil
        return validVersion && !variants.isEmpty && variants.values.allSatisfy { poses in
            FacePose.allCases.allSatisfy { pose in
                guard let vector = poses[pose], let length = Self.similarity(vector, vector) else { return false }
                return abs(length - 1) < 0.005
            }
        }
    }

    static func similarity(_ lhs: [Float], _ rhs: [Float]) -> Float? {
        guard lhs.count == size, rhs.count == size else { return nil }
        let dot = zip(lhs, rhs).reduce(Float.zero) { $0 + $1.0 * $1.1 }
        return dot.isFinite ? dot : nil
    }

    static func normalized(_ vector: [Float]) -> [Float]? {
        guard let squaredLength = similarity(vector, vector), squaredLength > 0 else { return nil }
        let length = squaredLength.squareRoot()
        return vector.map { $0 / length }
    }
}

struct FaceChallenge {
    enum Prompt: Equatable, Sendable {
        case pose(FacePose)
        case closeEyes
        case openEyes

        var pose: FacePose {
            switch self {
            case .pose(let pose): pose
            case .closeEyes, .openEyes: .straight
            }
        }

        var instruction: String {
            switch self {
            case .pose(let pose): pose.instruction
            case .closeEyes: "轻闭双眼，听到提示音或两秒后睁开"
            case .openEyes: "请睁开双眼并直视摄像头"
            }
        }

        var spokenInstruction: String {
            switch self {
            case .pose(let pose): pose.instruction
            case .closeEyes: "请闭上双眼"
            case .openEyes: "请睁开双眼"
            }
        }
    }

    struct EyeOpenness: Sendable {
        let left: Double
        let right: Double

        var isOpen: Bool { left >= 0.14 && right >= 0.14 }

        func isClosed(relativeTo baseline: Self) -> Bool {
            left <= min(0.14, baseline.left * 0.55) && right <= min(0.14, baseline.right * 0.55)
        }

        func isReopened(relativeTo baseline: Self) -> Bool {
            isOpen && left >= baseline.left * 0.75 && right >= baseline.right * 0.75
        }
    }

    enum Purpose {
        case enrollment
        case verification(FaceTemplate)
    }

    enum Observation: Sendable {
        case noUsableFace
        case multipleFaces
        case face(FacePose, [Float], eyes: EyeOpenness? = nil, maskedVector: [Float]? = nil)
    }

    enum Result: Equatable {
        case waiting
        case next(Prompt)
        case multipleFaces
        case mismatch
        case livenessFailed
        case enrolled(FaceTemplate)
        case verified
    }

    private let purpose: Purpose
    private let appearance: FaceAppearance
    private var matchedAppearance: FaceAppearance?
    private let sequence: [Prompt]
    private let minimumClosure: Duration
    private var index = 0
    private var promptedAt: ContinuousClock.Instant
    private var lastFrameAt: ContinuousClock.Instant?
    private var samples: [FacePose: [Float]] = [:]
    private var precedingVector: [Float]?
    private var eyeBaseline: EyeOpenness?
    private var eyesClosedAt: ContinuousClock.Instant?
    private var stepProgress = 0.0

    init(purpose: Purpose, startedAt: ContinuousClock.Instant, rightFirst: Bool = .random(),
         eyesBeforeFirstTurn: Bool = .random(), minimumClosure: Duration = .milliseconds(Int.random(in: 650...1250)),
         appearance: FaceAppearance = .bare) {
        self.purpose = purpose
        self.appearance = appearance
        self.minimumClosure = minimumClosure
        promptedAt = startedAt
        let first: FacePose = rightFirst ? .right : .left
        let second: FacePose = rightFirst ? .left : .right
        var sequence: [Prompt] = [.pose(.straight), .pose(first), .pose(.straight), .pose(second)]
        sequence.insert(contentsOf: [.closeEyes, .openEyes], at: eyesBeforeFirstTurn ? 1 : 3)
        self.sequence = sequence
    }

    var prompt: Prompt { sequence[index] }
    var progress: Double { (Double(index) + stepProgress) / Double(sequence.count) }

    mutating func receive(_ observation: Observation, capturedAt: ContinuousClock.Instant, now: ContinuousClock.Instant) -> Result {
        if prompt == .closeEyes || prompt == .openEyes {
            guard promptedAt.duration(to: now) < .seconds(4) else { return .livenessFailed }
        }
        guard capturedAt > promptedAt, capturedAt <= now, capturedAt.duration(to: now) <= .milliseconds(750),
              lastFrameAt.map({ capturedAt > $0 }) ?? true else { return .waiting }
        if let lastFrameAt, lastFrameAt.duration(to: capturedAt) > .milliseconds(500) {
            if discardEvidence() == .livenessFailed { return .livenessFailed }
        }
        lastFrameAt = capturedAt
        switch observation {
        case .noUsableFace:
            return discardEvidence()
        case .multipleFaces:
            return .multipleFaces
        case .face(let observedPose, let vector, let eyes, let maskedVector):
            return receive(pose: observedPose, vector: vector, maskedVector: maskedVector, eyes: eyes, capturedAt: capturedAt, now: now)
        }
    }

    private mutating func receive(pose observedPose: FacePose, vector: [Float], maskedVector: [Float]?, eyes: EyeOpenness?,
                                  capturedAt: ContinuousClock.Instant, now: ContinuousClock.Instant) -> Result {
        let pose = prompt.pose
        guard observedPose == pose else { return discardEvidence() }
        let selectedVector: [Float]
        switch purpose {
        case .enrollment:
            selectedVector = appearance.usesEyeAlignment ? maskedVector ?? [] : vector
        case .verification(let template):
            // Commit to one enrolled appearance for the whole challenge, rather than mixing identities between poses.
            let candidates = matchedAppearance.map { [$0] } ?? FaceAppearance.allCases
            guard let match = candidates.compactMap({ appearance -> (FaceAppearance, [Float], Float)? in
                let observed = appearance.usesEyeAlignment ? maskedVector ?? [] : vector
                guard let normalized = FaceTemplate.normalized(observed), let expected = template.variants[appearance]?[pose],
                      let similarity = FaceTemplate.similarity(expected, normalized), similarity >= 0.50 else { return nil }
                return (appearance, normalized, similarity)
            }).max(by: { $0.2 < $1.2 }) else { return .mismatch }
            matchedAppearance = match.0
            selectedVector = match.1
        }
        guard let normalized = FaceTemplate.normalized(selectedVector) else { return discardEvidence() }
        if case .enrollment = purpose, let straight = samples[.straight],
           (FaceTemplate.similarity(straight, normalized) ?? 0) < 0.38 { return .mismatch }

        switch prompt {
        case .pose:
            let needsBaseline = sequence.dropFirst(index + 1).first == .closeEyes
            if needsBaseline, eyes?.isOpen != true { return discardEvidence() }
            guard hasStableFace(normalized) else { return .waiting }
            if samples[pose] == nil { samples[pose] = normalized }
            if needsBaseline { eyeBaseline = eyes }
            return advance(now: now)
        case .closeEyes, .openEyes:
            guard let eyes, let eyeBaseline, let straight = samples[.straight] else { return discardEvidence() }
            guard (FaceTemplate.similarity(straight, normalized) ?? 0) >= 0.65 else { return .mismatch }
            if prompt == .closeEyes {
                guard eyes.isClosed(relativeTo: eyeBaseline) else { return discardEvidence() }
                if let eyesClosedAt {
                    stepProgress = eyesClosedAt.duration(to: capturedAt) / minimumClosure
                    guard eyesClosedAt.duration(to: capturedAt) >= minimumClosure else { return .waiting }
                    return advance(now: now)
                }
                eyesClosedAt = capturedAt
                return .waiting
            }
            guard eyes.isReopened(relativeTo: eyeBaseline) else {
                precedingVector = nil
                stepProgress = 0
                return .waiting
            }
            guard hasStableFace(normalized) else { return .waiting }
            return advance(now: now)
        }
    }

    private mutating func discardEvidence() -> Result {
        self.precedingVector = nil
        eyesClosedAt = nil
        stepProgress = 0
        return prompt == .openEyes ? .livenessFailed : .waiting
    }

    private mutating func hasStableFace(_ vector: [Float]) -> Bool {
        let previous = precedingVector
        precedingVector = vector
        stepProgress = 0.5
        return previous.flatMap { FaceTemplate.similarity($0, vector) }.map { $0 >= 0.65 } ?? false
    }

    private mutating func advance(now: ContinuousClock.Instant) -> Result {
        stepProgress = 1
        guard index + 1 < sequence.count else {
            switch purpose {
            case .enrollment: return .enrolled(FaceTemplate(poses: samples, appearance: appearance))
            case .verification: return .verified
            }
        }
        index += 1
        stepProgress = 0
        promptedAt = now
        precedingVector = nil
        eyesClosedAt = nil
        return .next(prompt)
    }
}

@MainActor
protocol DeviceFaceTemplateStore {
    func containsEnrollment() -> Bool
    func load() throws -> FaceTemplate?
    func save(_ template: FaceTemplate) throws
    func remove() throws
}

@MainActor
struct KeychainFaceTemplateStore: DeviceFaceTemplateStore {
    private enum StorageError: Error { case unavailable }

    private var item: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: (Bundle.main.bundleIdentifier ?? "dev.wzz.zisla") + ".face-template",
            kSecAttrAccount as String: "local",
        ]
    }

    private var nonInteractiveQuery: [String: Any]? {
        KeychainQueryInteraction.disallow().map { item.merging($0) { _, attribute in attribute } }
    }

    func containsEnrollment() -> Bool {
        guard let query = nonInteractiveQuery else { return false }
        return SecItemCopyMatching(query as CFDictionary, nil) == errSecSuccess
    }

    func load() throws -> FaceTemplate? {
        guard var query = nonInteractiveQuery else { throw StorageError.unavailable }
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data,
              let template = try? JSONDecoder().decode(FaceTemplate.self, from: data),
              template.isValid else { throw StorageError.unavailable }
        return template
    }

    func save(_ template: FaceTemplate) throws {
        guard template.isValid, let query = nonInteractiveQuery else { throw StorageError.unavailable }
        let values = [kSecValueData as String: try JSONEncoder().encode(template)]
        // The app's existing signing modes can use the local file-based Keychain without a provisioned access group.
        let update = SecItemUpdate(query as CFDictionary, values as CFDictionary)
        if update == errSecSuccess { return }
        guard update == errSecItemNotFound,
              SecItemAdd(item.merging(values) { _, new in new } as CFDictionary, nil) == errSecSuccess else {
            throw StorageError.unavailable
        }
    }

    func remove() throws {
        guard let query = nonInteractiveQuery else { throw StorageError.unavailable }
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw StorageError.unavailable }
    }
}
