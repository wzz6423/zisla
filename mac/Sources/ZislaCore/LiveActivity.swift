import Darwin
import Foundation

public enum LiveActivityTone: String, Codable, CaseIterable, Equatable, Sendable {
    case neutral
    case info
    case success
    case warning
    case error

    public init?(token: String) {
        self.init(rawValue: token.lowercased())
    }
}

public enum LiveActivityValidationError: Error, Equatable, Sendable, CustomStringConvertible {
    case payloadTooLarge
    case invalidJSON
    case unsupportedSchemaVersion(Int)
    case missingField(String)
    case invalidField(String)
    case invalidActionURL

    public var description: String {
        switch self {
        case .payloadTooLarge:
            "payload exceeds \(LiveActivityPayload.maximumPayloadBytes) bytes"
        case .invalidJSON:
            "invalid JSON payload"
        case let .unsupportedSchemaVersion(version):
            "unsupported schemaVersion \(version)"
        case let .missingField(field):
            "missing required field '\(field)'"
        case let .invalidField(field):
            "invalid field '\(field)'"
        case .invalidActionURL:
            "actionURL must use https, http, or an allowlisted zisla:// URL without credentials or control characters"
        }
    }
}

public struct LiveActivityPayload: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1
    public static let maximumPayloadBytes = 16 * 1024
    public static let maximumActivities = 32
    public static let minimumPriority = -1_000
    public static let maximumPriority = 1_000
    public static let maximumTTLSeconds = ScriptStatusCard.maximumTTL
    public static let allowedZislaHosts: Set<String> = [
        "home", "dashboard", "settings", "plugins", "module", "open",
    ]

    public let schemaVersion: Int
    public let id: String
    public let source: String
    public let title: String
    public let subtitle: String?
    public let value: String
    public let symbol: String?
    public let progress: Double?
    public let tone: LiveActivityTone
    public let ttlSeconds: Int?
    public let priority: Int
    public let showInCollapsed: Bool
    public let actionURL: String?

    public init(
        schemaVersion: Int = LiveActivityPayload.currentSchemaVersion,
        id: String,
        source: String,
        title: String,
        subtitle: String? = nil,
        value: String,
        symbol: String? = nil,
        progress: Double? = nil,
        tone: LiveActivityTone = .info,
        ttlSeconds: Int? = nil,
        priority: Int = 0,
        showInCollapsed: Bool = false,
        actionURL: String? = nil
    ) {
        self.schemaVersion = schemaVersion
        self.id = id
        self.source = source
        self.title = title
        self.subtitle = subtitle
        self.value = value
        self.symbol = symbol
        self.progress = progress
        self.tone = tone
        self.ttlSeconds = ttlSeconds
        self.priority = priority
        self.showInCollapsed = showInCollapsed
        self.actionURL = actionURL
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, id, source, title, subtitle, value, symbol
        case progress, tone, ttlSeconds, priority, showInCollapsed, actionURL
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
        id = try container.decode(String.self, forKey: .id)
        source = try container.decode(String.self, forKey: .source)
        title = try container.decode(String.self, forKey: .title)
        subtitle = try container.decodeIfPresent(String.self, forKey: .subtitle)
        value = try container.decode(String.self, forKey: .value)
        symbol = try container.decodeIfPresent(String.self, forKey: .symbol)
        progress = try container.decodeIfPresent(Double.self, forKey: .progress)
        tone = try container.decodeIfPresent(LiveActivityTone.self, forKey: .tone) ?? .info
        ttlSeconds = try container.decodeIfPresent(Int.self, forKey: .ttlSeconds)
        priority = try container.decodeIfPresent(Int.self, forKey: .priority) ?? 0
        showInCollapsed = try container.decodeIfPresent(Bool.self, forKey: .showInCollapsed) ?? false
        actionURL = try container.decodeIfPresent(String.self, forKey: .actionURL)
    }

    public var validatedActionURL: URL? {
        actionURL.flatMap(Self.validatedActionURL(_:))
    }

    public var isValid: Bool {
        (try? validate()) != nil
    }

    public func validate() throws {
        guard schemaVersion == Self.currentSchemaVersion else {
            throw LiveActivityValidationError.unsupportedSchemaVersion(schemaVersion)
        }
        guard ScriptStatusCard.isValidID(id) else {
            throw LiveActivityValidationError.invalidField("id")
        }
        guard ScriptStatusCard.isValidText(source, maximumBytes: 64) else {
            throw LiveActivityValidationError.invalidField("source")
        }
        guard ScriptStatusCard.isValidText(title, maximumBytes: 256) else {
            throw LiveActivityValidationError.invalidField("title")
        }
        if let subtitle, !ScriptStatusCard.isValidText(subtitle, maximumBytes: 256) {
            throw LiveActivityValidationError.invalidField("subtitle")
        }
        guard ScriptStatusCard.isValidText(value, maximumBytes: 256) else {
            throw LiveActivityValidationError.invalidField("value")
        }
        if let symbol, !Self.isValidSymbol(symbol) {
            throw LiveActivityValidationError.invalidField("symbol")
        }
        if let progress, !(progress.isFinite && (0...1).contains(progress)) {
            throw LiveActivityValidationError.invalidField("progress")
        }
        if let ttlSeconds, !(1...Self.maximumTTLSeconds).contains(ttlSeconds) {
            throw LiveActivityValidationError.invalidField("ttlSeconds")
        }
        guard (Self.minimumPriority...Self.maximumPriority).contains(priority) else {
            throw LiveActivityValidationError.invalidField("priority")
        }
        if let actionURL, Self.validatedActionURL(actionURL) == nil {
            throw LiveActivityValidationError.invalidActionURL
        }
    }

    public static func decode(data: Data) throws -> LiveActivityPayload {
        guard data.count <= maximumPayloadBytes else {
            throw LiveActivityValidationError.payloadTooLarge
        }
        let payload: LiveActivityPayload
        do {
            payload = try JSONDecoder().decode(LiveActivityPayload.self, from: data)
        } catch {
            throw LiveActivityValidationError.invalidJSON
        }
        try payload.validate()
        return payload
    }

    public static func isValidID(_ id: String) -> Bool {
        ScriptStatusCard.isValidID(id)
    }

    public static func isValidSymbol(_ symbol: String) -> Bool {
        guard !symbol.isEmpty, symbol.utf8.count <= 64 else { return false }
        return symbol.wholeMatch(of: /[A-Za-z0-9]+(?:\.[A-Za-z0-9]+)*/) != nil
    }

    /// Strict allowlist for action URLs: only https, http, and curated zisla:// routes without userinfo or control chars.
    public static func validatedActionURL(_ raw: String) -> URL? {
        guard ScriptStatusCard.isValidText(raw, maximumBytes: 2_048),
              !raw.contains(where: \.isWhitespace),
              !raw.contains("\\"),
              let url = URL(string: raw, encodingInvalidCharacters: false),
              let scheme = url.scheme?.lowercased(),
              url.user(percentEncoded: false) == nil,
              url.password(percentEncoded: false) == nil
        else { return nil }

        let lowered = raw.lowercased()
        guard !lowered.contains("%2e"), !lowered.contains("%2f"), !lowered.contains("%5c") else {
            return nil
        }

        switch scheme {
        case "https", "http":
            guard let host = url.host(percentEncoded: false), !host.isEmpty,
                  url.port.map({ (1...65_535).contains($0) }) != false
            else { return nil }
            return url
        case "zisla":
            guard let host = url.host(percentEncoded: false)?.lowercased(),
                  allowedZislaHosts.contains(host),
                  url.port == nil
            else { return nil }
            let segments = url.path(percentEncoded: true).split(separator: "/", omittingEmptySubsequences: true)
            guard !segments.contains("."), !segments.contains("..") else { return nil }
            return url
        default:
            return nil
        }
    }
}

