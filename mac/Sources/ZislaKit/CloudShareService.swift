import Foundation
import os
import Security
import UniformTypeIdentifiers
import ZislaCore

public enum CloudShareProviderKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case s3
    case iCloudDrive

    public var id: Self { self }

    public var titleKey: String {
        switch self {
        case .s3: "S3 / R2"
        case .iCloudDrive: "iCloud Drive"
        }
    }
}

public enum S3AddressingStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case pathStyle
    case virtualHostedStyle

    public var id: Self { self }

    public var titleKey: String {
        switch self {
        case .pathStyle: "路径样式"
        case .virtualHostedStyle: "虚拟主机样式"
        }
    }
}

public enum CloudShareExpiry: Int, CaseIterable, Codable, Identifiable, Sendable {
    case fifteenMinutes = 900
    case oneHour = 3600
    case twentyFourHours = 86400
    case sevenDays = 604_800

    public var id: Self { self }
    public var seconds: Int { rawValue }

    public var titleKey: String {
        switch self {
        case .fifteenMinutes: "15 分钟"
        case .oneHour: "1 小时"
        case .twentyFourHours: "24 小时"
        case .sevenDays: "7 天"
        }
    }
}

/// Non-secret configuration persisted on disk. S3/R2 keys live exclusively in macOS Keychain.
public struct CloudShareConfiguration: Codable, Equatable, Sendable {
    public var provider: CloudShareProviderKind
    public var s3EndpointURL: String
    public var s3Bucket: String
    public var s3Region: String
    public var s3KeyPrefix: String
    public var s3PublicCDNURL: String
    public var s3AddressingStyle: S3AddressingStyle
    public var defaultExpiry: CloudShareExpiry
    public var iCloudFolderBookmarkData: Data?
    public var iCloudFolderDisplayPath: String?

    public static let `default` = Self(
        provider: .s3,
        s3EndpointURL: "",
        s3Bucket: "",
        s3Region: "auto",
        s3KeyPrefix: "",
        s3PublicCDNURL: "",
        s3AddressingStyle: .pathStyle,
        defaultExpiry: .twentyFourHours,
        iCloudFolderBookmarkData: nil,
        iCloudFolderDisplayPath: nil
    )

    public init(
        provider: CloudShareProviderKind = .s3,
        s3EndpointURL: String = "",
        s3Bucket: String = "",
        s3Region: String = "auto",
        s3KeyPrefix: String = "",
        s3PublicCDNURL: String = "",
        s3AddressingStyle: S3AddressingStyle = .pathStyle,
        defaultExpiry: CloudShareExpiry = .twentyFourHours,
        iCloudFolderBookmarkData: Data? = nil,
        iCloudFolderDisplayPath: String? = nil
    ) {
        self.provider = provider
        self.s3EndpointURL = s3EndpointURL
        self.s3Bucket = s3Bucket
        self.s3Region = s3Region
        self.s3KeyPrefix = s3KeyPrefix
        self.s3PublicCDNURL = s3PublicCDNURL
        self.s3AddressingStyle = s3AddressingStyle
        self.defaultExpiry = defaultExpiry
        self.iCloudFolderBookmarkData = iCloudFolderBookmarkData
        self.iCloudFolderDisplayPath = iCloudFolderDisplayPath
    }
}

