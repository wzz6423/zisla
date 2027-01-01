import Darwin
import Foundation
import ZislaCore

public enum IMCredentialImportSource: String, Equatable, Sendable {
    case clipboard
    case environment
    case file
}

public struct IMImportedCredentials: Equatable, Sendable {
    public let source: IMCredentialImportSource
    public let slackToken: String?
    public let slackChannelIDs: [String]
    public let feishuWebhookURL: String?
    public let feishuAppID: String?
    public let feishuAppSecret: String?
    public let feishuChatIDs: [String]
    public let feishuRegion: IMFeishuRegion?

    public init(
        source: IMCredentialImportSource,
        slackToken: String? = nil,
        slackChannelIDs: [String] = [],
        feishuWebhookURL: String? = nil,
        feishuAppID: String? = nil,
        feishuAppSecret: String? = nil,
        feishuChatIDs: [String] = [],
        feishuRegion: IMFeishuRegion? = nil
    ) {
        self.source = source
        self.slackToken = slackToken
        self.slackChannelIDs = slackChannelIDs
        self.feishuWebhookURL = feishuWebhookURL
        self.feishuAppID = feishuAppID
        self.feishuAppSecret = feishuAppSecret
        self.feishuChatIDs = feishuChatIDs
        self.feishuRegion = feishuRegion
    }

    public var isEmpty: Bool {
        slackToken == nil
            && feishuWebhookURL == nil
            && (feishuAppID == nil || feishuAppSecret == nil)
    }
}

public enum IMCredentialAutoImporter {
    public static let maxInputBytes = 256 * 1024

    public static func parseEnvironment(
        _ environment: [String: String],
        for platform: IMPlatform
    ) -> IMImportedCredentials? {
        var map: [String: String] = [:]
        for (key, value) in environment {
            let normalizedKey = normalizeKey(key)
            guard !normalizedKey.isEmpty else { continue }
            map[normalizedKey] = value
        }
        return buildCredentials(from: map, for: platform, source: .environment)
    }

    public static func parseText(
        _ rawText: String,
        for platform: IMPlatform,
        source: IMCredentialImportSource
    ) -> IMImportedCredentials? {
        guard rawText.utf8.count <= maxInputBytes else { return nil }
        let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if trimmed.hasPrefix("{"), let jsonMap = parseJSONMap(trimmed),
           let parsed = buildCredentials(from: jsonMap, for: platform, source: source) {
            return parsed
        }

        let kvMap = parseKeyValueMap(trimmed)
        if let parsed = buildCredentials(from: kvMap, for: platform, source: source) {
            return parsed
        }

        return parseUnstructuredText(trimmed, for: platform, source: source)
    }

    public static func parseFile(at url: URL, for platform: IMPlatform) -> IMImportedCredentials? {
        guard url.isFileURL else { return nil }
        var status = stat()
        // Reject symlinks and non-regular files before reading to keep file import bounded and safe.
        guard lstat(url.path, &status) == 0,
              (status.st_mode & S_IFMT) == S_IFREG,
              status.st_size > 0,
              status.st_size <= maxInputBytes,
              let data = try? Data(contentsOf: url),
              data.count <= maxInputBytes,
              let text = String(data: data, encoding: .utf8)
        else { return nil }
        return parseText(text, for: platform, source: .file)
    }

    public static func isValidSlackToken(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 12,
              trimmed.count <= 512,
              trimmed.hasPrefix("xoxb-") || trimmed.hasPrefix("xoxp-")
        else { return false }
        return !containsWhitespaceOrControl(trimmed)
    }

    public static func isValidFeishuCredentialToken(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 4, trimmed.count <= 256 else { return false }
        return !containsWhitespaceOrControl(trimmed)
    }