public struct LiveActivityRecord: Codable, Equatable, Identifiable, Sendable {
    public let payload: LiveActivityPayload
    public let updatedAt: Date
    public let expiresAt: Date?

    public var id: String { payload.id }

    public init(payload: LiveActivityPayload, updatedAt: Date, expiresAt: Date?) {
        self.payload = payload
        self.updatedAt = updatedAt
        self.expiresAt = expiresAt
    }

    public init(payload: LiveActivityPayload, now: Date) {
        self.payload = payload
        updatedAt = now
        expiresAt = payload.ttlSeconds.map { now.addingTimeInterval(TimeInterval($0)) }
    }

    public func isExpired(at date: Date) -> Bool {
        expiresAt.map { $0 <= date } ?? false
    }

    public func isValid(expectedID: String? = nil) -> Bool {
        (expectedID == nil || payload.id == expectedID)
            && payload.isValid
            && updatedAt.timeIntervalSince1970.isFinite
            && expiresAt.map { $0.timeIntervalSince1970.isFinite } != false
    }

    public static func sorted(_ records: [LiveActivityRecord]) -> [LiveActivityRecord] {
        records.sorted { lhs, rhs in
            if lhs.payload.priority != rhs.payload.priority {
                return lhs.payload.priority > rhs.payload.priority
            }
            if lhs.updatedAt != rhs.updatedAt {
                return lhs.updatedAt > rhs.updatedAt
            }
            return lhs.id < rhs.id
        }
    }
}