/// Share history record persisted on disk. Never contains secret keys or secret headers.
/// Note: S3/R2 presigned GET URLs include the non-secret Access Key ID when no custom CDN is configured.
public struct CloudShareHistoryEntry: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let fileName: String
    public let byteSize: Int64
    public let provider: CloudShareProviderKind
    public let shareURL: URL
    public let createdAt: Date
    public let expiresAt: Date?
    public let objectKey: String?
    public let bucket: String?
    public let endpointURL: String?
    public let region: String?
    public let addressingStyle: S3AddressingStyle?

    public init(
        id: UUID = UUID(),
        fileName: String,
        byteSize: Int64,
        provider: CloudShareProviderKind,
        shareURL: URL,
        createdAt: Date = Date(),
        expiresAt: Date? = nil,
        objectKey: String? = nil,
        bucket: String? = nil,
        endpointURL: String? = nil,
        region: String? = nil,
        addressingStyle: S3AddressingStyle? = nil
    ) {
        self.id = id
        self.fileName = fileName
        self.byteSize = byteSize
        self.provider = provider
        self.shareURL = shareURL
        self.createdAt = createdAt
        self.expiresAt = expiresAt
        self.objectKey = objectKey
        self.bucket = bucket
        self.endpointURL = endpointURL
        self.region = region
        self.addressingStyle = addressingStyle
    }
}

public enum CloudShareError: LocalizedError, Equatable, Sendable {
    case invalidEndpointURL
    case invalidPublicCDNURL
    case invalidBucketName
    case invalidRegion
    case invalidObjectKey
    case missingCredentials
    case credentialStorageFailed(OSStatus)
    case redirectBlocked
    case httpError(Int)
    case fileUnavailable
    case archiveFailed(String)
    case iCloudUnavailable
    case iCloudFolderMissing
    case iCloudFolderNotSynced
    case iCloudUploadTimedOut
    case iCloudPublishFailed(String)
    case remoteDestinationMismatch

    public var errorDescription: String? {
        switch self {
        case .invalidEndpointURL: AppLocalization.text("端点地址必须是不含凭据、查询参数和片段的 HTTPS 链接")
        case .invalidPublicCDNURL: AppLocalization.text("自定义 CDN 地址必须是不含凭据、查询参数和片段的 HTTPS 链接")
        case .invalidBucketName: AppLocalization.text("存储桶名称无效")
        case .invalidRegion: AppLocalization.text("区域格式无效")
        case .invalidObjectKey: AppLocalization.text("对象路径或前缀包含非法字符")
        case .missingCredentials: AppLocalization.text("缺少 S3 / R2 访问凭据")
        case let .credentialStorageFailed(status): AppLocalization.text("无法访问钥匙串（状态 %ld）", Int(status))
        case .redirectBlocked: AppLocalization.text("出于安全考虑，已阻止 HTTP 重定向")
        case let .httpError(status): AppLocalization.text("对象存储返回错误（HTTP %ld）", status)
        case .fileUnavailable: AppLocalization.text("文件不可用或无法读取")
        case let .archiveFailed(detail): AppLocalization.text("创建临时压缩包失败：%@", detail)
        case .iCloudUnavailable: AppLocalization.text("iCloud Drive 不可用：请确认已登录 iCloud 账户，且当前应用包含已签名的 iCloud 权限。")
        case .iCloudFolderMissing: AppLocalization.text("请先选择 iCloud Drive 目标文件夹")
        case .iCloudFolderNotSynced: AppLocalization.text("所选文件夹不在已同步的 iCloud Drive 中")
        case .iCloudUploadTimedOut: AppLocalization.text("等待 iCloud Drive 上传完成超时")
        case let .iCloudPublishFailed(detail): AppLocalization.text("无法生成 iCloud 分享链接：%@", detail)
        case .remoteDestinationMismatch: AppLocalization.text("原存储端点与当前配置不一致，无法删除远端文件")
        }
    }
}

public enum CloudShareURLValidator {
    public static func validateEndpointURL(_ raw: String) throws -> URL {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return try validateHTTPSBaseURL(trimmed, failure: .invalidEndpointURL)
    }

