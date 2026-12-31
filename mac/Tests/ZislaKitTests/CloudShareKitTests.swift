import Foundation
import os
import Testing
@testable import ZislaKit

struct CloudShareKitTests {
    // Official AWS Signature Version 4 test vectors:
    // https://docs.aws.amazon.com/AmazonS3/latest/API/sig-v4-header-based-auth.html
    private static let awsCredentials = AWSSigV4Signer.Credentials(
        accessKeyID: "AKIAIOSFODNN7EXAMPLE",
        secretAccessKey: "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY"
    )
    private static let awsDate = Date(timeIntervalSince1970: 1_369_353_600) // 2013-05-24T00:00:00Z

    @Test func awsSigV4AuthorizationHeaderMatchesOfficialVector() throws {
        let signer = AWSSigV4Signer()
        let url = try #require(URL(string: "https://examplebucket.s3.amazonaws.com/test.txt"))
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("bytes=0-9", forHTTPHeaderField: "Range")

        let signed = try signer.signedRequest(
            for: request,
            credentials: Self.awsCredentials,
            region: "us-east-1",
            service: "s3",
            payloadHash: AWSSigV4Signer.emptyPayloadHash,
            date: Self.awsDate
        )

        let expected = "AWS4-HMAC-SHA256 "
            + "Credential=AKIAIOSFODNN7EXAMPLE/20130524/us-east-1/s3/aws4_request, "
            + "SignedHeaders=host;range;x-amz-content-sha256;x-amz-date, "
            + "Signature=f0e8bdb87c964420e857bd35b5d6ed310bd44f0170aba48dd91039c6036bdb41"
        #expect(signed.value(forHTTPHeaderField: "Authorization") == expected)
        #expect(signed.value(forHTTPHeaderField: "x-amz-date") == "20130524T000000Z")
        #expect(signed.value(forHTTPHeaderField: "Host") == "examplebucket.s3.amazonaws.com")
    }

    @Test func awsSigV4PresignedGETURLMatchesOfficialVector() throws {
        let signer = AWSSigV4Signer()
        let url = try #require(URL(string: "https://examplebucket.s3.amazonaws.com/test.txt"))

        let presigned = try signer.presignedURL(
            url: url,
            method: "GET",
            credentials: Self.awsCredentials,
            region: "us-east-1",
            service: "s3",
            expiresInSeconds: 86_400,
            payloadHash: AWSSigV4Signer.unsignedPayload,
            date: Self.awsDate
        )

        let expected = "https://examplebucket.s3.amazonaws.com/test.txt"
            + "?X-Amz-Algorithm=AWS4-HMAC-SHA256"
            + "&X-Amz-Credential=AKIAIOSFODNN7EXAMPLE%2F20130524%2Fus-east-1%2Fs3%2Faws4_request"
            + "&X-Amz-Date=20130524T000000Z"
            + "&X-Amz-Expires=86400"
            + "&X-Amz-SignedHeaders=host"
            + "&X-Amz-Signature=aeeed9bbccd4d02ee5c0109b86d86835f995330da4c265957d157751f604d404"
        #expect(presigned.absoluteString == expected)
    }

