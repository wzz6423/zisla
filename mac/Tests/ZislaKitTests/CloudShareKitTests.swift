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
        #expect(requests[0].url?.absoluteString == "https://acct.r2.cloudflarestorage.com/my-bucket")
        #expect(requests[1].value(forHTTPHeaderField: "x-amz-content-sha256") == AWSSigV4Signer.sha256Hex(payload))
        #expect(requests[1].value(forHTTPHeaderField: "Authorization")?.hasPrefix("AWS4-HMAC-SHA256 ") == true)
    }

    @Test func awsSigV4StripsStaleAuthorizationHeaderAndHonorsHashCancellation() throws {
        let signer = AWSSigV4Signer()
        let url = try #require(URL(string: "https://examplebucket.s3.amazonaws.com/test.txt"))
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("bytes=0-9", forHTTPHeaderField: "Range")
        request.setValue("Bearer stale-token", forHTTPHeaderField: "authorization")

        let signed = try signer.signedRequest(
            for: request,
            credentials: Self.awsCredentials,
            region: "us-east-1",
            service: "s3",
            payloadHash: AWSSigV4Signer.emptyPayloadHash,
            date: Self.awsDate
        )
        #expect(signed.value(forHTTPHeaderField: "Authorization")?.contains("SignedHeaders=host;range;x-amz-content-sha256;x-amz-date") == true)
        #expect(signed.value(forHTTPHeaderField: "Authorization")?.hasSuffix("Signature=f0e8bdb87c964420e857bd35b5d6ed310bd44f0170aba48dd91039c6036bdb41") == true)

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("cloud-share-hash-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let fileURL = tempDir.appendingPathComponent("chunk.bin")
        try Data(repeating: 0xAB, count: 4096).write(to: fileURL)
        #expect(throws: CancellationError.self) {
            _ = try AWSSigV4Signer.sha256Hex(fileURL: fileURL, shouldCancel: { true })
        }
    }

    @Test func s3AddressingNormalizationRejectsIPAndUnderscoreInVirtualHostedStyle() throws {
        let provider = S3CloudShareProvider(transport: MockHTTPTransport(statusCodes: []))
        let r2TrailingBucket = CloudShareConfiguration(
            provider: .s3,
            s3EndpointURL: "https://acct.r2.cloudflarestorage.com/my-bucket",
            s3Bucket: "my-bucket",
            s3Region: "auto",
            s3AddressingStyle: .pathStyle
        )
        #expect(try provider.bucketURL(configuration: r2TrailingBucket, trailingSlash: false).absoluteString
            == "https://acct.r2.cloudflarestorage.com/my-bucket")
        #expect(try provider.objectURL(configuration: r2TrailingBucket, key: "a.txt").absoluteString
            == "https://acct.r2.cloudflarestorage.com/my-bucket/a.txt")

        let alreadyVirtual = CloudShareConfiguration(
            provider: .s3,
            s3EndpointURL: "https://assets.s3.us-west-2.amazonaws.com",
            s3Bucket: "assets",
            s3Region: "us-west-2",
            s3AddressingStyle: .virtualHostedStyle
        )
        #expect(try provider.bucketURL(configuration: alreadyVirtual).absoluteString
            == "https://assets.s3.us-west-2.amazonaws.com/")

        for badConfig in [
            CloudShareConfiguration(provider: .s3, s3EndpointURL: "https://127.0.0.1:9000", s3Bucket: "assets", s3Region: "us-east-1", s3AddressingStyle: .virtualHostedStyle),
            CloudShareConfiguration(provider: .s3, s3EndpointURL: "https://[::1]:9000", s3Bucket: "assets", s3Region: "us-east-1", s3AddressingStyle: .virtualHostedStyle),
            CloudShareConfiguration(provider: .s3, s3EndpointURL: "https://s3.us-west-2.amazonaws.com", s3Bucket: "bad_bucket", s3Region: "us-west-2", s3AddressingStyle: .virtualHostedStyle),
        ] {
            #expect(throws: CloudShareError.virtualHostedStyleUnsupported) {
                _ = try provider.bucketURL(configuration: badConfig)
            }
        }
    }

    @Test func configurationDecoderSupportsPartialLegacyPayloads() throws {
        let partial = Data(#"{"provider":"iCloudDrive","s3Bucket":"legacy"}"#.utf8)
        let decoded = try JSONDecoder().decode(CloudShareConfiguration.self, from: partial)
        #expect(decoded.provider == .iCloudDrive)
        #expect(decoded.s3Bucket == "legacy")
        #expect(decoded.s3Region == "auto")
        #expect(decoded.s3AddressingStyle == .pathStyle)
        #expect(decoded.defaultExpiry == .twentyFourHours)
    }

    @Test func s3XMLErrorParserAndRegionHintsProduceActionableErrors() async throws {
        let xml = Data(#"<Error><Code>PermanentRedirect</Code><Message>Use the right region</Message></Error>"#.utf8)
        let transport = MockHTTPTransport(
            responses: [(301, xml, ["x-amz-bucket-region": "eu-central-1"]), (403, Data(#"<Error><Code>AccessDenied</Code><Message>Access Denied</Message></Error>"#.utf8), [:])]
        )
        let provider = S3CloudShareProvider(transport: transport)
        let config = CloudShareConfiguration(
            provider: .s3,
            s3EndpointURL: "https://s3.us-east-1.amazonaws.com",
            s3Bucket: "my-bucket",
            s3Region: "us-east-1"
        )
        do {
            try await provider.testConnection(configuration: config, credentials: Self.awsCredentials, date: Self.awsDate)
            Issue.record("Expected 301 region error")
        } catch let CloudShareError.httpError(status, detail) {
            #expect(status == 301)
            #expect(detail?.contains("PermanentRedirect") == true)
            #expect(detail?.contains("eu-central-1") == true)
        }
        do {
            try await provider.testConnection(configuration: config, credentials: Self.awsCredentials, date: Self.awsDate)
            Issue.record("Expected 403 error")
        } catch let CloudShareError.httpError(status, detail) {
            #expect(status == 403)
            #expect(detail?.contains("AccessDenied") == true)
            #expect(detail?.contains("PutObject") == true)
        }
    }

    @Test func archiveStagingResolvesSymlinksAndPreservesDottedDirectoryNames() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("cloud-share-sym-\(UUID().uuidString)", isDirectory: true)
        let tempDir = root.appendingPathComponent("staging", isDirectory: true)
        let realDir = root.appendingPathComponent("Release v1.2.3", isDirectory: true)
        let symlinkDir = root.appendingPathComponent("LinkToRelease v1.2.3", isDirectory: true)
        let realFile = root.appendingPathComponent("actual.txt")
        let symlinkFile = root.appendingPathComponent("display.txt")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: realDir, withIntermediateDirectories: true)
        try Data("inside".utf8).write(to: realDir.appendingPathComponent("note.txt"))
        try Data("payload".utf8).write(to: realFile)
        try FileManager.default.createSymbolicLink(at: symlinkDir, withDestinationURL: realDir)
        try FileManager.default.createSymbolicLink(at: symlinkFile, withDestinationURL: realFile)
        defer { try? FileManager.default.removeItem(at: root) }

        let dirName = try await CloudShareArchiveStaging.withPreparedFile(
            urls: [symlinkDir],
            temporaryDirectory: tempDir,
            archive: { sources, destination in
                #expect(sources[0].standardizedFileURL == realDir.resolvingSymlinksInPath().standardizedFileURL)
                try Data("zip".utf8).write(to: destination)
            }
        ) { _, displayName in
            displayName
        }
        #expect(dirName == "LinkToRelease v1.2.3.zip")

        let (resolvedFile, fileName) = try await CloudShareArchiveStaging.withPreparedFile(
            urls: [symlinkFile],
            temporaryDirectory: tempDir,
            archive: { _, _ in Issue.record("Single symlinked file should not zip") }
        ) { prepared, displayName in
            (prepared, displayName)
        }
        #expect(resolvedFile.standardizedFileURL == realFile.resolvingSymlinksInPath().standardizedFileURL)
        #expect(fileName == "display.txt")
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
        earlyBridge.complete(.success(CloudShareHTTPResponse(httpResponse: okResponse)))
        earlyBridge.complete(.failure(URLError(.cancelled)))
        let earlyResult = try await withCheckedThrowingContinuation { continuation in
            earlyBridge.attach(continuation)
        }
        #expect(earlyResult.httpResponse.statusCode == 200)

        // Normal attach-then-complete also ignores subsequent duplicate completions.
        let normalBridge = CloudShareContinuationBridge()
        await #expect(throws: URLError.self) {
            _ = try await withCheckedThrowingContinuation { continuation in
                normalBridge.attach(continuation)
                normalBridge.complete(.failure(URLError(.timedOut)))
                normalBridge.complete(.success(CloudShareHTTPResponse(httpResponse: okResponse)))
            }
        }
    }

    @Test func iCloudProviderFailsImmediatelyOnUploadError() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("cloud-share-icerr-\(UUID().uuidString)", isDirectory: true)
        let folder = root.appendingPathComponent("iCloudFolder", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let source = root.appendingPathComponent("notes.txt")
        try Data("notes".utf8).write(to: source)

        let ops = MockICloudFileOperations(
            available: true,
            ubiquitous: true,
            uploadStateHandler: { .failed("Quota exceeded") }
        )
        let provider = ICloudDriveShareProvider(
            files: ops,
            uploadPollInterval: .zero,
            uploadTimeout: .seconds(5),
            waitForPoll: { _ in Issue.record("Should fail immediately without polling") }
        )
        await #expect(throws: CloudShareError.iCloudUploadFailed("Quota exceeded")) {
            _ = try await provider.share(fileURL: source, displayName: "notes.txt", targetFolderURL: folder)
        }
        #expect(!FileManager.default.fileExists(atPath: folder.appendingPathComponent("notes.txt").path))
    }

    @Test func loopbackS3EndToEndVerifiesHeadPutPresignedGetAndDelete() async throws {
        let server = try LoopbackS3Server(
            credentials: Self.awsCredentials,
            region: "us-east-1"
        )
        defer { server.stop() }

        let root = FileManager.default.temporaryDirectory.appendingPathComponent("cloud-share-e2e-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let fileName = "报告 2026+final (1).txt"
        let payload = Data("Loopback S3 E2E payload — 日本語/中文/ASCII".utf8)
        let fileURL = root.appendingPathComponent(fileName)
        try payload.write(to: fileURL)

        let transport = URLSessionCloudShareHTTPTransport()
        let signer = AWSSigV4Signer()
        let bucket = "e2e-bucket"
        let key = "team/2026/cafebabe-\(fileName)"
        let encodedKey = key
            .split(separator: "/", omittingEmptySubsequences: false)
            .map { AWSSigV4Signer.uriEncode(String($0), encodeSlash: true) }
            .joined(separator: "/")

        // 1. Real URLSession HEAD /<bucket> without trailing slash, verified by loopback server.
        let headURL = server.baseURL.appendingPathComponent(bucket, isDirectory: false)
        var headRequest = URLRequest(url: headURL)
        headRequest.httpMethod = "HEAD"
        let signedHead = try signer.signedRequest(
            for: headRequest,
            credentials: Self.awsCredentials,
            region: "us-east-1",
            payloadHash: AWSSigV4Signer.emptyPayloadHash,
            date: Self.awsDate
        )
        let headOK = try await transport.data(for: signedHead)
        #expect(headOK.httpResponse.statusCode == 200)
        #expect(server.recordedRequests.last?.method == "HEAD")
        #expect(server.recordedRequests.last?.rawTarget == "/\(bucket)")

        // 2a. Real URLSession HEAD 403 (no body per RFC 9110) with x-amz-bucket-region header.
        server.nextErrorOverride = (403, Data(), ["x-amz-bucket-region": "eu-central-1"])
        let headForbidden = try await transport.data(for: signedHead)
        #expect(headForbidden.httpResponse.statusCode == 403)
        #expect(headForbidden.httpResponse.value(forHTTPHeaderField: "x-amz-bucket-region") == "eu-central-1")

        // 2b. Real URLSessionDataDelegate collects XML error body on PUT 403 and parses Code/Message.
        let objectURL = try #require(URL(string: "\(server.baseURL.absoluteString)/\(bucket)/\(encodedKey)"))
        var putRequest = URLRequest(url: objectURL)
        putRequest.httpMethod = "PUT"
        putRequest.setValue("text/plain", forHTTPHeaderField: "Content-Type")
        let payloadHash = try AWSSigV4Signer.sha256Hex(fileURL: fileURL)
        let signedPut = try signer.signedRequest(
            for: putRequest,
            credentials: Self.awsCredentials,
            region: "us-east-1",
            payloadHash: payloadHash,
            date: Date()
        )
        server.nextErrorOverride = (
            403,
            Data(#"<Error><Code>AccessDenied</Code><Message>Access Denied</Message></Error>"#.utf8),
            [:]
        )
        let putForbidden = try await transport.upload(for: signedPut, fromFile: fileURL) { _ in }
        #expect(putForbidden.httpResponse.statusCode == 403)
        let parsedXML = S3XMLErrorParser.parse(putForbidden.body)
        #expect(parsedXML?.code == "AccessDenied")
        #expect(parsedXML?.message == "Access Denied")

        // 3. Real streaming uploadTask PUT with CJK + space + '+' + '(' filename, progress callback, and SigV4 check.
        let progressValues = OSAllocatedUnfairLock<[Double]>(initialState: [])
        let putResponse = try await transport.upload(for: signedPut, fromFile: fileURL) { value in
            progressValues.withLock { $0.append(value) }
        }
        #expect(putResponse.httpResponse.statusCode == 200)
        #expect(progressValues.withLock { !$0.isEmpty && $0.last == 1.0 })
        #expect(server.recordedRequests.last?.method == "PUT")
        #expect(server.recordedRequests.last?.headers["x-amz-content-sha256"] == payloadHash)

        // 4. Real URLSession.shared GET against presigned URL returns exact uploaded bytes after server verifies query SigV4.
        let presigned = try signer.presignedURL(
            url: objectURL,
            method: "GET",
            credentials: Self.awsCredentials,
            region: "us-east-1",
            expiresInSeconds: 900,
            date: Date()
        )
        let (downloaded, getResponse) = try await URLSession.shared.data(from: presigned)
        #expect((getResponse as? HTTPURLResponse)?.statusCode == 200)
        #expect(downloaded == payload)

        // 5. Real URLSession DELETE removes object from loopback server.
        var deleteRequest = URLRequest(url: objectURL)
        deleteRequest.httpMethod = "DELETE"
        let signedDelete = try signer.signedRequest(
            for: deleteRequest,
            credentials: Self.awsCredentials,
            region: "us-east-1",
            payloadHash: AWSSigV4Signer.emptyPayloadHash,
            date: Date()
        )
        let deleteResponse = try await transport.data(for: signedDelete)
        #expect(deleteResponse.httpResponse.statusCode == 204)
        #expect(server.storedObjectCount == 0)

        // 6. Verify detached cleanup DELETE succeeds even when initiated inside an already-cancelled Task.
        let putAgain = try await transport.upload(for: signedPut, fromFile: fileURL) { _ in }
        #expect(putAgain.httpResponse.statusCode == 200)
        #expect(server.storedObjectCount == 1)
        let cancelledTask = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            let detached = Task.detached {
                try await transport.data(for: signedDelete)
            }
            return try await detached.value
        }
        let cleanupResponse = try await cancelledTask.value
        #expect(cleanupResponse.httpResponse.statusCode == 204)
        #expect(server.storedObjectCount == 0)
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
    private let state: OSAllocatedUnfairLock<(responses: [(Int, Data, [String: String])], requests: [URLRequest])>

    init(statusCodes: [Int]) {
        let responses = statusCodes.map { ($0, Data(), [String: String]()) }
        state = OSAllocatedUnfairLock(initialState: (responses, []))
    }

    init(responses: [(Int, Data, [String: String])]) {
        state = OSAllocatedUnfairLock(initialState: (responses, []))
    }

    var recordedRequests: [URLRequest] {
        state.withLock { $0.requests }
    }

    func data(for request: URLRequest) async throws -> CloudShareHTTPResponse {
        nextResponse(for: request)
    }

    func upload(
        for request: URLRequest,
        fromFile fileURL: URL,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> CloudShareHTTPResponse {
        onProgress(1.0)
        return nextResponse(for: request)
    }

    private func nextResponse(for request: URLRequest) -> CloudShareHTTPResponse {
        let entry = state.withLock { state -> (Int, Data, [String: String]) in
            state.requests.append(request)
            return state.responses.isEmpty ? (200, Data(), [:]) : state.responses.removeFirst()
        }
        let response = HTTPURLResponse(
            url: request.url ?? URL(string: "https://example.com")!,
            statusCode: entry.0,
            httpVersion: "HTTP/1.1",
            headerFields: entry.2
        )!
        return CloudShareHTTPResponse(httpResponse: response, body: entry.1)
    }
}

private struct MockICloudFileOperations: ICloudDriveFileOperations, Sendable {
    let available: Bool
    let ubiquitous: Bool
    var uploadedHandler: @Sendable () -> Bool = { true }
    var uploadStateHandler: (@Sendable () -> ICloudItemUploadState)?
    var publishResult: Result<(URL, Date?), Error> = .failure(CocoaError(.featureUnsupported))

    var isICloudAvailable: Bool { available }

    func isUbiquitousItem(at url: URL) -> Bool { ubiquitous }

    func isItemUploaded(at url: URL) -> Bool {
        if let uploadStateHandler { return uploadStateHandler() == .uploaded }
        return uploadedHandler()
    }

    func uploadState(at url: URL) -> ICloudItemUploadState {
        if let uploadStateHandler { return uploadStateHandler() }
        return uploadedHandler() ? .uploaded : .pending
    }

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

/// Minimal loopback HTTP/1.1 server verifying SigV4 headers and presigned query signatures.
/// Binds to 127.0.0.1:0 over plain TCP so tests run offline with zero real TLS or credentials.
private final class LoopbackS3Server: @unchecked Sendable {
    struct RecordedRequest: Sendable {
        let method: String
        let rawTarget: String
        let headers: [String: String]
        let body: Data
    }

    private let credentials: AWSSigV4Signer.Credentials
    private let region: String
    private let listener: Int32
    private let port: UInt16
    private let queue = DispatchQueue(label: "dev.zisla.loopback-s3")
    private let lock = NSLock()
    private var _stopped = false
    private var _objects: [String: Data] = [:]
    private var _recordedRequests: [RecordedRequest] = []
    private var _nextErrorOverride: (Int, Data, [String: String])?

    var baseURL: URL { URL(string: "http://127.0.0.1:\(port)")! }

    var recordedRequests: [RecordedRequest] {
        lock.withLock { _recordedRequests }
    }

    var storedObjectCount: Int {
        lock.withLock { _objects.count }
    }

    var nextErrorOverride: (Int, Data, [String: String])? {
        get { lock.withLock { _nextErrorOverride } }
        set { lock.withLock { _nextErrorOverride = newValue } }
    }

    init(credentials: AWSSigV4Signer.Credentials, region: String) throws {
        self.credentials = credentials
        self.region = region
        let fd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else {
            throw POSIXError(.init(rawValue: errno) ?? .EIO)
        }
        var yes: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = 0
        addr.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))
        let bound = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bound == 0, Darwin.listen(fd, 16) == 0 else {
            Darwin.close(fd)
            throw POSIXError(.init(rawValue: errno) ?? .EIO)
        }
        var len = socklen_t(MemoryLayout<sockaddr_in>.size)
        var actual = sockaddr_in()
        let named = withUnsafeMutablePointer(to: &actual) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.getsockname(fd, $0, &len)
            }
        }
        guard named == 0 else {
            Darwin.close(fd)
            throw POSIXError(.init(rawValue: errno) ?? .EIO)
        }
        listener = fd
        port = UInt16(bigEndian: actual.sin_port)
        queue.async { [weak self] in
            self?.acceptLoop()
        }
    }

    func stop() {
        let shouldClose = lock.withLock { () -> Bool in
            if _stopped { return false }
            _stopped = true
            return true
        }
        if shouldClose {
            Darwin.shutdown(listener, SHUT_RDWR)
            Darwin.close(listener)
        }
    }

    private func acceptLoop() {
        while true {
            var clientAddr = sockaddr_in()
            var clientLen = socklen_t(MemoryLayout<sockaddr_in>.size)
            let clientFD = withUnsafeMutablePointer(to: &clientAddr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    Darwin.accept(listener, $0, &clientLen)
                }
            }
            if clientFD < 0 {
                if lock.withLock({ _stopped }) { return }
                continue
            }
            handleClient(clientFD)
            Darwin.close(clientFD)
        }
    }

    private func handleClient(_ fd: Int32) {
        var buffer = Data()
        var chunk = [UInt8](repeating: 0, count: 4096)
        let separator = Data("\r\n\r\n".utf8)
        var headerEnd: Range<Data.Index>?
        while headerEnd == nil {
            let count = Darwin.read(fd, &chunk, chunk.count)
            if count <= 0 { return }
            buffer.append(chunk, count: count)
            headerEnd = buffer.range(of: separator)
        }
        guard let end = headerEnd,
              let headerText = String(data: buffer[..<end.lowerBound], encoding: .utf8)
        else { return }
        let lines = headerText.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else { return }
        let parts = requestLine.split(separator: " ", maxSplits: 2)
        guard parts.count >= 2 else { return }
        let method = String(parts[0])
        let rawTarget = String(parts[1])
        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            headers[name] = value
        }
        let expectedLength = Int(headers["content-length"] ?? "0") ?? 0
        var body = Data(buffer[end.upperBound...])
        while body.count < expectedLength {
            let count = Darwin.read(fd, &chunk, chunk.count)
            if count <= 0 { break }
            body.append(chunk, count: count)
        }
        if body.count > expectedLength {
            body = body.prefix(expectedLength)
        }

        let record = RecordedRequest(method: method, rawTarget: rawTarget, headers: headers, body: body)
        let override = lock.withLock { () -> (Int, Data, [String: String])? in
            _recordedRequests.append(record)
            let current = _nextErrorOverride
            _nextErrorOverride = nil
            return current
        }

        if let override {
            sendResponse(fd, status: override.0, reason: "Error", headers: override.2, body: override.1, headOnly: method == "HEAD")
            return
        }

        guard let components = URLComponents(string: "http://127.0.0.1:\(port)\(rawTarget)") else {
            sendResponse(fd, status: 400, reason: "Bad Request", body: Data(), headOnly: method == "HEAD")
            return
        }
        let path = components.percentEncodedPath

        if method == "GET", components.percentEncodedQuery?.contains("X-Amz-Signature=") == true {
            guard verifyPresignedGET(path: path, query: components.percentEncodedQuery ?? "", host: headers["host"] ?? "127.0.0.1:\(port)") else {
                sendResponse(fd, status: 403, reason: "Forbidden", body: Data("<Error><Code>SignatureDoesNotMatch</Code></Error>".utf8))
                return
            }
            guard let data = lock.withLock({ _objects[path] }) else {
                sendResponse(fd, status: 404, reason: "Not Found", body: Data("<Error><Code>NoSuchKey</Code></Error>".utf8))
                return
            }
            sendResponse(fd, status: 200, reason: "OK", body: data)
            return
        }

        guard verifyHeaderSignature(method: method, path: path, query: components.percentEncodedQuery, headers: headers) else {
            sendResponse(fd, status: 403, reason: "Forbidden", body: Data("<Error><Code>SignatureDoesNotMatch</Code></Error>".utf8), headOnly: method == "HEAD")
            return
        }

        switch method {
        case "HEAD":
            sendResponse(fd, status: 200, reason: "OK", body: Data(), headOnly: true)
        case "PUT":
            lock.withLock { _objects[path] = body }
            sendResponse(fd, status: 200, reason: "OK", body: Data())
        case "DELETE":
            lock.withLock { _objects.removeValue(forKey: path) }
            sendResponse(fd, status: 204, reason: "No Content", body: Data())
        default:
            sendResponse(fd, status: 405, reason: "Method Not Allowed", body: Data())
        }
    }

    private func verifyHeaderSignature(method: String, path: String, query: String?, headers: [String: String]) -> Bool {
        guard let auth = headers["authorization"],
              let amzDate = headers["x-amz-date"],
              let payloadHash = headers["x-amz-content-sha256"],
              let signedRange = auth.range(of: "SignedHeaders="),
              let sigRange = auth.range(of: "Signature=")
        else { return false }
        let signedPart = auth[signedRange.upperBound...].prefix { $0 != "," }
        let signedNames = signedPart.split(separator: ";").map(String.init)
        let signature = String(auth[sigRange.upperBound...].trimmingCharacters(in: .whitespaces))
        guard let dateURL = URL(string: "http://127.0.0.1:\(port)\(path)" + (query.map { "?\($0)" } ?? "")),
              let date = parseAMZDate(amzDate)
        else { return false }
        var req = URLRequest(url: dateURL)
        req.httpMethod = method
        for name in signedNames where !["host", "x-amz-date", "x-amz-content-sha256"].contains(name) {
            if let value = headers[name] {
                req.setValue(value, forHTTPHeaderField: name)
            }
        }
        guard let expected = try? AWSSigV4Signer().signedRequest(
                  for: req,
                  credentials: credentials,
                  region: region,
                  payloadHash: payloadHash,
                  date: date
              ).value(forHTTPHeaderField: "Authorization"),
              let expSigRange = expected.range(of: "Signature=")
        else { return false }
        let expSig = String(expected[expSigRange.upperBound...])
        return expSig == signature
    }

    private func verifyPresignedGET(path: String, query: String, host: String) -> Bool {
        let pairs = query.split(separator: "&").reduce(into: [String: String]()) { map, part in
            guard let eq = part.firstIndex(of: "=") else { return }
            let k = String(part[..<eq]).removingPercentEncoding ?? String(part[..<eq])
            let v = String(part[part.index(after: eq)...]).removingPercentEncoding ?? String(part[part.index(after: eq)...])
            map[k] = v
        }
        guard let amzDate = pairs["X-Amz-Date"],
              let expiresRaw = pairs["X-Amz-Expires"],
              let expires = Int(expiresRaw),
              let sig = pairs["X-Amz-Signature"],
              let date = parseAMZDate(amzDate),
              let url = URL(string: "http://\(host)\(path)")
        else { return false }
        guard let expectedURL = try? AWSSigV4Signer().presignedURL(
            url: url,
            method: "GET",
            credentials: credentials,
            region: region,
            expiresInSeconds: expires,
            date: date
        ), let expectedQuery = URLComponents(url: expectedURL, resolvingAgainstBaseURL: false)?.percentEncodedQuery
        else { return false }
        return expectedQuery.hasSuffix("X-Amz-Signature=\(sig)")
    }

    private func parseAMZDate(_ value: String) -> Date? {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        return formatter.date(from: value)
    }

    private func sendResponse(
        _ fd: Int32,
        status: Int,
        reason: String,
        headers: [String: String] = [:],
        body: Data,
        headOnly: Bool = false
    ) {
        var responseHeaders = "HTTP/1.1 \(status) \(reason)\r\nContent-Length: \(body.count)\r\nConnection: close\r\n"
        for (key, value) in headers {
            responseHeaders += "\(key): \(value)\r\n"
        }
        responseHeaders += "\r\n"
        var payload = Data(responseHeaders.utf8)
        if !headOnly {
            payload.append(body)
        }
        payload.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            var sent = 0
            while sent < raw.count {
                let n = Darwin.write(fd, base.advanced(by: sent), raw.count - sent)
                if n <= 0 { break }
                sent += n
            }
        }
    }
}