    public static func validatePublicCDNURL(_ raw: String) throws -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return try validateHTTPSBaseURL(trimmed, failure: .invalidPublicCDNURL)
    }

    private static func validateHTTPSBaseURL(_ raw: String, failure: CloudShareError) throws -> URL {
        guard !raw.isEmpty,
              !containsWhitespaceOrControl(raw),
              let components = URLComponents(string: raw),
              components.scheme?.lowercased() == "https",
              let host = components.host, !host.isEmpty,
              components.user == nil,
              components.password == nil,
              components.percentEncodedQuery == nil,
              components.percentEncodedFragment == nil
        else { throw failure }
        if let port = components.port, !(1...65_535).contains(port) {
            throw failure
        }
        let segments = components.path.split(separator: "/", omittingEmptySubsequences: true)
        guard !segments.contains("."), !segments.contains("..") else { throw failure }
        guard let url = components.url else { throw failure }
        return url
    }

    public static func validateBucketName(_ raw: String) throws -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !containsWhitespaceOrControl(trimmed),
              !trimmed.contains("/"),
              !trimmed.contains("\\"),
              !trimmed.contains(".."),
              !trimmed.contains("?"),
              !trimmed.contains("#"),
              !trimmed.contains("@"),
              trimmed.wholeMatch(of: /[A-Za-z0-9._-]+/) != nil
        else { throw CloudShareError.invalidBucketName }
        return trimmed
    }

    public static func validateRegion(_ raw: String) throws -> String {
        let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty, normalized.wholeMatch(of: /[a-z0-9-]+/) != nil else {
            throw CloudShareError.invalidRegion
        }
        return normalized
    }

    public static func sanitizeKeyPrefix(_ raw: String) throws -> String {
        guard !containsControl(raw), !raw.contains("\\") else {
            throw CloudShareError.invalidObjectKey
        }
        var segments: [String] = []
        for part in raw.split(separator: "/", omittingEmptySubsequences: true) {
            let segment = String(part).trimmingCharacters(in: .whitespaces)
            guard !segment.isEmpty, segment != ".", segment != "..", !segment.contains("..") else {
                throw CloudShareError.invalidObjectKey
            }
            segments.append(segment)
        }
        return segments.joined(separator: "/")
    }

    public static func sanitizeFileName(_ raw: String) -> String {
        var scalars = String.UnicodeScalarView()
        for scalar in raw.unicodeScalars {
            if scalar.value <= 0x1F || scalar.value == 0x7F || scalar == "/" || scalar == "\\" {
                scalars.append("_")
            } else {
                scalars.append(scalar)
            }
        }
        var cleaned = String(scalars)
            .replacingOccurrences(of: "..", with: "_")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        while cleaned.hasPrefix(".") {
            cleaned.removeFirst()
        }
        if cleaned.isEmpty || cleaned.allSatisfy({ $0 == "." || $0 == "_" }) { cleaned = "shared-file" }
        return cleaned
    }

    public static func buildObjectKey(prefix: String, fileName: String, uniqueToken: String) throws -> String {
        let sanitizedPrefix = try sanitizeKeyPrefix(prefix)
        let sanitizedName = sanitizeFileName(fileName)
        let sanitizedToken = uniqueToken.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !sanitizedToken.isEmpty,
              sanitizedToken.wholeMatch(of: /[a-z0-9-]+/) != nil
        else { throw CloudShareError.invalidObjectKey }
        let leaf = "\(sanitizedToken)-\(sanitizedName)"
        let key = sanitizedPrefix.isEmpty ? leaf : "\(sanitizedPrefix)/\(leaf)"
        return try validateExistingObjectKey(key)
    }

    public static func validateExistingObjectKey(_ raw: String) throws -> String {
        guard !raw.isEmpty,
              !raw.hasPrefix("/"),
              !raw.contains("\\"),
              !containsControl(raw)
        else { throw CloudShareError.invalidObjectKey }
        let segments = raw.split(separator: "/", omittingEmptySubsequences: false)
        guard segments.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else {
            throw CloudShareError.invalidObjectKey
        }
        return raw
    }

    private static func containsControl(_ string: String) -> Bool {
        string.unicodeScalars.contains { $0.value <= 0x1F || $0.value == 0x7F }
    }

    private static func containsWhitespaceOrControl(_ string: String) -> Bool {
        string.unicodeScalars.contains {
            $0.value <= 0x20 || $0.value == 0x7F || CharacterSet.whitespacesAndNewlines.contains($0)
        }
    }
}

