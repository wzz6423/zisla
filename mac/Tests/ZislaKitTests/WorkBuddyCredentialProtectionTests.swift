import CryptoKit
import Foundation
import Testing
@testable import ZislaCore
@testable import ZislaKit

struct WorkBuddyCredentialProtectionTests {
    private let baseNow = Date(timeIntervalSince1970: 1_910_000_000)
    private let home = URL(fileURLWithPath: "/fixture/home", isDirectory: true)

    @Test(arguments: [
        (AIProvider.workbuddy, AIProvider.workbuddyAI),
        (AIProvider.workbuddyAI, AIProvider.workbuddy),
    ])
    func derivedKeyIsolatesProvidersAndDecryptsMatchingEnvelopes(first: AIProvider, second: AIProvider) throws {
        let cache = WorkBuddyCredentialProtection.KeyPayloadCache()
        let cnSecret = Data(repeating: 0x11, count: 32).base64EncodedString()
        let aiSecret = Data(repeating: 0x22, count: 32).base64EncodedString()
        let expectedKeys: [AIProvider: Data] = [
            .workbuddy: expectedDerivedKey(fromSecret: cnSecret),
            .workbuddyAI: expectedDerivedKey(fromSecret: aiSecret),
        ]
        var loadCounts: [AIProvider: Int] = [:]

        func load(_ provider: AIProvider, at now: Date) -> Data? {
            WorkBuddyCredentialProtection.derivedKey(
                home: home,
                preferredProvider: provider,
                now: now,
                cache: cache,
                resolveExecutable: { _, requested in executableURL(for: requested) },
                runKeyPayload: { url in
                    let resolved: AIProvider = url.lastPathComponent == "WorkBuddyAI" ? .workbuddyAI : .workbuddy
                    loadCounts[resolved, default: 0] += 1
                    return keyPayload(secret: resolved == .workbuddyAI ? aiSecret : cnSecret)
                }
            )
        }

        let firstKey = try #require(load(first, at: baseNow))
        let secondKey = try #require(load(second, at: baseNow.addingTimeInterval(5)))

        #expect(firstKey == expectedKeys[first])
        #expect(secondKey == expectedKeys[second])
        #expect(firstKey != secondKey)
        #expect(loadCounts[first] == 1)
        #expect(loadCounts[second] == 1)

        // Repeated lookups within TTL hit each provider's own cache entry without invoking the loader.
        #expect(load(first, at: baseNow.addingTimeInterval(10)) == firstKey)
        #expect(load(second, at: baseNow.addingTimeInterval(15)) == secondKey)
        #expect(loadCounts[first] == 1)
        #expect(loadCounts[second] == 1)

        let firstField = try encryptWorkBuddyField("token-\(first.rawValue)", key: firstKey)
        let secondField = try encryptWorkBuddyField("token-\(second.rawValue)", key: secondKey)

        #expect(try WorkBuddyCredentialProtection.decryptField(firstField, key: firstKey) == "token-\(first.rawValue)")
        #expect(try WorkBuddyCredentialProtection.decryptField(secondField, key: secondKey) == "token-\(second.rawValue)")
        #expect(throws: AIAccountBalanceError.credentialsUnavailable) {
            try WorkBuddyCredentialProtection.decryptField(firstField, key: secondKey)
        }
        #expect(throws: AIAccountBalanceError.credentialsUnavailable) {
            try WorkBuddyCredentialProtection.decryptField(secondField, key: firstKey)
        }
    }

    @Test(arguments: [
        (AIProvider.workbuddy, AIProvider.workbuddyAI),
        (AIProvider.workbuddyAI, AIProvider.workbuddy),
    ])
    func failureCacheForOneProviderDoesNotBlockTheOtherAndRetriesAfterSixtySeconds(
        failing: AIProvider,
        succeeding: AIProvider
    ) throws {
        let cache = WorkBuddyCredentialProtection.KeyPayloadCache()
        let failingSecret = Data(repeating: 0x31, count: 32).base64EncodedString()
        let succeedingSecret = Data(repeating: 0x41, count: 32).base64EncodedString()
        var failingShouldSucceed = false
        var loadCounts: [AIProvider: Int] = [:]

        func load(_ provider: AIProvider, at now: Date) -> Data? {
            WorkBuddyCredentialProtection.derivedKey(
                home: home,
                preferredProvider: provider,
                now: now,
                cache: cache,
                resolveExecutable: { _, requested in executableURL(for: requested) },
                runKeyPayload: { url in
                    let resolved: AIProvider = url.lastPathComponent == "WorkBuddyAI" ? .workbuddyAI : .workbuddy
                    loadCounts[resolved, default: 0] += 1
                    if resolved == failing {
                        return failingShouldSucceed ? keyPayload(secret: failingSecret) : nil
                    }
                    return keyPayload(secret: succeedingSecret)
                }
            )
        }

        // First call fails and caches nil for 60s for the failing provider only.
        #expect(load(failing, at: baseNow) == nil)
        #expect(loadCounts[failing] == 1)

        // The other provider must NOT be blocked by the first provider's cached failure.
        let succeedingKey = try #require(load(succeeding, at: baseNow.addingTimeInterval(5)))
        #expect(succeedingKey == expectedDerivedKey(fromSecret: succeedingSecret))
        #expect(loadCounts[succeeding] == 1)

        // Even if the failing provider recovers before 60s, its failure cache still suppresses retries until 60s elapse.
        failingShouldSucceed = true
        #expect(load(failing, at: baseNow.addingTimeInterval(59)) == nil)
        #expect(loadCounts[failing] == 1)
        #expect(load(succeeding, at: baseNow.addingTimeInterval(59)) == succeedingKey)
        #expect(loadCounts[succeeding] == 1)

        // At 60s, the failing provider retries and succeeds without invalidating the other provider's cache.
        let recoveredKey = try #require(load(failing, at: baseNow.addingTimeInterval(60)))
        #expect(recoveredKey == expectedDerivedKey(fromSecret: failingSecret))
        #expect(loadCounts[failing] == 2)
        #expect(load(succeeding, at: baseNow.addingTimeInterval(60)) == succeedingKey)
        #expect(loadCounts[succeeding] == 1)
    }

    @Test func successCacheHitsWithinOneHourAndRefreshesIndependentlyAfterExpiration() throws {
        let cache = WorkBuddyCredentialProtection.KeyPayloadCache()
        let initialCNSecret = Data(repeating: 0x51, count: 32).base64EncodedString()
        let refreshedCNSecret = Data(repeating: 0x52, count: 32).base64EncodedString()
        let aiSecret = Data(repeating: 0x61, count: 32).base64EncodedString()
        var currentCNSecret = initialCNSecret
        var loadCounts: [AIProvider: Int] = [:]

        func load(_ provider: AIProvider, at now: Date) -> Data? {
            WorkBuddyCredentialProtection.derivedKey(
                home: home,
                preferredProvider: provider,
                now: now,
                cache: cache,
                resolveExecutable: { _, requested in executableURL(for: requested) },
                runKeyPayload: { url in
                    let resolved: AIProvider = url.lastPathComponent == "WorkBuddyAI" ? .workbuddyAI : .workbuddy
                    loadCounts[resolved, default: 0] += 1
                    return keyPayload(secret: resolved == .workbuddyAI ? aiSecret : currentCNSecret)
                }
            )
        }

        let initialCNKey = try #require(load(.workbuddy, at: baseNow))
        #expect(initialCNKey == expectedDerivedKey(fromSecret: initialCNSecret))
        #expect(loadCounts[.workbuddy] == 1)

        // Populate .workbuddyAI halfway through .workbuddy's TTL.
        let aiKey = try #require(load(.workbuddyAI, at: baseNow.addingTimeInterval(1_800)))
        #expect(aiKey == expectedDerivedKey(fromSecret: aiSecret))
        #expect(loadCounts[.workbuddyAI] == 1)

        // At 3,599s, .workbuddy still serves its cached key without re-invoking the loader.
        currentCNSecret = refreshedCNSecret
        #expect(load(.workbuddy, at: baseNow.addingTimeInterval(3_599)) == initialCNKey)
        #expect(loadCounts[.workbuddy] == 1)

        // At 3,600s, .workbuddy refreshes while .workbuddyAI still serves its cached key.
        let refreshedCNKey = try #require(load(.workbuddy, at: baseNow.addingTimeInterval(3_600)))
        #expect(refreshedCNKey == expectedDerivedKey(fromSecret: refreshedCNSecret))
        #expect(refreshedCNKey != initialCNKey)
        #expect(loadCounts[.workbuddy] == 2)
        #expect(load(.workbuddyAI, at: baseNow.addingTimeInterval(3_600)) == aiKey)
        #expect(loadCounts[.workbuddyAI] == 1)
    }

    @Test func distinctHomePathsMaintainIndependentCacheEntriesAndNormalizeEquivalentPaths() throws {
        let cache = WorkBuddyCredentialProtection.KeyPayloadCache()
        let homeA = URL(fileURLWithPath: "/fixture/home-a", isDirectory: true)
        let homeAEquivalent = URL(fileURLWithPath: "/fixture/home-a/nested/..", isDirectory: true)
        let homeB = URL(fileURLWithPath: "/fixture/home-b", isDirectory: true)
        let secretA = Data(repeating: 0x71, count: 32).base64EncodedString()
        let secretB = Data(repeating: 0x72, count: 32).base64EncodedString()
        var loadCounts: [String: Int] = [:]

        func load(home: URL, at now: Date, failForHomeB: Bool = false) -> Data? {
            WorkBuddyCredentialProtection.derivedKey(
                home: home,
                preferredProvider: .workbuddy,
                now: now,
                cache: cache,
                resolveExecutable: { requestedHome, _ in
                    requestedHome.standardizedFileURL.appendingPathComponent("WorkBuddy")
                },
                runKeyPayload: { executable in
                    let homePath = executable.deletingLastPathComponent().path
                    loadCounts[homePath, default: 0] += 1
                    if homePath == homeB.path {
                        return failForHomeB ? nil : keyPayload(secret: secretB)
                    }
                    return keyPayload(secret: secretA)
                }
            )
        }

        let keyB = try #require(load(home: homeB, at: baseNow))
        let keyA = try #require(load(home: homeA, at: baseNow.addingTimeInterval(10)))

        #expect(keyA == expectedDerivedKey(fromSecret: secretA))
        #expect(keyB == expectedDerivedKey(fromSecret: secretB))
        #expect(keyA != keyB)
        #expect(loadCounts[homeA.path] == 1)
        #expect(loadCounts[homeB.path] == 1)

        // Equivalent unstandardized path hits homeA's existing cache entry without reloading.
        #expect(load(home: homeAEquivalent, at: baseNow.addingTimeInterval(11)) == keyA)
        #expect(loadCounts[homeA.path] == 1)

        // A failure after TTL expiration for homeB does not evict or block homeA.
        #expect(load(home: homeB, at: baseNow.addingTimeInterval(3_600), failForHomeB: true) == nil)
        #expect(loadCounts[homeB.path] == 2)
        #expect(load(home: homeA, at: baseNow.addingTimeInterval(3_600)) == keyA)
        #expect(loadCounts[homeA.path] == 1)
    }

    @Test(arguments: [
        (AIProvider.workbuddy, AIProvider.workbuddyAI),
        (AIProvider.workbuddyAI, AIProvider.workbuddy),
    ])
    func accountBalanceCredentialsLoadsBothWorkBuddyRealmsSequentiallyWithSharedCache(
        first: AIProvider,
        second: AIProvider
    ) throws {
        let sharedCache = WorkBuddyCredentialProtection.KeyPayloadCache()
        let cnSecret = Data(repeating: 0x81, count: 32).base64EncodedString()
        let aiSecret = Data(repeating: 0x82, count: 32).base64EncodedString()
        let cnKey = expectedDerivedKey(fromSecret: cnSecret)
        let aiKey = expectedDerivedKey(fromSecret: aiSecret)

        let cnPath = home.appendingPathComponent("Library/Application Support/CodeBuddyExtension/Data/Public/auth/workbuddy-desktop.info").path
        let aiPath = home.appendingPathComponent("Library/Application Support/CodeBuddyExtension/Data/Public/auth/workbuddy-desktop-ai.info").path

        let cnFile = try JSONSerialization.data(withJSONObject: [
            "auth": [
                "accessToken": encryptWorkBuddyField("fixture-cn-access-token", key: cnKey),
                "expiresAt": 2_000_000_000_000,
                "domain": "copilot.tencent.com",
            ],
            "account": ["uid": "cn-user", "enterpriseId": "cn-team"],
        ])
        let aiFile = try JSONSerialization.data(withJSONObject: [
            "auth": [
                "accessToken": encryptWorkBuddyField("fixture-ai-access-token", key: aiKey),
                "expiresAt": 2_000_000_000_000,
                "domain": "www.workbuddy.ai",
            ],
            "account": ["uid": "ai-user", "enterpriseId": "ai-team"],
        ])

        final class Counter: @unchecked Sendable {
            private let lock = NSLock()
            private var counts: [AIProvider: Int] = [:]

            func increment(_ provider: AIProvider) {
                lock.lock()
                counts[provider, default: 0] += 1
                lock.unlock()
            }

            func value(for provider: AIProvider) -> Int {
                lock.lock()
                defer { lock.unlock() }
                return counts[provider, default: 0]
            }
        }

        let counter = Counter()
        let fixedHome = home
        let fixedNow = baseNow
        var source = AIAccountBalanceCredentials(home: fixedHome, environment: [:])
        source.fileRead = { url in
            switch url.path {
            case cnPath: cnFile
            case aiPath: aiFile
            default: nil
            }
        }
        source.workBuddyAtRestKey = { provider in
            WorkBuddyCredentialProtection.derivedKey(
                home: fixedHome,
                preferredProvider: provider,
                now: fixedNow,
                cache: sharedCache,
                resolveExecutable: { _, requested in
                    URL(fileURLWithPath: requested == .workbuddyAI ? "/Apps/WorkBuddyAI" : "/Apps/WorkBuddy")
                },
                runKeyPayload: { executable in
                    let resolved: AIProvider = executable.lastPathComponent == "WorkBuddyAI" ? .workbuddyAI : .workbuddy
                    counter.increment(resolved)
                    let secret = resolved == .workbuddyAI ? aiSecret : cnSecret
                    return #"{"version":1,"atRestSecretKey":"\#(secret)"}"#
                }
            )
        }

        let firstCredential = try #require(try source.load(for: first, at: fixedNow))
        let secondCredential = try #require(try source.load(for: second, at: fixedNow))

        let cnCredential = first == .workbuddy ? firstCredential : secondCredential
        let aiCredential = first == .workbuddyAI ? firstCredential : secondCredential

        #expect(cnCredential.token == "fixture-cn-access-token")
        #expect(cnCredential.region == "cn")
        #expect(cnCredential.headers["X-User-Id"] == "cn-user")
        #expect(aiCredential.token == "fixture-ai-access-token")
        #expect(aiCredential.region == "ai")
        #expect(aiCredential.headers["X-User-Id"] == "ai-user")
        #expect(counter.value(for: .workbuddy) == 1)
        #expect(counter.value(for: .workbuddyAI) == 1)

        // Second pass hits the per-provider cache without invoking the key loader again.
        #expect(try source.load(for: first, at: fixedNow)?.token == firstCredential.token)
        #expect(try source.load(for: second, at: fixedNow)?.token == secondCredential.token)
        #expect(counter.value(for: .workbuddy) == 1)
        #expect(counter.value(for: .workbuddyAI) == 1)
    }

    private func executableURL(for provider: AIProvider) -> URL {
        URL(fileURLWithPath: provider == .workbuddyAI ? "/Apps/WorkBuddyAI" : "/Apps/WorkBuddy")
    }

    private func keyPayload(secret: String) -> String {
        #"{"version":1,"atRestSecretKey":"\#(secret)"}"#
    }

    private func expectedDerivedKey(fromSecret secret: String) -> Data {
        Data(SHA256.hash(data: Data(secret.utf8)))
    }

    private func encryptWorkBuddyField(_ value: String, key: Data) throws -> [String: Any] {
        let keyID = Data(SHA256.hash(data: key)).map { String(format: "%02x", $0) }.joined().prefix(16)
        var aad = Data("WB-AAD\0".utf8)
        aad.append(1)
        aad.append(lengthPrefixed("WBEV1"))
        aad.append(lengthPrefixed("sym-v1"))
        var suite = UInt32(1).bigEndian
        withUnsafeBytes(of: &suite) { aad.append(contentsOf: $0) }
        aad.append(lengthPrefixed(String(keyID)))
        aad.append(contentsOf: [2, 0, 0])
        let box = try AES.GCM.seal(Data(value.utf8), using: SymmetricKey(data: key), authenticating: aad)
        let envelope = try JSONSerialization.data(withJSONObject: [
            "suite": 1,
            "keyId": String(keyID),
            "nonce": box.nonce.withUnsafeBytes { Data($0) }.base64EncodedString(),
            "authTag": box.tag.base64EncodedString(),
            "ciphertext": box.ciphertext.base64EncodedString(),
        ])
        return ["$wbEncrypted": 1, "envelope": envelope.base64EncodedString()]
    }

    private func lengthPrefixed(_ value: String) -> Data {
        let bytes = Data(value.utf8)
        var length = UInt32(bytes.count).bigEndian
        var result = Data()
        withUnsafeBytes(of: &length) { result.append(contentsOf: $0) }
        result.append(bytes)
        return result
    }
}