    private static func buildCredentials(
        from map: [String: String],
        for platform: IMPlatform,
        source: IMCredentialImportSource
    ) -> IMImportedCredentials? {
        switch platform {
        case .messages:
            return nil
        case .slack:
            let tokenKeys = [
                "SLACK_BOT_TOKEN",
                "SLACK_USER_TOKEN",
                "SLACK_TOKEN",
                "BOT_TOKEN",
                "USER_TOKEN",
                "TOKEN",
            ]
            guard let rawToken = firstValue(forKeys: tokenKeys, in: map) else { return nil }
            let trimmedToken = rawToken.trimmingCharacters(in: .whitespacesAndNewlines)
            guard isValidSlackToken(trimmedToken) else { return nil }
            let channels = parseIdentifiers(
                firstValue(forKeys: ["SLACK_CHANNEL_IDS", "SLACK_CHANNELS", "SLACK_CHANNEL_ID", "CHANNEL_IDS", "CHANNELS"], in: map)
            )
            return IMImportedCredentials(
                source: source,
                slackToken: trimmedToken,
                slackChannelIDs: channels
            )
        case .feishu:
            let webhookKeys = [
                "FEISHU_WEBHOOK_URL",
                "LARK_WEBHOOK_URL",
                "FEISHU_WEBHOOK",
                "LARK_WEBHOOK",
                "WEBHOOK_URL",
                "WEBHOOK",
            ]
            var validWebhook: String?
            var detectedRegion: IMFeishuRegion?
            for key in webhookKeys {
                guard let candidate = map[key]?.trimmingCharacters(in: .whitespacesAndNewlines),
                      let validated = FeishuIMAdapter.validateWebhookURL(candidate)
                else { continue }
                validWebhook = validated.absoluteString
                detectedRegion = FeishuIMAdapter.detectedRegion(forWebhookURL: validated.absoluteString)
                break
            }

            let appIDMatch = firstKeyedValue(
                forKeys: ["FEISHU_APP_ID", "LARK_APP_ID", "APP_ID"],
                in: map
            )
            let appSecretMatch = firstKeyedValue(
                forKeys: ["FEISHU_APP_SECRET", "LARK_APP_SECRET", "APP_SECRET"],
                in: map
            )

            var validAppID: String?
            var validAppSecret: String?
            if let appIDMatch, let appSecretMatch {
                let trimmedID = appIDMatch.value.trimmingCharacters(in: .whitespacesAndNewlines)
                let trimmedSecret = appSecretMatch.value.trimmingCharacters(in: .whitespacesAndNewlines)
                if isValidFeishuCredentialToken(trimmedID), isValidFeishuCredentialToken(trimmedSecret) {
                    validAppID = trimmedID
                    validAppSecret = trimmedSecret
                    if detectedRegion == nil,
                       appIDMatch.key.hasPrefix("LARK_") || appSecretMatch.key.hasPrefix("LARK_") {
                        detectedRegion = .lark
                    }
                }
            }

            if detectedRegion == nil,
               let regionRaw = firstValue(forKeys: ["FEISHU_REGION", "LARK_REGION", "REGION"], in: map)?
                   .trimmingCharacters(in: .whitespacesAndNewlines)
                   .lowercased() {
                if regionRaw == "lark" || regionRaw.contains("lark") {
                    detectedRegion = .lark
                } else if regionRaw == "feishu" || regionRaw.contains("feishu") {
                    detectedRegion = .feishu
                }
            }

            guard validWebhook != nil || (validAppID != nil && validAppSecret != nil) else {
                return nil
            }
            let chatIDs = parseIdentifiers(
                firstValue(forKeys: ["FEISHU_CHAT_IDS", "LARK_CHAT_IDS", "FEISHU_CHAT_ID", "LARK_CHAT_ID", "CHAT_IDS"], in: map)
            )
            return IMImportedCredentials(
                source: source,
                feishuWebhookURL: validWebhook,
                feishuAppID: validAppID,
                feishuAppSecret: validAppSecret,
                feishuChatIDs: chatIDs,
                feishuRegion: detectedRegion
            )
        }
    }

    private static func parseJSONMap(_ text: String) -> [String: String]? {
        guard let data = text.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        var map: [String: String] = [:]
        flattenJSON(object, prefix: nil, depth: 0, into: &map)
        return map
    }

    private static func flattenJSON(
        _ dictionary: [String: Any],
        prefix: String?,
        depth: Int,
        into map: inout [String: String]
    ) {
        guard depth <= 3 else { return }
        for (rawKey, rawValue) in dictionary {
            let key = normalizeKey(rawKey)
            guard !key.isEmpty else { continue }
            let combinedKey = prefix.map { "\($0)_\(key)" } ?? key
            if let stringValue = rawValue as? String {
                map[combinedKey] = stringValue
                if map[key] == nil {
                    map[key] = stringValue
                }
            } else if let arrayValue = rawValue as? [String] {
                let joined = arrayValue.joined(separator: ",")
                map[combinedKey] = joined
                if map[key] == nil {
                    map[key] = joined
                }
            } else if let nested = rawValue as? [String: Any] {
                flattenJSON(nested, prefix: combinedKey, depth: depth + 1, into: &map)
            }
        }
    }