public protocol CloudShareCredentialStoring: Sendable {
    func hasCredentials() -> Bool
    func credentials() throws -> AWSSigV4Signer.Credentials?
    func save(_ credentials: AWSSigV4Signer.Credentials) throws
    func delete() throws
}

/// Stores S3 / Cloudflare R2 credentials in macOS Keychain.
/// Presigned GET URLs include the non-secret Access Key ID when no custom public CDN URL is set.
public final class KeychainCloudShareCredentialStore: CloudShareCredentialStoring, Sendable {
    public static let defaultService = "dev.zisla.cloud-share.s3"
    private static let accessKeyAccount = "access-key-id"
    private static let secretKeyAccount = "secret-access-key"

    private let service: String

    public init(service: String = KeychainCloudShareCredentialStore.defaultService) {
        self.service = service
    }

    public func hasCredentials() -> Bool {
        AISubscriptionCredentials.keychainGenericPasswordExistsWithoutPrompt(service: service, account: Self.accessKeyAccount)
            && AISubscriptionCredentials.keychainGenericPasswordExistsWithoutPrompt(service: service, account: Self.secretKeyAccount)
    }

    public func credentials() throws -> AWSSigV4Signer.Credentials? {
        guard let accessKey = try read(account: Self.accessKeyAccount),
              let secretKey = try read(account: Self.secretKeyAccount),
              !accessKey.isEmpty, !secretKey.isEmpty
        else { return nil }
        return AWSSigV4Signer.Credentials(accessKeyID: accessKey, secretAccessKey: secretKey)
    }

    public func save(_ credentials: AWSSigV4Signer.Credentials) throws {
        let accessKey = credentials.accessKeyID.trimmingCharacters(in: .whitespacesAndNewlines)
        let secretKey = credentials.secretAccessKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !accessKey.isEmpty, !secretKey.isEmpty else {
            throw CloudShareError.missingCredentials
        }
        try upsert(accessKey, account: Self.accessKeyAccount)
        do {
            try upsert(secretKey, account: Self.secretKeyAccount)
        } catch {
            // Avoid leaving a mismatched access key without its matching secret key.
            try? remove(account: Self.accessKeyAccount)
            throw error
        }
    }

    public func delete() throws {
        try remove(account: Self.accessKeyAccount)
        try remove(account: Self.secretKeyAccount)
    }

    private func baseQuery(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
    }

    private func read(account: String) throws -> String? {
        var query = baseQuery(account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data, let value = String(data: data, encoding: .utf8) else {
            throw CloudShareError.credentialStorageFailed(status)
        }
        return value
    }

    private func upsert(_ value: String, account: String) throws {
        let data = Data(value.utf8)
        let query = baseQuery(account: account)
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
        ]
        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess { return }
        guard updateStatus == errSecItemNotFound else {
            throw CloudShareError.credentialStorageFailed(updateStatus)
        }
        var addQuery = query
        attributes.forEach { addQuery[$0.key] = $0.value }
        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        guard addStatus == errSecSuccess else {
            throw CloudShareError.credentialStorageFailed(addStatus)
        }
    }

    private func remove(account: String) throws {
        let status = SecItemDelete(baseQuery(account: account) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw CloudShareError.credentialStorageFailed(status)
        }
    }
}

public protocol CloudShareHTTPTransport: Sendable {
    func data(for request: URLRequest) async throws -> HTTPURLResponse
    func upload(
        for request: URLRequest,
        fromFile fileURL: URL,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> HTTPURLResponse
}

public final class URLSessionCloudShareHTTPTransport: CloudShareHTTPTransport, Sendable {
    public init() {}

