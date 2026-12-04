import Darwin
import Foundation

public struct ScriptStatusCard: Codable, Equatable, Identifiable, Sendable {
    public enum Action: Codable, Equatable, Sendable {
        case openHTTPS(String)
        case copySSHTarget(String)
        case copySSHCommand(String)
        case stopTCPPort(UInt16)

        public var httpsURL: URL? {
            guard case let .openHTTPS(raw) = self,
                  ScriptStatusCard.isValidText(raw, maximumBytes: 2_048),
                  !raw.contains(where: \.isWhitespace), !raw.contains("\\"),
                  let url = URL(string: raw, encodingInvalidCharacters: false),
                  url.scheme?.lowercased() == "https",
                  url.host(percentEncoded: false)?.isEmpty == false,
                  url.user(percentEncoded: false) == nil, url.password(percentEncoded: false) == nil,
                  url.port.map({ (1...65_535).contains($0) }) != false
            else { return nil }
            return url
        }

        public var sshClipboardText: String? {
            switch self {
            case let .copySSHTarget(target) where Self.isValidSSHTarget(target):
                target
            case let .copySSHCommand(target) where Self.isValidSSHTarget(target):
                "ssh \(target)"
            default:
                nil
            }
        }

        var isValid: Bool {
            switch self {
            case .openHTTPS: httpsURL != nil
            case .copySSHTarget, .copySSHCommand: sshClipboardText != nil
            case let .stopTCPPort(port): port > 0
            }
        }

        private static func isValidSSHTarget(_ target: String) -> Bool {
            guard target.utf8.count <= 253 else { return false }
            let parts = target.split(separator: "@", omittingEmptySubsequences: false)
            guard let host = parts.last, parts.count <= 2 else { return false }
            if parts.count == 2, parts[0].wholeMatch(of: /[A-Za-z0-9_][A-Za-z0-9_.-]{0,63}/) == nil {
                return false
            }
            if host.contains(":") {
                var address = in6_addr()
                return inet_pton(AF_INET6, String(host), &address) == 1
            }
            return host.wholeMatch(of: /[A-Za-z0-9][A-Za-z0-9_.-]*/) != nil
        }
    }

    static let maximumCount = 32
    static let maximumTTL = 7 * 24 * 60 * 60
    public let id: String
    public let title: String
    public let value: String
    public let status: String?
    public let expiresAt: Date?
    public let action: Action?

    public init(id: String, title: String, value: String, status: String? = nil, expiresAt: Date? = nil, action: Action? = nil) {
        self.id = id
        self.title = title
        self.value = value
        self.status = status
        self.expiresAt = expiresAt
        self.action = action
    }

    public func isExpired(at date: Date) -> Bool {
        expiresAt.map { $0 <= date } ?? false
    }

    static func isValidID(_ id: String) -> Bool {
        id.utf8.count <= 64 && id.wholeMatch(of: /[A-Za-z0-9][A-Za-z0-9._-]*/) != nil
    }

    static func isValidText(_ value: String, maximumBytes: Int) -> Bool {
        value.utf8.count <= maximumBytes
            && !value.allSatisfy(\.isWhitespace)
            && value.unicodeScalars.allSatisfy { scalar in
                scalar.properties.generalCategory != .control && !CharacterSet.newlines.contains(scalar)
                    && !(0x202A...0x202E).contains(scalar.value) && !(0x2066...0x2069).contains(scalar.value)
            }
    }

    var isValid: Bool {
        Self.isValidID(id) && Self.isValidText(title, maximumBytes: 256) && Self.isValidText(value, maximumBytes: 256)
            && status.map { Self.isValidText($0, maximumBytes: 128) } != false
            && expiresAt.map { $0.timeIntervalSince1970.isFinite } != false
            && action?.isValid != false
    }
}