public enum LiveActivityCommand: String, Codable, Equatable, Sendable {
    case push
    case update
    case remove
    case list
}

public struct LiveActivityRequest: Codable, Equatable, Sendable {
    public let command: LiveActivityCommand
    public let payload: LiveActivityPayload?
    public let id: String?

    public init(command: LiveActivityCommand, payload: LiveActivityPayload? = nil, id: String? = nil) {
        self.command = command
        self.payload = payload
        self.id = id
    }

    public func validate() throws {
        switch command {
        case .push, .update:
            guard let payload else { throw LiveActivityValidationError.missingField("payload") }
            try payload.validate()
            if let id, id != payload.id {
                throw LiveActivityValidationError.invalidField("id")
            }
        case .remove:
            guard let id else { throw LiveActivityValidationError.missingField("id") }
            guard ScriptStatusCard.isValidID(id) else {
                throw LiveActivityValidationError.invalidField("id")
            }
        case .list:
            break
        }
    }

    public static func decode(data: Data) throws -> LiveActivityRequest {
        guard data.count <= LiveActivityPayload.maximumPayloadBytes else {
            throw LiveActivityValidationError.payloadTooLarge
        }
        let request: LiveActivityRequest
        do {
            request = try JSONDecoder().decode(LiveActivityRequest.self, from: data)
        } catch {
            throw LiveActivityValidationError.invalidJSON
        }
        try request.validate()
        return request
    }
}

public struct LiveActivityResponse: Codable, Equatable, Sendable {
    public let ok: Bool
    public let error: String?
    public let activity: LiveActivityRecord?
    public let activities: [LiveActivityRecord]?

    public init(
        ok: Bool,
        error: String? = nil,
        activity: LiveActivityRecord? = nil,
        activities: [LiveActivityRecord]? = nil
    ) {
        self.ok = ok
        self.error = error
        self.activity = activity
        self.activities = activities
    }

    public static func failure(_ message: String) -> LiveActivityResponse {
        LiveActivityResponse(ok: false, error: message)
    }

    public static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }

    public static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return decoder
    }
}

public enum LiveActivityPaths {
    public static let socketFilename = "live-activity.sock"
    public static let tokenFilename = "live-activity.token"
    public static let configFilename = "live-activity-config.json"
    public static let defaultHTTPPort: UInt16 = 17_845

    public static func socketURL(in directory: URL) -> URL {
        directory.appendingPathComponent(socketFilename, isDirectory: false)
    }

    public static func tokenURL(in directory: URL) -> URL {
        directory.appendingPathComponent(tokenFilename, isDirectory: false)
    }

    public static func configURL(in directory: URL) -> URL {
        directory.appendingPathComponent(configFilename, isDirectory: false)
    }

    public static func makeUnixAddress(path: String) -> sockaddr_un? {
        var address = sockaddr_un()
        let utf8 = Array(path.utf8)
        let capacity = MemoryLayout.size(ofValue: address.sun_path)
        guard !utf8.isEmpty, utf8.count < capacity else { return nil }
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutablePointer(to: &address.sun_path) { pointer in
            pointer.withMemoryRebound(to: UInt8.self, capacity: capacity) { buffer in
                for index in utf8.indices {
                    buffer[index] = utf8[index]
                }
                buffer[utf8.count] = 0
            }
        }
        return address
    }
}