    public func data(for request: URLRequest) async throws -> HTTPURLResponse {
        let delegate = TaskDelegate(onProgress: nil)
        let session = makeSession(delegate: delegate)
        defer { session.finishTasksAndInvalidate() }
        return try await perform(on: session, delegate: delegate) {
            session.dataTask(with: request)
        }
    }

    public func upload(
        for request: URLRequest,
        fromFile fileURL: URL,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> HTTPURLResponse {
        let delegate = TaskDelegate(onProgress: onProgress)
        let session = makeSession(delegate: delegate)
        defer { session.finishTasksAndInvalidate() }
        return try await perform(on: session, delegate: delegate) {
            session.uploadTask(with: request, fromFile: fileURL)
        }
    }

    private func makeSession(delegate: URLSessionDelegate) -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 60
        configuration.timeoutIntervalForResource = 30 * 60
        return URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
    }

    private func perform(
        on session: URLSession,
        delegate: TaskDelegate,
        makeTask: () -> URLSessionTask
    ) async throws -> HTTPURLResponse {
        let task = makeTask()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                delegate.attach(continuation: continuation)
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
    }

    final class TaskDelegate: NSObject, URLSessionTaskDelegate, Sendable {
        private let onProgress: (@Sendable (Double) -> Void)?
        private let bridge = CloudShareContinuationBridge()

        init(onProgress: (@Sendable (Double) -> Void)?) {
            self.onProgress = onProgress
        }

        func attach(continuation: CheckedContinuation<HTTPURLResponse, Error>) {
            bridge.attach(continuation)
        }

        func urlSession(
            _ session: URLSession,
            task: URLSessionTask,
            willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest,
            completionHandler: @escaping @Sendable (URLRequest?) -> Void
        ) {
            completionHandler(nil)
        }

        func urlSession(
            _ session: URLSession,
            task: URLSessionTask,
            didSendBodyData bytesSent: Int64,
            totalBytesSent: Int64,
            totalBytesExpectedToSend: Int64
        ) {
            guard totalBytesExpectedToSend > 0 else { return }
            let progress = min(1, max(0, Double(totalBytesSent) / Double(totalBytesExpectedToSend)))
            onProgress?(progress)
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
            let result: Result<HTTPURLResponse, Error>
            if let error {
                result = .failure(error)
            } else if let response = task.response as? HTTPURLResponse {
                result = .success(response)
            } else {
                result = .failure(URLError(.badServerResponse))
            }
            bridge.complete(result)
        }
    }
}

/// Ensures early completion during cancellation resumes the continuation exactly once.
final class CloudShareContinuationBridge: Sendable {
    private enum State {
        case pending
        case attached(CheckedContinuation<HTTPURLResponse, Error>)
        case completed(Result<HTTPURLResponse, Error>)
        case consumed
    }

    private let state = OSAllocatedUnfairLock<State>(initialState: .pending)

    func attach(_ continuation: CheckedContinuation<HTTPURLResponse, Error>) {
        let immediateResult = state.withLock { current -> Result<HTTPURLResponse, Error>? in
            switch current {
            case .pending:
                current = .attached(continuation)
                return nil
            case let .completed(result):
                current = .consumed
                return result
            case .attached, .consumed:
                return nil
            }
        }
        if let immediateResult {
            continuation.resume(with: immediateResult)
        }
    }

    func complete(_ result: Result<HTTPURLResponse, Error>) {
        let continuation = state.withLock { current -> CheckedContinuation<HTTPURLResponse, Error>? in
            switch current {
            case .pending:
                current = .completed(result)
                return nil
            case let .attached(pending):
                current = .consumed
                return pending
            case .completed, .consumed:
                return nil
            }
        }
        continuation?.resume(with: result)
    }
}

public final class CloudSharePersistence: Sendable {
    public static let maxHistoryCount = 50

    public let configurationURL: URL
    public let historyURL: URL

