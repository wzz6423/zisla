import Foundation

struct GlidePredictionRecord: Codable, Equatable, Sendable {
    var command: String
    var bundleID: String
    var previousCommand: String?
    var count: Int
    var lastUsedAt: TimeInterval
}

struct GlidePredictionHistory: Codable, Equatable, Sendable {
    static let maxRecords = 40
    static let maxCommandLength = 80
    private static let sensitiveTerms: [String] = [
        "password", "passcode", "secret", "token", "api key", "credit card",
        "密码", "口令", "验证码", "银行卡",
    ]

    var records: [GlidePredictionRecord] = []

    static func isRecordable(command: String, bundleID: String) -> Bool {
        let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2,
              trimmed.count <= maxCommandLength,
              trimmed.rangeOfCharacter(from: .controlCharacters.union(.newlines)) == nil,
              GlideFastCommand.control(trimmed) == nil else {
            return false
        }
        if !bundleID.isEmpty,
           GlideInput.requiresReview(bundleIdentifier: bundleID)
            || bundleID.lowercased() == "com.apple.keychainaccess" {
            return false
        }
        let lowered = trimmed.lowercased()
        if sensitiveTerms.contains(where: { lowered.contains($0) }) {
            return false
        }
        return true
    }

    mutating func record(
        command: String,
        bundleID: String,
        previousCommand: String?,
        now: TimeInterval = Date().timeIntervalSince1970
    ) {
        let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedBundle = bundleID.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard Self.isRecordable(command: trimmed, bundleID: normalizedBundle) else { return }
        let normalizedPrevious = previousCommand?.trimmingCharacters(in: .whitespacesAndNewlines)
        let validPrevious = normalizedPrevious.flatMap { $0.isEmpty ? nil : $0 }

        if let index = records.firstIndex(where: {
            $0.bundleID == normalizedBundle
                && $0.command.caseInsensitiveCompare(trimmed) == .orderedSame
                && ($0.previousCommand?.caseInsensitiveCompare(validPrevious ?? "") ?? .orderedSame) == .orderedSame
                && ($0.previousCommand == nil) == (validPrevious == nil)
        }) {
            records[index].command = trimmed
            records[index].count += 1
            records[index].lastUsedAt = now
        } else {
            records.append(GlidePredictionRecord(
                command: trimmed,
                bundleID: normalizedBundle,
                previousCommand: validPrevious,
                count: 1,
                lastUsedAt: now
            ))
        }

        if records.count > Self.maxRecords {
            records.sort { lhs, rhs in
                if lhs.lastUsedAt != rhs.lastUsedAt { return lhs.lastUsedAt > rhs.lastUsedAt }
                return lhs.count > rhs.count
            }
            records = Array(records.prefix(Self.maxRecords))
        }
    }

    func recentCommands(for bundleID: String, limit: Int = 3) -> [String] {
        guard limit > 0 else { return [] }
        let normalizedBundle = bundleID.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let ordered = records
            .filter { $0.bundleID == normalizedBundle }
            .sorted { $0.lastUsedAt > $1.lastUsedAt }
        var seen = Set<String>()
        var result: [String] = []
        for entry in ordered where seen.insert(entry.command.lowercased()).inserted {
            result.append(entry.command)
            if result.count >= limit { break }
        }
        return result
    }

    static func load(from defaults: UserDefaults, key: String) -> Self {
        guard let data = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode(Self.self, from: data) else {
            return Self()
        }
        return decoded
    }

    func save(to defaults: UserDefaults, key: String) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        defaults.set(data, forKey: key)
    }
}

enum GlideActionPredictor {
    static func predict(
        draft: String,
        bundleID: String,
        lastCompletedCommand: String?,
        history: GlidePredictionHistory,
        modelPrediction: String?
    ) -> String? {
        let query = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedBundle = bundleID.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let normalizedLast = lastCompletedCommand?.trimmingCharacters(in: .whitespacesAndNewlines)
        let sanitizedModel = modelPrediction.flatMap {
            GlideInferenceRequest.parsePrediction($0, lastCompletedCommand: normalizedLast)
        }

        if !query.isEmpty {
            let loweredQuery = query.lowercased()
            var candidates: [(command: String, score: Int, lastUsedAt: TimeInterval)] = history.records.compactMap { record in
                let loweredCommand = record.command.lowercased()
                guard loweredCommand.hasPrefix(loweredQuery), record.command.count > query.count else { return nil }
                var score = min(record.count, 20) * 4
                if !normalizedBundle.isEmpty, record.bundleID == normalizedBundle { score += 100 }
                if let normalizedLast, !normalizedLast.isEmpty,
                   record.previousCommand?.caseInsensitiveCompare(normalizedLast) == .orderedSame {
                    score += 60
                }
                return (record.command, score, record.lastUsedAt)
            }
            if let sanitizedModel,
               sanitizedModel.lowercased().hasPrefix(loweredQuery),
               sanitizedModel.count > query.count {
                candidates.append((sanitizedModel, 90, 0))
            }
            return candidates.max { lhs, rhs in
                if lhs.score != rhs.score { return lhs.score < rhs.score }
                return lhs.lastUsedAt < rhs.lastUsedAt
            }?.command
        }

        if let normalizedLast, !normalizedLast.isEmpty, !normalizedBundle.isEmpty {
            let transition = history.records
                .filter { record in
                    record.bundleID == normalizedBundle
                        && record.previousCommand?.caseInsensitiveCompare(normalizedLast) == .orderedSame
                        && record.command.caseInsensitiveCompare(normalizedLast) != .orderedSame
                }
                .max { lhs, rhs in
                    if lhs.count != rhs.count { return lhs.count < rhs.count }
                    return lhs.lastUsedAt < rhs.lastUsedAt
                }
            if let transition { return transition.command }
        }

        if let sanitizedModel { return sanitizedModel }

        guard !normalizedBundle.isEmpty else { return nil }
        let sameApp = history.records.filter { $0.bundleID == normalizedBundle }
        let preferred = sameApp.filter { record in
            guard let normalizedLast, !normalizedLast.isEmpty else { return true }
            return record.command.caseInsensitiveCompare(normalizedLast) != .orderedSame
        }
        return (preferred.isEmpty ? sameApp : preferred).max { lhs, rhs in
            if lhs.count != rhs.count { return lhs.count < rhs.count }
            return lhs.lastUsedAt < rhs.lastUsedAt
        }?.command
    }
}