    private static func parseKeyValueMap(_ text: String) -> [String: String] {
        var map: [String: String] = [:]
        for rawLine in text.split(whereSeparator: \.isNewline) {
            var line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty, !line.hasPrefix("#") else { continue }
            if line.hasPrefix("export ") {
                line = String(line.dropFirst("export ".count)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let separatorIndex: String.Index?
            if let eqIndex = line.firstIndex(of: "=") {
                separatorIndex = eqIndex
            } else if let colonIndex = line.firstIndex(of: ":"), !line.contains("://") || colonIndex < line.range(of: "://")!.lowerBound {
                separatorIndex = colonIndex
            } else {
                separatorIndex = nil
            }
            guard let separatorIndex else { continue }
            let rawKey = String(line[..<separatorIndex])
            let rawValue = String(line[line.index(after: separatorIndex)...])
            let normalizedKey = normalizeKey(rawKey)
            guard !normalizedKey.isEmpty else { continue }
            let cleanedValue = stripWrappingQuotes(rawValue.trimmingCharacters(in: .whitespacesAndNewlines))
            guard !cleanedValue.isEmpty else { continue }
            map[normalizedKey] = cleanedValue
        }
        return map
    }

    private static func parseUnstructuredText(
        _ text: String,
        for platform: IMPlatform,
        source: IMCredentialImportSource
    ) -> IMImportedCredentials? {
        let tokens = text
            .components(separatedBy: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"'`,;()<>[]{}")))
            .filter { !$0.isEmpty }

        switch platform {
        case .messages:
            return nil
        case .slack:
            guard let token = tokens.first(where: { isValidSlackToken($0) }) else { return nil }
            return IMImportedCredentials(source: source, slackToken: token)
        case .feishu:
            var validWebhook: String?
            var detectedRegion: IMFeishuRegion?
            for token in tokens {
                if let url = FeishuIMAdapter.validateWebhookURL(token) {
                    validWebhook = url.absoluteString
                    detectedRegion = FeishuIMAdapter.detectedRegion(forWebhookURL: url.absoluteString)
                    break
                }
            }

            var validAppID: String?
            var validAppSecret: String?
            let lines = text
                .split(whereSeparator: \.isNewline)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            if let appIDToken = tokens.first(where: { isFeishuAppIDToken($0) }) {
                let candidateSecret = lines.first { line in
                    line != appIDToken
                        && line != validWebhook
                        && !isFeishuAppIDToken(line)
                        && isLikelyFeishuAppSecretLine(line)
                }
                if let candidateSecret {
                    validAppID = appIDToken
                    validAppSecret = candidateSecret
                }
            }

            guard validWebhook != nil || (validAppID != nil && validAppSecret != nil) else {
                return nil
            }
            return IMImportedCredentials(
                source: source,
                feishuWebhookURL: validWebhook,
                feishuAppID: validAppID,
                feishuAppSecret: validAppSecret,
                feishuRegion: detectedRegion
            )
        }
    }

    private static func isFeishuAppIDToken(_ token: String) -> Bool {
        guard token.hasPrefix("cli_"),
              token.count >= 12,
              token.count <= 64,
              !containsWhitespaceOrControl(token)
        else { return false }
        return token.unicodeScalars.allSatisfy { scalar in
            CharacterSet.alphanumerics.contains(scalar) || scalar == "_" || scalar == "-"
        }
    }

    private static func isLikelyFeishuAppSecretLine(_ line: String) -> Bool {
        guard line.count >= 16,
              line.count <= 128,
              !containsWhitespaceOrControl(line),
              !line.contains("://")
        else { return false }
        return line.unicodeScalars.allSatisfy { scalar in
            CharacterSet.alphanumerics.contains(scalar) || scalar == "_" || scalar == "-"
        }
    }

    private static func firstValue(forKeys keys: [String], in map: [String: String]) -> String? {
        firstKeyedValue(forKeys: keys, in: map)?.value
    }

    private static func firstKeyedValue(forKeys keys: [String], in map: [String: String]) -> (key: String, value: String)? {
        for key in keys {
            if let value = map[key]?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty {
                return (key, value)
            }
        }
        return nil
    }

    private static func parseIdentifiers(_ raw: String?) -> [String] {
        guard let raw else { return [] }
        let parts = raw
            .split { $0 == "," || $0.isWhitespace || $0 == ";" || $0 == "\n" }
            .map(String.init)
        return FeatureSettings.normalizedIMIdentifiers(parts)
    }

    private static func normalizeKey(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        var output = ""
        output.reserveCapacity(trimmed.count + 4)
        var previousWasLowercase = false
        for character in trimmed {
            if character == "-" || character == " " || character == "." || character == "/" {
                if !output.isEmpty, output.last != "_" {
                    output.append("_")
                }
                previousWasLowercase = false
            } else if character == "_" {
                if !output.isEmpty, output.last != "_" {
                    output.append("_")
                }
                previousWasLowercase = false
            } else if character.isUppercase, previousWasLowercase {
                if !output.isEmpty, output.last != "_" {
                    output.append("_")
                }
                output.append(character)
                previousWasLowercase = false
            } else {
                output.append(contentsOf: character.uppercased())
                previousWasLowercase = character.isLowercase
            }
        }
        return output.trimmingCharacters(in: CharacterSet(charactersIn: "_"))
    }

    private static func stripWrappingQuotes(_ value: String) -> String {
        guard value.count >= 2 else { return value }
        if (value.hasPrefix("\"") && value.hasSuffix("\""))
            || (value.hasPrefix("'") && value.hasSuffix("'")) {
            return String(value.dropFirst().dropLast())
        }
        return value
    }

    private static func containsWhitespaceOrControl(_ value: String) -> Bool {
        value.unicodeScalars.contains { scalar in
            CharacterSet.whitespacesAndNewlines.contains(scalar)
                || CharacterSet.controlCharacters.contains(scalar)
        }
    }
}