    public init(directory: URL = AppPaths.applicationSupport.appendingPathComponent("CloudShare", isDirectory: true)) {
        configurationURL = directory.appendingPathComponent("config.json", isDirectory: false)
        historyURL = directory.appendingPathComponent("history.json", isDirectory: false)
    }

    public func loadConfiguration() throws -> CloudShareConfiguration {
        do {
            let data = try Data(contentsOf: configurationURL)
            return try JSONDecoder().decode(CloudShareConfiguration.self, from: data)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return .default
        }
    }

    public func saveConfiguration(_ configuration: CloudShareConfiguration) throws {
        try writePrivateJSON(configuration, to: configurationURL)
    }

    public func loadHistory() throws -> [CloudShareHistoryEntry] {
        do {
            let data = try Data(contentsOf: historyURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode([CloudShareHistoryEntry].self, from: data)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return []
        }
    }

    public func saveHistory(_ entries: [CloudShareHistoryEntry]) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let trimmed = Array(entries.prefix(Self.maxHistoryCount))
        try writePrivateJSON(trimmed, to: historyURL, encoder: encoder)
    }

    private func writePrivateJSON<T: Encodable>(_ value: T, to url: URL, encoder: JSONEncoder = JSONEncoder()) throws {
        let manager = FileManager.default
        let directory = url.deletingLastPathComponent()
        try manager.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: NSNumber(value: 0o700)]
        )
        try manager.setAttributes([.posixPermissions: NSNumber(value: 0o700)], ofItemAtPath: directory.path)
        let data = try encoder.encode(value)
        try data.write(to: url, options: .atomic)
        try manager.setAttributes([.posixPermissions: NSNumber(value: 0o600)], ofItemAtPath: url.path)
    }
}

public struct S3CloudShareProvider: Sendable {
    private let transport: CloudShareHTTPTransport
    private let signer: AWSSigV4Signer
    private let now: @Sendable () -> Date

    public init(
        transport: CloudShareHTTPTransport = URLSessionCloudShareHTTPTransport(),
        signer: AWSSigV4Signer = AWSSigV4Signer(),
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.transport = transport
        self.signer = signer
        self.now = now
    }

    public func bucketURL(configuration: CloudShareConfiguration) throws -> URL {
        let endpoint = try CloudShareURLValidator.validateEndpointURL(configuration.s3EndpointURL)
        let bucket = try CloudShareURLValidator.validateBucketName(configuration.s3Bucket)
        guard var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false),
              let host = components.host
        else { throw CloudShareError.invalidEndpointURL }

        let basePath = components.percentEncodedPath
            .split(separator: "/", omittingEmptySubsequences: true)
            .map { segment -> String in
                let decoded = String(segment).removingPercentEncoding ?? String(segment)
                return AWSSigV4Signer.uriEncode(decoded, encodeSlash: true)
            }
            .joined(separator: "/")

        switch configuration.s3AddressingStyle {
        case .pathStyle:
            let encodedBucket = AWSSigV4Signer.uriEncode(bucket, encodeSlash: true)
            components.percentEncodedPath = basePath.isEmpty ? "/\(encodedBucket)/" : "/\(basePath)/\(encodedBucket)/"
        case .virtualHostedStyle:
            components.host = "\(bucket).\(host)"
            components.percentEncodedPath = basePath.isEmpty ? "/" : "/\(basePath)/"
        }

