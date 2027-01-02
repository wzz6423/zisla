import CryptoKit
import Foundation
import ZislaCore

public enum AWSSigV4Error: LocalizedError, Equatable, Sendable {
    case invalidURL
    case missingCredentials
    case invalidRegion
    case invalidExpiration

    public var errorDescription: String? {
        switch self {
        case .invalidURL: AppLocalization.text("无效的端点 URL")
        case .missingCredentials: AppLocalization.text("缺少 S3 / R2 访问凭据")
        case .invalidRegion: AppLocalization.text("区域格式无效")
        case .invalidExpiration: AppLocalization.text("链接有效期超出范围")
        }
    }
}

public struct AWSSigV4Signer: Sendable {
    public struct Credentials: Equatable, Sendable {
        public let accessKeyID: String
        public let secretAccessKey: String

        public init(accessKeyID: String, secretAccessKey: String) {
            self.accessKeyID = accessKeyID
            self.secretAccessKey = secretAccessKey
        }
    }

    public static let algorithm = "AWS4-HMAC-SHA256"
    public static let unsignedPayload = "UNSIGNED-PAYLOAD"
    public static let emptyPayloadHash = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
    public static let maxExpirationSeconds = 604_800

    private static let unreservedBytes: Set<UInt8> = {
        var bytes = Set<UInt8>()
        for byte in UInt8(ascii: "A")...UInt8(ascii: "Z") { bytes.insert(byte) }
        for byte in UInt8(ascii: "a")...UInt8(ascii: "z") { bytes.insert(byte) }
        for byte in UInt8(ascii: "0")...UInt8(ascii: "9") { bytes.insert(byte) }
        bytes.formUnion([UInt8(ascii: "-"), UInt8(ascii: "."), UInt8(ascii: "_"), UInt8(ascii: "~")])
        return bytes
    }()

    public init() {}

    public static func sha256Hex(_ data: Data) -> String {
        hexString(SHA256.hash(data: data))
    }

    /// Streams file contents in chunks so large uploads do not buffer the whole file in memory.
    public static func sha256Hex(fileURL: URL) throws -> String {
        try sha256Hex(fileURL: fileURL, shouldCancel: { Task.isCancelled })
    }

