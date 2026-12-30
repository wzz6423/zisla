import Foundation

public enum AITaskResponseDecision: String, Codable, Equatable, Sendable {
    case allow
    case deny
    case reply
}

/// Structured approval or quick-reply payload persisted locally for `zislactl` hooks.
public struct AITaskResponse: Codable, Equatable, Identifiable, Sendable {
    public static let maximumTaskIDBytes = 256
    public static let maximumMessageBytes = 4_096
    public static let maximumCount = 256
    public static let defaultWaitTimeoutSeconds = 300
    public static let maximumWaitTimeoutSeconds = 3_600

    public let id: String
    public let taskID: String
    public let provider: AIProvider
    public let decision: AITaskResponseDecision
    public let message: String?
    public let createdAt: Date

    public init(
        id: String = UUID().uuidString,
        taskID: String,
        provider: AIProvider,
        decision: AITaskResponseDecision,
        message: String? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.taskID = taskID
        self.provider = provider
        self.decision = decision
        self.message = Self.normalizedMessage(message)
        self.createdAt = createdAt
    }

    public static func normalizedMessage(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    public static func isValidTaskID(_ value: String) -> Bool {
        guard !value.isEmpty,
              value.utf8.count <= maximumTaskIDBytes,
              value == value.trimmingCharacters(in: .whitespacesAndNewlines) else {
            return false
        }
        return value.unicodeScalars.allSatisfy { scalar in
            scalar.properties.generalCategory != .control
                && !CharacterSet.newlines.contains(scalar)
                && !isBiDiOverride(scalar)
        }
    }

    public static func isValidMessage(_ value: String) -> Bool {
        guard value.utf8.count <= maximumMessageBytes,
              !value.allSatisfy(\.isWhitespace) else {
            return false
        }
        return value.unicodeScalars.allSatisfy { scalar in
            if scalar == "\n" || scalar == "\t" { return true }
            return scalar.properties.generalCategory != .control && !isBiDiOverride(scalar)
        }
    }

    public var isValid: Bool {
        guard Self.isValidTaskID(id),
              Self.isValidTaskID(taskID),
              createdAt.timeIntervalSince1970.isFinite else {
            return false
        }
        switch decision {
        case .allow, .deny:
            return message.map(Self.isValidMessage) != false
        case .reply:
            return message.map(Self.isValidMessage) == true
        }
    }

    private static func isBiDiOverride(_ scalar: Unicode.Scalar) -> Bool {
        (0x202A...0x202E).contains(scalar.value) || (0x2066...0x2069).contains(scalar.value)
    }
}