    @Test func awsSigV4LowercasesMixedCaseHostForSignedAndPresignedRequests() throws {
        let signer = AWSSigV4Signer()
        let mixedURL = try #require(URL(string: "https://ExampleBucket.S3.AmazonAWS.COM/test.txt"))
        var request = URLRequest(url: mixedURL)
        request.httpMethod = "GET"
        request.setValue("bytes=0-9", forHTTPHeaderField: "Range")

        let signed = try signer.signedRequest(
            for: request,
            credentials: Self.awsCredentials,
            region: "us-east-1",
            service: "s3",
            payloadHash: AWSSigV4Signer.emptyPayloadHash,
            date: Self.awsDate
        )
        #expect(signed.value(forHTTPHeaderField: "Host") == "examplebucket.s3.amazonaws.com")
        #expect(signed.value(forHTTPHeaderField: "Authorization")?.hasSuffix(
            "Signature=f0e8bdb87c964420e857bd35b5d6ed310bd44f0170aba48dd91039c6036bdb41"
        ) == true)

        let presigned = try signer.presignedURL(
            url: mixedURL,
            method: "GET",
            credentials: Self.awsCredentials,
            region: "us-east-1",
            service: "s3",
            expiresInSeconds: 86_400,
            payloadHash: AWSSigV4Signer.unsignedPayload,
            date: Self.awsDate
        )
        #expect(presigned.query?.contains(
            "X-Amz-Signature=aeeed9bbccd4d02ee5c0109b86d86835f995330da4c265957d157751f604d404"
        ) == true)
    }

    @Test func endpointAndCDNValidationEnforcesStrictHTTPS() throws {
        let valid = try CloudShareURLValidator.validateEndpointURL("https://account.r2.cloudflarestorage.com")
        #expect(valid.scheme == "https")
        let trimmedEndpoint = try CloudShareURLValidator.validateEndpointURL("  https://account.r2.cloudflarestorage.com\n")
        #expect(trimmedEndpoint.absoluteString == "https://account.r2.cloudflarestorage.com")
        #expect(try CloudShareURLValidator.validatePublicCDNURL("   ") == nil)
        let trimmedCDN = try CloudShareURLValidator.validatePublicCDNURL("\t https://files.example.com/static \n")
        #expect(trimmedCDN?.absoluteString == "https://files.example.com/static")

        let invalidURLs = [
            "http://example.com",
            "https://user:pass@example.com",
            "https://user@example.com",
            "https://example.com?foo=bar",
            "https://example.com#frag",
            "https://example.com/a/../b",
            "https://example.com/has space",
            "https://example.com:0",
            "https://example.com\nheader:bad",
            "ftp://example.com",
            "",
        ]
        for raw in invalidURLs {
            #expect(throws: CloudShareError.invalidEndpointURL) {
                _ = try CloudShareURLValidator.validateEndpointURL(raw)
            }
            if !raw.isEmpty {
                #expect(throws: CloudShareError.invalidPublicCDNURL) {
                    _ = try CloudShareURLValidator.validatePublicCDNURL(raw)
                }
            }
        }
    }

    @Test func objectKeyPrefixAndFileNameSanitizationBlocksTraversal() throws {
        #expect(try CloudShareURLValidator.sanitizeKeyPrefix("/team/2026/") == "team/2026")
        #expect(try CloudShareURLValidator.buildObjectKey(prefix: "shares/docs", fileName: "../sub\\file\u{0001}name.txt", uniqueToken: "abcd1234")
            == "shares/docs/abcd1234-__sub_file_name.txt")

        for badPrefix in ["../secret", "a/../b", "a\\b", "bad\u{0007}prefix", "./local"] {
            #expect(throws: CloudShareError.invalidObjectKey) {
                _ = try CloudShareURLValidator.sanitizeKeyPrefix(badPrefix)
            }
        }
        for badKey in ["", "/leading", "a/../b", "a\\b", "a//b", "bad\nkey"] {
            #expect(throws: CloudShareError.invalidObjectKey) {
                _ = try CloudShareURLValidator.validateExistingObjectKey(badKey)
            }
        }
        #expect(CloudShareURLValidator.sanitizeFileName(".../\\..\u{0000}") == "shared-file")
        #expect(CloudShareURLValidator.sanitizeFileName("...") == "shared-file")
    }

    @Test func s3UploadTestConnectionDeleteAndRedirectBlocking() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("cloud-share-s3-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent("hello.txt")
        let payload = Data("hello cloud share".utf8)
        try payload.write(to: fileURL)

        let transport = MockHTTPTransport(statusCodes: [200, 200, 204, 302])
        let provider = S3CloudShareProvider(transport: transport)
        let config = CloudShareConfiguration(
            provider: .s3,
            s3EndpointURL: "https://acct.r2.cloudflarestorage.com",
            s3Bucket: "my-bucket",
            s3Region: "auto",
            s3KeyPrefix: "shares",
            s3PublicCDNURL: "",
            s3AddressingStyle: .pathStyle,
            defaultExpiry: .oneHour
        )

        try await provider.testConnection(configuration: config, credentials: Self.awsCredentials, date: Self.awsDate)
        let entry = try await provider.upload(
            fileURL: fileURL,
            displayName: "hello.txt",
            configuration: config,
            credentials: Self.awsCredentials,
            expiry: .fifteenMinutes,
            uniqueToken: "deadbeef",
            date: Self.awsDate
        )
        #expect(entry.objectKey == "shares/deadbeef-hello.txt")
        #expect(entry.bucket == "my-bucket")
        #expect(entry.shareURL.absoluteString.contains("X-Amz-Expires=900"))
        #expect(entry.shareURL.absoluteString.contains("X-Amz-Signature="))
        #expect(!entry.shareURL.absoluteString.contains(Self.awsCredentials.secretAccessKey))
        #expect(entry.expiresAt == Self.awsDate.addingTimeInterval(900))

        try await provider.deleteObject(key: try #require(entry.objectKey), configuration: config, credentials: Self.awsCredentials, date: Self.awsDate)

        await #expect(throws: CloudShareError.redirectBlocked) {
            try await provider.testConnection(configuration: config, credentials: Self.awsCredentials, date: Self.awsDate)
        }

        let requests = transport.recordedRequests
        #expect(requests.map(\.httpMethod) == ["HEAD", "PUT", "DELETE", "HEAD"])
        #expect(requests[1].value(forHTTPHeaderField: "x-amz-content-sha256") == AWSSigV4Signer.sha256Hex(payload))
        #expect(requests[1].value(forHTTPHeaderField: "Authorization")?.hasPrefix("AWS4-HMAC-SHA256 ") == true)
    }

    @Test func s3CustomCDNAndVirtualHostedAddressing() throws {
        let provider = S3CloudShareProvider(transport: MockHTTPTransport(statusCodes: []))
        let config = CloudShareConfiguration(
            provider: .s3,
            s3EndpointURL: "https://s3.us-west-2.amazonaws.com",
            s3Bucket: "assets",
            s3Region: "us-west-2",
            s3PublicCDNURL: "https://cdn.example.com/public",
            s3AddressingStyle: .virtualHostedStyle
        )
        #expect(try provider.bucketURL(configuration: config).absoluteString == "https://assets.s3.us-west-2.amazonaws.com/")
        let share = try provider.shareURL(
            configuration: config,
            credentials: Self.awsCredentials,
            objectKey: "folder/report.pdf",
            expiry: .twentyFourHours,
            date: Self.awsDate
        )
        #expect(share.url.absoluteString == "https://cdn.example.com/public/folder/report.pdf")
        #expect(share.expiresAt == nil)
    }

    @Test func persistenceNeverContainsSecrets() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("cloud-share-persist-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let persistence = CloudSharePersistence(directory: tempDir)
        let config = CloudShareConfiguration(
            provider: .s3,
            s3EndpointURL: "https://acct.r2.cloudflarestorage.com",
            s3Bucket: "private-bucket",
            s3Region: "auto"
        )
        let entry = CloudShareHistoryEntry(
            fileName: "doc.pdf",
            byteSize: 42,
            provider: .s3,
            shareURL: try #require(URL(string: "https://cdn.example.com/doc.pdf")),
            createdAt: Self.awsDate,
            expiresAt: nil,
            objectKey: "abc-doc.pdf",
            bucket: "private-bucket"
        )
        try persistence.saveConfiguration(config)
        try persistence.saveHistory([entry])

        let configText = try String(contentsOf: persistence.configurationURL, encoding: .utf8)
        let historyText = try String(contentsOf: persistence.historyURL, encoding: .utf8)
        for text in [configText, historyText] {
            #expect(!text.localizedCaseInsensitiveContains("secret"))
            #expect(!text.localizedCaseInsensitiveContains("accessKey"))
            #expect(!text.contains(Self.awsCredentials.secretAccessKey))
            #expect(!text.contains(Self.awsCredentials.accessKeyID))
        }
        #expect(try persistence.loadConfiguration() == config)
        #expect(try persistence.loadHistory() == [entry])
    }

    @Test func archiveStagingCleansUpOnSuccessFailureAndCancellation() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("cloud-share-zip-\(UUID().uuidString)", isDirectory: true)
        let tempDir = root.appendingPathComponent("staging", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let first = root.appendingPathComponent("a.txt")
        let second = root.appendingPathComponent("b.txt")
        try Data("a".utf8).write(to: first)
        try Data("b".utf8).write(to: second)

        let capturedPath = OSAllocatedUnfairLock<URL?>(initialState: nil)
        let name = try await CloudShareArchiveStaging.withPreparedFile(
            urls: [first, second],
            temporaryDirectory: tempDir,
            archive: { _, destination in
                try Data("zip".utf8).write(to: destination)
            }
        ) { prepared, displayName in
            capturedPath.withLock { $0 = prepared }
            #expect(FileManager.default.fileExists(atPath: prepared.path))
            return displayName
        }
        #expect(name == "Archive.zip")
        let successDir = try #require(capturedPath.withLock { $0?.deletingLastPathComponent() })
        #expect(!FileManager.default.fileExists(atPath: successDir.path))

        await #expect(throws: CloudShareError.archiveFailed("disk full")) {
            try await CloudShareArchiveStaging.withPreparedFile(
                urls: [first, second],
                temporaryDirectory: tempDir,
                archive: { _, destination in
                    try Data("partial".utf8).write(to: destination)
                    throw CloudShareError.archiveFailed("disk full")
                }
            ) { _, _ in "" }
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: tempDir.path).isEmpty)

        await #expect(throws: CancellationError.self) {
            try await CloudShareArchiveStaging.withPreparedFile(
                urls: [first, second],
                temporaryDirectory: tempDir,
                archive: { _, destination in
                    try Data("zip".utf8).write(to: destination)
                }
            ) { _, _ in
                throw CancellationError()
            }
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: tempDir.path).isEmpty)
    }

    @Test func s3UploadValidatesCDNBeforePUTAndStoresDestinationIdentity() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("cloud-share-cdn-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent("item.txt")
        try Data("payload".utf8).write(to: fileURL)

        let badTransport = MockHTTPTransport(statusCodes: [200])
        let badProvider = S3CloudShareProvider(transport: badTransport)
        let badConfig = CloudShareConfiguration(
            provider: .s3,
            s3EndpointURL: "https://acct.r2.cloudflarestorage.com",
            s3Bucket: "my-bucket",
            s3Region: "auto",
            s3PublicCDNURL: "http://insecure.example.com"
        )
        await #expect(throws: CloudShareError.invalidPublicCDNURL) {
            _ = try await badProvider.upload(
                fileURL: fileURL,
                displayName: "item.txt",
                configuration: badConfig,
                credentials: Self.awsCredentials,
                uniqueToken: "abcd1234"
            )
        }
        #expect(badTransport.recordedRequests.isEmpty)

        let okTransport = MockHTTPTransport(statusCodes: [200])
        let okProvider = S3CloudShareProvider(transport: okTransport)
        let okConfig = CloudShareConfiguration(
            provider: .s3,
            s3EndpointURL: "https://acct.r2.cloudflarestorage.com",
            s3Bucket: "my-bucket",
            s3Region: "auto",
            s3AddressingStyle: .virtualHostedStyle
        )
        let entry = try await okProvider.upload(
            fileURL: fileURL,
            displayName: "item.txt",
            configuration: okConfig,
            credentials: Self.awsCredentials,
            uniqueToken: "abcd1234",
            date: Self.awsDate
        )
        #expect(entry.endpointURL == "https://acct.r2.cloudflarestorage.com")
        #expect(entry.region == "auto")
        #expect(entry.addressingStyle == .virtualHostedStyle)
        #expect(entry.bucket == "my-bucket")
    }

    @Test func s3UploadUsesCompletionClockForPresignedExpiry() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("cloud-share-clock-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent("video.mp4")
        try Data("video".utf8).write(to: fileURL)

        let start = Self.awsDate // 2013-05-24T00:00:00Z
        let completion = start.addingTimeInterval(120) // 2013-05-24T00:02:00Z
        let ticks = OSAllocatedUnfairLock(initialState: [start, completion])
        let transport = MockHTTPTransport(statusCodes: [200])
        let provider = S3CloudShareProvider(
            transport: transport,
            now: { ticks.withLock { $0.isEmpty ? completion : $0.removeFirst() } }
        )
        let config = CloudShareConfiguration(
            provider: .s3,
            s3EndpointURL: "https://acct.r2.cloudflarestorage.com",
            s3Bucket: "my-bucket",
            s3Region: "auto"
        )

        let entry = try await provider.upload(
            fileURL: fileURL,
            displayName: "video.mp4",
            configuration: config,
            credentials: Self.awsCredentials,
            expiry: .fifteenMinutes,
            uniqueToken: "beef1234"
        )
        let putDate = transport.recordedRequests.first?.value(forHTTPHeaderField: "x-amz-date")
        #expect(putDate == "20130524T000000Z")
        #expect(entry.shareURL.absoluteString.contains("X-Amz-Date=20130524T000200Z"))
        #expect(entry.createdAt == completion)
        #expect(entry.expiresAt == completion.addingTimeInterval(900))
    }

    @Test func continuationBridgeHandlesEarlyAndDuplicateCompletionOnce() async throws {
        let okResponse = HTTPURLResponse(
            url: try #require(URL(string: "https://example.com")),
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: nil
        )!

        // Early completion before attach must still resume immediately and ignore duplicates.
        let earlyBridge = CloudShareContinuationBridge()
        earlyBridge.complete(.success(okResponse))
        earlyBridge.complete(.failure(URLError(.cancelled)))
        let earlyResult = try await withCheckedThrowingContinuation { continuation in
            earlyBridge.attach(continuation)
        }
        #expect(earlyResult.statusCode == 200)

        // Normal attach-then-complete also ignores subsequent duplicate completions.
        let normalBridge = CloudShareContinuationBridge()
        await #expect(throws: URLError.self) {
            _ = try await withCheckedThrowingContinuation { continuation in
                normalBridge.attach(continuation)
                normalBridge.complete(.failure(URLError(.timedOut)))
                normalBridge.complete(.success(okResponse))
            }
        }
    }

    @Test func iCloudProviderHandlesCollisionsAndUnavailableFallbacks() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("cloud-share-icloud-\(UUID().uuidString)", isDirectory: true)
        let folder = root.appendingPathComponent("iCloudFolder", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let source = root.appendingPathComponent("notes.txt")
        try Data("notes".utf8).write(to: source)
        let existing = folder.appendingPathComponent("notes.txt")
        try Data("old".utf8).write(to: existing)

        let unavailable = ICloudDriveShareProvider(files: MockICloudFileOperations(available: false, ubiquitous: true))
        let unavailableStarted = OSAllocatedUnfairLock(initialState: false)
        await #expect(throws: CloudShareError.iCloudUnavailable) {
            _ = try await unavailable.share(
                fileURL: source,
                displayName: "notes.txt",
                targetFolderURL: folder,
                onUploadStarted: { unavailableStarted.withLock { $0 = true } }
            )
        }
        #expect(!unavailableStarted.withLock { $0 })

        let notSynced = ICloudDriveShareProvider(files: MockICloudFileOperations(available: true, ubiquitous: false))
        await #expect(throws: CloudShareError.iCloudFolderNotSynced) {
            _ = try await notSynced.share(fileURL: source, displayName: "notes.txt", targetFolderURL: folder)
        }

        let expiry = Self.awsDate.addingTimeInterval(3600)
        let expectedURL = try #require(URL(string: "https://www.icloud.com/share/test-token"))
        let pollSequence = OSAllocatedUnfairLock(initialState: [false, false, true])
        let polls = OSAllocatedUnfairLock(initialState: 0)
        let uploadStartedCalls = OSAllocatedUnfairLock(initialState: 0)
        let ops = MockICloudFileOperations(
            available: true,
            ubiquitous: true,
            uploadedHandler: { pollSequence.withLock { $0.isEmpty ? true : $0.removeFirst() } },
            publishResult: .success((expectedURL, expiry))
        )
        let provider = ICloudDriveShareProvider(
            files: ops,
            uploadPollInterval: .zero,
            uploadTimeout: .seconds(5),
            waitForPoll: { _ in polls.withLock { $0 += 1 } }
        )
        let entry = try await provider.share(
            fileURL: source,
            displayName: "notes.txt",
            targetFolderURL: folder,
            date: Self.awsDate,
            onUploadStarted: { uploadStartedCalls.withLock { $0 += 1 } }
        )
        #expect(uploadStartedCalls.withLock { $0 } == 1)
        #expect(polls.withLock { $0 } == 2)
        #expect(entry.fileName == "notes-2.txt")
        #expect(entry.provider == .iCloudDrive)
        #expect(entry.shareURL == expectedURL)
        #expect(entry.expiresAt == expiry)
        #expect(FileManager.default.fileExists(atPath: folder.appendingPathComponent("notes-2.txt").path))

        // Failure to publish removes the newly copied file (notes-3.txt).
        let failingOps = MockICloudFileOperations(
            available: true,
            ubiquitous: true,
            uploadedHandler: { true },
            publishResult: .failure(CocoaError(.featureUnsupported))
        )
        let failingProvider = ICloudDriveShareProvider(files: failingOps, waitForPoll: { _ in })
        do {
            _ = try await failingProvider.share(fileURL: source, displayName: "notes.txt", targetFolderURL: folder, date: Self.awsDate)
            Issue.record("Expected publish failure")
        } catch let error as CloudShareError {
            if case .iCloudPublishFailed = error {
                #expect(!FileManager.default.fileExists(atPath: folder.appendingPathComponent("notes-3.txt").path))
            } else {
                Issue.record("Unexpected CloudShareError: \(error)")
            }
        }

        // Timeout waiting for upload also removes the newly copied file.
        let neverUploaded = MockICloudFileOperations(available: true, ubiquitous: true, uploadedHandler: { false })
        let timeoutProvider = ICloudDriveShareProvider(
            files: neverUploaded,
            uploadPollInterval: .zero,
            uploadTimeout: .zero,
            waitForPoll: { _ in }
        )
        await #expect(throws: CloudShareError.iCloudUploadTimedOut) {
            _ = try await timeoutProvider.share(fileURL: source, displayName: "notes.txt", targetFolderURL: folder, date: Self.awsDate)
        }
        #expect(!FileManager.default.fileExists(atPath: folder.appendingPathComponent("notes-3.txt").path))
    }
}