    /// Streams file contents in chunks and aborts promptly when `shouldCancel` reports true.
    public static func sha256Hex(fileURL: URL, shouldCancel: () -> Bool) throws -> String {
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1_048_576), !chunk.isEmpty {
            if shouldCancel() {
                throw CancellationError()
            }
            hasher.update(data: chunk)
        }
        return hexString(hasher.finalize())
    }

    public static func uriEncode(_ string: String, encodeSlash: Bool = true) -> String {
        var output = ""
        output.reserveCapacity(string.utf8.count)
        for byte in string.utf8 {
            if unreservedBytes.contains(byte) || (!encodeSlash && byte == UInt8(ascii: "/")) {
                output.unicodeScalars.append(UnicodeScalar(byte))
            } else {
                output.append(String(format: "%%%02X", byte))
            }
        }
        return output
    }

    public func signedRequest(
        for request: URLRequest,
        credentials: Credentials,
        region: String,
        service: String = "s3",
        payloadHash: String,
        date: Date = Date()
    ) throws -> URLRequest {
        guard let url = request.url,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let scheme = components.scheme?.lowercased(),
              !scheme.isEmpty,
              components.host != nil
        else { throw AWSSigV4Error.invalidURL }
        let validated = try validateInputs(credentials: credentials, region: region)
        let host = hostHeaderValue(from: components, scheme: scheme)
        let amzDate = Self.formatAMZDate(date)
        let dateStamp = Self.formatDateStamp(date)
        let scope = "\(dateStamp)/\(validated.region)/\(service)/aws4_request"

        var signed = request
        let method = (request.httpMethod ?? "GET").uppercased()
        signed.httpMethod = method
        // Remove any prior Authorization header case-insensitively so re-signing never signs a stale header.
        for name in (signed.allHTTPHeaderFields ?? [:]).keys where name.lowercased() == "authorization" {
            signed.setValue(nil, forHTTPHeaderField: name)
        }
        signed.setValue(host, forHTTPHeaderField: "Host")
        signed.setValue(amzDate, forHTTPHeaderField: "x-amz-date")
        signed.setValue(payloadHash, forHTTPHeaderField: "x-amz-content-sha256")

        var normalizedHeaders: [String: String] = [:]
        for (name, value) in signed.allHTTPHeaderFields ?? [:] {
            normalizedHeaders[name.lowercased()] = normalizeHeaderValue(value)
        }
        let sortedHeaderNames = normalizedHeaders.keys.sorted()
        let canonicalHeaders = sortedHeaderNames
            .map { "\($0):\(normalizedHeaders[$0] ?? "")\n" }
            .joined()
        let signedHeaders = sortedHeaderNames.joined(separator: ";")

        let canonicalRequest = [
            method,
            canonicalURI(from: components),
            canonicalQueryString(from: components.percentEncodedQuery),
            canonicalHeaders,
            signedHeaders,
            payloadHash,
        ].joined(separator: "\n")

        let signature = computeSignature(
            canonicalRequest: canonicalRequest,
            amzDate: amzDate,
            dateStamp: dateStamp,
            scope: scope,
            secretAccessKey: validated.credentials.secretAccessKey,
            region: validated.region,
            service: service
        )

        let authorization = "\(Self.algorithm) Credential=\(validated.credentials.accessKeyID)/\(scope), "
            + "SignedHeaders=\(signedHeaders), Signature=\(signature)"
        signed.setValue(authorization, forHTTPHeaderField: "Authorization")
        return signed
    }

    public func presignedURL(
        url: URL,
        method: String = "GET",
        credentials: Credentials,
        region: String,
        service: String = "s3",
        expiresInSeconds: Int,
        payloadHash: String = AWSSigV4Signer.unsignedPayload,
        date: Date = Date()
    ) throws -> URL {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let scheme = components.scheme?.lowercased(),
              !scheme.isEmpty,
              components.host != nil
        else { throw AWSSigV4Error.invalidURL }
        guard (1...Self.maxExpirationSeconds).contains(expiresInSeconds) else {
            throw AWSSigV4Error.invalidExpiration
        }
        let validated = try validateInputs(credentials: credentials, region: region)
        let host = hostHeaderValue(from: components, scheme: scheme)
        let amzDate = Self.formatAMZDate(date)
        let dateStamp = Self.formatDateStamp(date)
        let scope = "\(dateStamp)/\(validated.region)/\(service)/aws4_request"

        var pairs = decodedQueryPairs(from: components.percentEncodedQuery)
        pairs.append(("X-Amz-Algorithm", Self.algorithm))
        pairs.append(("X-Amz-Credential", "\(validated.credentials.accessKeyID)/\(scope)"))
        pairs.append(("X-Amz-Date", amzDate))
        pairs.append(("X-Amz-Expires", String(expiresInSeconds)))
        pairs.append(("X-Amz-SignedHeaders", "host"))
        let queryString = encodeSortedQueryPairs(pairs)

        let canonicalRequest = [
            method.uppercased(),
            canonicalURI(from: components),
            queryString,
            "host:\(host)\n",
            "host",
            payloadHash,
        ].joined(separator: "\n")

        let signature = computeSignature(
            canonicalRequest: canonicalRequest,
            amzDate: amzDate,
            dateStamp: dateStamp,
            scope: scope,
            secretAccessKey: validated.credentials.secretAccessKey,
            region: validated.region,
            service: service
        )

        components.percentEncodedQuery = "\(queryString)&X-Amz-Signature=\(signature)"
        guard let result = components.url else { throw AWSSigV4Error.invalidURL }
        return result
    }

    private func validateInputs(credentials: Credentials, region: String) throws -> (credentials: Credentials, region: String) {
        let accessKey = credentials.accessKeyID.trimmingCharacters(in: .whitespacesAndNewlines)
        let secretKey = credentials.secretAccessKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !accessKey.isEmpty, !secretKey.isEmpty else {
            throw AWSSigV4Error.missingCredentials
        }
        let normalizedRegion = region.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalizedRegion.isEmpty,
              normalizedRegion.wholeMatch(of: /[a-z0-9-]+/) != nil
        else { throw AWSSigV4Error.invalidRegion }
        return (Credentials(accessKeyID: accessKey, secretAccessKey: secretKey), normalizedRegion)
    }

    private func hostHeaderValue(from components: URLComponents, scheme: String) -> String {
        let host = (components.percentEncodedHost ?? "").lowercased()
        guard let port = components.port else { return host }
        let isDefault = (scheme == "https" && port == 443) || (scheme == "http" && port == 80)
        return isDefault ? host : "\(host):\(port)"
    }

    private func canonicalURI(from components: URLComponents) -> String {
        let rawPath = components.percentEncodedPath
        guard !rawPath.isEmpty else { return "/" }
        let trailingSlash = rawPath.hasSuffix("/")
        let encoded = rawPath
            .split(separator: "/", omittingEmptySubsequences: false)
            .map { segment -> String in
                let decoded = String(segment).removingPercentEncoding ?? String(segment)
                return Self.uriEncode(decoded, encodeSlash: true)
            }
            .joined(separator: "/")
        if encoded.isEmpty { return "/" }
        let normalized = encoded.hasPrefix("/") ? encoded : "/" + encoded
        if trailingSlash && !normalized.hasSuffix("/") { return normalized + "/" }
        return normalized
    }

    private func canonicalQueryString(from percentEncodedQuery: String?) -> String {
        encodeSortedQueryPairs(decodedQueryPairs(from: percentEncodedQuery))
    }

    private func decodedQueryPairs(from percentEncodedQuery: String?) -> [(String, String)] {
        guard let percentEncodedQuery, !percentEncodedQuery.isEmpty else { return [] }
        return percentEncodedQuery
            .split(separator: "&", omittingEmptySubsequences: true)
            .map { part in
                if let equals = part.firstIndex(of: "=") {
                    let name = String(part[..<equals])
                    let value = String(part[part.index(after: equals)...])
                    return (name.removingPercentEncoding ?? name, value.removingPercentEncoding ?? value)
                }
                let name = String(part)
                return (name.removingPercentEncoding ?? name, "")
            }
    }

    private func encodeSortedQueryPairs(_ pairs: [(String, String)]) -> String {
        let encoded: [(key: String, value: String)] = pairs.map { pair in
            (key: Self.uriEncode(pair.0), value: Self.uriEncode(pair.1))
        }
        let sorted = encoded.sorted { lhs, rhs in
            if lhs.key == rhs.key {
                return lhs.value < rhs.value
            }
            return lhs.key < rhs.key
        }
        return sorted.map { "\($0.key)=\($0.value)" }.joined(separator: "&")
    }

    private func normalizeHeaderValue(_ value: String) -> String {
        value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
    }

    private func computeSignature(
        canonicalRequest: String,
        amzDate: String,
        dateStamp: String,
        scope: String,
        secretAccessKey: String,
        region: String,
        service: String
    ) -> String {
        let stringToSign = [
            Self.algorithm,
            amzDate,
            scope,
            Self.sha256Hex(Data(canonicalRequest.utf8)),
        ].joined(separator: "\n")

        let kDate = hmac(key: Data(("AWS4" + secretAccessKey).utf8), message: dateStamp)
        let kRegion = hmac(key: kDate, message: region)
        let kService = hmac(key: kRegion, message: service)
        let kSigning = hmac(key: kService, message: "aws4_request")
        return Self.hexString(HMAC<SHA256>.authenticationCode(
            for: Data(stringToSign.utf8),
            using: SymmetricKey(data: kSigning)
        ))
    }

    private func hmac(key: Data, message: String) -> Data {
        Data(HMAC<SHA256>.authenticationCode(for: Data(message.utf8), using: SymmetricKey(data: key)))
    }

    private static func hexString<S: Sequence>(_ bytes: S) -> String where S.Element == UInt8 {
        bytes.map { String(format: "%02x", $0) }.joined()
    }

    private static func formatAMZDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        return formatter.string(from: date)
    }

    private static func formatDateStamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd"
        return formatter.string(from: date)
    }
}