        guard let url = components.url else { throw CloudShareError.invalidEndpointURL }
        return url
    }

    public func objectURL(configuration: CloudShareConfiguration, key: String) throws -> URL {
        let validKey = try CloudShareURLValidator.validateExistingObjectKey(key)
        let root = try bucketURL(configuration: configuration)
        guard var components = URLComponents(url: root, resolvingAgainstBaseURL: false) else {
            throw CloudShareError.invalidEndpointURL
        }
        let encodedKey = validKey
            .split(separator: "/", omittingEmptySubsequences: false)
            .map { AWSSigV4Signer.uriEncode(String($0), encodeSlash: true) }
            .joined(separator: "/")
        let prefix = components.percentEncodedPath.hasSuffix("/")
            ? components.percentEncodedPath
            : components.percentEncodedPath + "/"
        components.percentEncodedPath = prefix + encodedKey
        guard let url = components.url else { throw CloudShareError.invalidEndpointURL }
        return url
    }

    public func shareURL(
        configuration: CloudShareConfiguration,
        credentials: AWSSigV4Signer.Credentials,
        objectKey: String,
        expiry: CloudShareExpiry,
        date: Date
    ) throws -> (url: URL, expiresAt: Date?) {
        let validKey = try CloudShareURLValidator.validateExistingObjectKey(objectKey)
        if let cdnBase = try CloudShareURLValidator.validatePublicCDNURL(configuration.s3PublicCDNURL) {
            guard var components = URLComponents(url: cdnBase, resolvingAgainstBaseURL: false) else {
                throw CloudShareError.invalidPublicCDNURL
            }
            let encodedBase = components.percentEncodedPath
                .split(separator: "/", omittingEmptySubsequences: true)
                .map { segment -> String in
                    let decoded = String(segment).removingPercentEncoding ?? String(segment)
                    return AWSSigV4Signer.uriEncode(decoded, encodeSlash: true)
                }
                .joined(separator: "/")
            let encodedKey = validKey
                .split(separator: "/", omittingEmptySubsequences: false)
                .map { AWSSigV4Signer.uriEncode(String($0), encodeSlash: true) }
                .joined(separator: "/")
            components.percentEncodedPath = encodedBase.isEmpty ? "/\(encodedKey)" : "/\(encodedBase)/\(encodedKey)"
            guard let url = components.url else { throw CloudShareError.invalidPublicCDNURL }
            return (url, nil)
        }
        let region = try CloudShareURLValidator.validateRegion(configuration.s3Region)
        let target = try objectURL(configuration: configuration, key: validKey)
        let signed = try signer.presignedURL(
            url: target,
            method: "GET",
            credentials: credentials,
            region: region,
            expiresInSeconds: expiry.seconds,
            date: date
        )
        return (signed, date.addingTimeInterval(TimeInterval(expiry.seconds)))
    }

    public func testConnection(
        configuration: CloudShareConfiguration,
        credentials: AWSSigV4Signer.Credentials,
        date: Date = Date()
    ) async throws {
        let region = try CloudShareURLValidator.validateRegion(configuration.s3Region)
        let url = try bucketURL(configuration: configuration)
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        let signed = try signer.signedRequest(
            for: request,
            credentials: credentials,
            region: region,
            payloadHash: AWSSigV4Signer.emptyPayloadHash,
            date: date
        )
        let response = try await transport.data(for: signed)
        try validateHTTPResponse(response)
    }

    public func upload(
        fileURL: URL,
        displayName: String,
        configuration: CloudShareConfiguration,
        credentials: AWSSigV4Signer.Credentials,
        expiry: CloudShareExpiry? = nil,
        uniqueToken: String = UUID().uuidString.prefix(8).lowercased(),
        date: Date? = nil,
        onProgress: @escaping @Sendable (Double) -> Void = { _ in }
    ) async throws -> CloudShareHistoryEntry {
        let values = try fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values.isRegularFile == true, FileManager.default.isReadableFile(atPath: fileURL.path) else {
            throw CloudShareError.fileUnavailable
        }
        let endpoint = try CloudShareURLValidator.validateEndpointURL(configuration.s3EndpointURL)
        _ = try CloudShareURLValidator.validatePublicCDNURL(configuration.s3PublicCDNURL)
        let region = try CloudShareURLValidator.validateRegion(configuration.s3Region)
        let bucket = try CloudShareURLValidator.validateBucketName(configuration.s3Bucket)
        let objectKey = try CloudShareURLValidator.buildObjectKey(
            prefix: configuration.s3KeyPrefix,
            fileName: displayName,
            uniqueToken: uniqueToken
        )
        let targetURL = try objectURL(configuration: configuration, key: objectKey)
        let payloadHash = try AWSSigV4Signer.sha256Hex(fileURL: fileURL)
        let contentType = UTType(filenameExtension: fileURL.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        let uploadDate = date ?? now()

        var request = URLRequest(url: targetURL)
        request.httpMethod = "PUT"
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        let signed = try signer.signedRequest(
            for: request,
            credentials: credentials,
            region: region,
            payloadHash: payloadHash,
            date: uploadDate
        )

        let response = try await transport.upload(for: signed, fromFile: fileURL, onProgress: onProgress)
        try validateHTTPResponse(response)

        // Sign the download URL after upload completion so slow uploads do not eat into its TTL.
        let completionDate = date ?? now()
        let link = try shareURL(
            configuration: configuration,
            credentials: credentials,
            objectKey: objectKey,
            expiry: expiry ?? configuration.defaultExpiry,
            date: completionDate
        )
        return CloudShareHistoryEntry(
            fileName: CloudShareURLValidator.sanitizeFileName(displayName),
            byteSize: Int64(values.fileSize ?? 0),
            provider: .s3,
            shareURL: link.url,
            createdAt: completionDate,
            expiresAt: link.expiresAt,
            objectKey: objectKey,
            bucket: bucket,
            endpointURL: endpoint.absoluteString,
            region: region,
            addressingStyle: configuration.s3AddressingStyle
        )
    }

    public func deleteObject(
        key: String,
        configuration: CloudShareConfiguration,
        credentials: AWSSigV4Signer.Credentials,
        date: Date = Date()
    ) async throws {
        let region = try CloudShareURLValidator.validateRegion(configuration.s3Region)
        let targetURL = try objectURL(configuration: configuration, key: key)
        var request = URLRequest(url: targetURL)
        request.httpMethod = "DELETE"
        let signed = try signer.signedRequest(
            for: request,
            credentials: credentials,
            region: region,
            payloadHash: AWSSigV4Signer.emptyPayloadHash,
            date: date
        )
        let response = try await transport.data(for: signed)
        try validateHTTPResponse(response)
    }

    private func validateHTTPResponse(_ response: HTTPURLResponse) throws {
        if (300...399).contains(response.statusCode) {
            throw CloudShareError.redirectBlocked
        }
        guard (200...299).contains(response.statusCode) else {
            throw CloudShareError.httpError(response.statusCode)
        }
    }
}

