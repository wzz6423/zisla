import Foundation
import LocalAuthentication
import Security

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
        guard abs(pitch) <= 0.3 else { return nil }
        switch yaw {
        case -0.61 ... -0.23: self = .left
        case -0.13 ... 0.13: self = .straight
        case 0.23 ... 0.61: self = .right
        default: return nil
        }
    }
}

struct FaceTemplate: Codable, Equatable {
    static let size = 128
    let version: Int
    let poses: [FacePose: [Float]]

    init(poses: [FacePose: [Float]]) {
        version = 1
        self.poses = poses
    }

    var isValid: Bool {
        version == 1 && FacePose.allCases.allSatisfy { pose in
            guard let vector = poses[pose], let length = Self.similarity(vector, vector) else { return false }
            return abs(length - 1) < 0.005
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
    enum Purpose {
        case enrollment
        case verification(FaceTemplate)
    }

    enum Observation: Sendable {
        case noUsableFace
        case multipleFaces
        case face(FacePose, [Float])
    }

    enum Result: Equatable {
        case waiting
        case next(FacePose)
        case multipleFaces
        case mismatch
        case enrolled(FaceTemplate)
        case verified
    }

    private let purpose: Purpose
    private let sequence: [FacePose]
    private var index = 0
    private var samples: [FacePose: [Float]] = [:]
    private var precedingVector: [Float]?

    init(purpose: Purpose, rightFirst: Bool = .random()) {
        self.purpose = purpose
        sequence = rightFirst ? [.straight, .right, .straight, .left] : [.straight, .left, .straight, .right]
    }

    var pose: FacePose { sequence[index] }

    mutating func receive(_ observation: Observation) -> Result {
        switch observation {
        case .noUsableFace:
            precedingVector = nil
            return .waiting
        case .multipleFaces:
            return .multipleFaces
        case .face(let observedPose, let vector):
            return receive(pose: observedPose, vector: vector)
        }
    }

    private mutating func receive(pose observedPose: FacePose, vector: [Float]) -> Result {
        guard observedPose == pose, let normalized = FaceTemplate.normalized(vector) else {
            precedingVector = nil
            return .waiting
        }

        switch purpose {
        case .enrollment:
            if let straight = samples[.straight], (FaceTemplate.similarity(straight, normalized) ?? 0) < 0.38 {
                return .mismatch
            }
        case .verification(let template):
            guard let expected = template.poses[pose], (FaceTemplate.similarity(expected, normalized) ?? 0) >= 0.50 else {
                return .mismatch
            }
        }

        guard let precedingVector else {
            self.precedingVector = normalized
            return .waiting
        }
        guard (FaceTemplate.similarity(precedingVector, normalized) ?? 0) >= 0.65 else {
            self.precedingVector = normalized
            return .waiting
        }
        self.precedingVector = nil
        if samples[pose] == nil { samples[pose] = normalized }
        guard index + 1 < sequence.count else {
            switch purpose {
            case .enrollment: return .enrolled(FaceTemplate(poses: samples))
            case .verification: return .verified
            }
        }
        index += 1
        return .next(pose)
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

    private var nonInteractiveQuery: [String: Any] {
        let context = LAContext()
        context.interactionNotAllowed = true
        // A file-based Keychain ACL can ignore the context's interaction restriction.
        return item.merging([
            kSecUseAuthenticationContext as String: context,
            kSecUseAuthenticationUI as String: kSecUseAuthenticationUIFail,
        ]) { _, new in new }
    }

    func containsEnrollment() -> Bool {
        SecItemCopyMatching(nonInteractiveQuery as CFDictionary, nil) == errSecSuccess
    }

    func load() throws -> FaceTemplate? {
        var query = nonInteractiveQuery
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
        guard template.isValid else { throw StorageError.unavailable }
        let values = [kSecValueData as String: try JSONEncoder().encode(template)]
        // The app's existing signing modes can use the local file-based Keychain without a provisioned access group.
        let update = SecItemUpdate(nonInteractiveQuery as CFDictionary, values as CFDictionary)
        if update == errSecSuccess { return }
        guard update == errSecItemNotFound,
              SecItemAdd(item.merging(values) { _, new in new } as CFDictionary, nil) == errSecSuccess else {
            throw StorageError.unavailable
        }
    }

    func remove() throws {
        let status = SecItemDelete(nonInteractiveQuery as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw StorageError.unavailable }
    }
}