private final class MockHTTPTransport: CloudShareHTTPTransport, Sendable {
    private let state: OSAllocatedUnfairLock<(statusCodes: [Int], requests: [URLRequest])>

    init(statusCodes: [Int]) {
        state = OSAllocatedUnfairLock(initialState: (statusCodes, []))
    }

    var recordedRequests: [URLRequest] {
        state.withLock { $0.requests }
    }

    func data(for request: URLRequest) async throws -> HTTPURLResponse {
        nextResponse(for: request)
    }

    func upload(
        for request: URLRequest,
        fromFile fileURL: URL,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> HTTPURLResponse {
        onProgress(1.0)
        return nextResponse(for: request)
    }

    private func nextResponse(for request: URLRequest) -> HTTPURLResponse {
        let code = state.withLock { state -> Int in
            state.requests.append(request)
            return state.statusCodes.isEmpty ? 200 : state.statusCodes.removeFirst()
        }
        return HTTPURLResponse(
            url: request.url ?? URL(string: "https://example.com")!,
            statusCode: code,
            httpVersion: "HTTP/1.1",
            headerFields: nil
        )!
    }
}

private struct MockICloudFileOperations: ICloudDriveFileOperations, Sendable {
    let available: Bool
    let ubiquitous: Bool
    var uploadedHandler: @Sendable () -> Bool = { true }
    var publishResult: Result<(URL, Date?), Error> = .failure(CocoaError(.featureUnsupported))

    var isICloudAvailable: Bool { available }

    func isUbiquitousItem(at url: URL) -> Bool { ubiquitous }

    func isItemUploaded(at url: URL) -> Bool { uploadedHandler() }

    func fileExists(atPath path: String) -> Bool {
        FileManager.default.fileExists(atPath: path)
    }

    func copyItem(at srcURL: URL, to dstURL: URL) throws {
        try FileManager.default.copyItem(at: srcURL, to: dstURL)
    }

    func removeItem(at url: URL) throws {
        try FileManager.default.removeItem(at: url)
    }

    func urlForPublishingUbiquitousItem(
        at url: URL,
        expiration outDate: AutoreleasingUnsafeMutablePointer<NSDate?>?
    ) throws -> URL {
        let value = try publishResult.get()
        outDate?.pointee = value.1 as NSDate?
        return value.0
    }
}