/// Stages a temporary ZIP archive for multi-file or directory shares and always removes it on exit.
public enum CloudShareArchiveStaging {
    public static func withPreparedFile<T>(
        urls: [URL],
        temporaryDirectory: URL = FileManager.default.temporaryDirectory,
        archive: @escaping @Sendable ([URL], URL) async throws -> Void,
        operation: @Sendable (URL, String) async throws -> T
    ) async throws -> T {
        guard let first = urls.first else { throw CloudShareError.fileUnavailable }
        let isDirectory = (try? first.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
        if urls.count == 1, !isDirectory {
            return try await operation(first, first.lastPathComponent)
        }

        let stagingDirectory = temporaryDirectory.appendingPathComponent("zisla-cloud-share-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(
            at: stagingDirectory,
            withIntermediateDirectories: false,
            attributes: [.posixPermissions: NSNumber(value: 0o700)]
        )
        defer { try? FileManager.default.removeItem(at: stagingDirectory) }

        let baseName = urls.count == 1
            ? first.deletingPathExtension().lastPathComponent
            : "Archive"
        let archiveName = CloudShareURLValidator.sanitizeFileName(baseName) + ".zip"
        let destination = stagingDirectory.appendingPathComponent(archiveName, isDirectory: false)
        try await archive(urls, destination)
        try Task.checkCancellation()
        return try await operation(destination, archiveName)
    }
}
