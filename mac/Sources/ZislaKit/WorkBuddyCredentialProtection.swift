import CoreFoundation
import CryptoKit
import Darwin
import Foundation
import ZislaCore

enum WorkBuddyCredentialProtection {
    private static let maximumKeyPayloadBytes = 1_024 * 1_024
    private static let keyPayloadTimeout: TimeInterval = 10
    private static let cache = KeyPayloadCache()

    static func isEncryptedField(_ value: Any) -> Bool {
        guard let wrapper = value as? [String: Any], Set(wrapper.keys) == ["$wbEncrypted", "envelope"],
              let marker = wrapper["$wbEncrypted"] as? NSNumber, CFGetTypeID(marker) != CFBooleanGetTypeID(),
              marker.intValue == 1,
              let envelope = wrapper["envelope"] as? String,
              let data = Data(base64Encoded: envelope), !data.isEmpty,
              data.base64EncodedString() == envelope,
              let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              Set(parsed.keys) == ["suite", "keyId", "nonce", "authTag", "ciphertext"],
              let suite = parsed["suite"] as? NSNumber, CFGetTypeID(suite) != CFBooleanGetTypeID(), suite.intValue == 1,
              let keyID = parsed["keyId"] as? String, keyID.range(of: "^[0-9a-f]{16}$", options: .regularExpression) != nil,
              let nonce = parsed["nonce"] as? String, let nonceData = Data(base64Encoded: nonce),
              nonceData.count == 12, nonceData.base64EncodedString() == nonce,
              let tag = parsed["authTag"] as? String, let tagData = Data(base64Encoded: tag),
              tagData.count == 16, tagData.base64EncodedString() == tag,
              let ciphertext = parsed["ciphertext"] as? String, let ciphertextData = Data(base64Encoded: ciphertext),
              !ciphertextData.isEmpty, ciphertextData.base64EncodedString() == ciphertext else { return false }
        return true
    }

    static func decryptField(_ value: Any, key: Data) throws -> String {
        guard isEncryptedField(value), let wrapper = value as? [String: Any],
              let encodedEnvelope = wrapper["envelope"] as? String,
              let envelopeData = Data(base64Encoded: encodedEnvelope),
              let envelope = try JSONSerialization.jsonObject(with: envelopeData) as? [String: Any],
              Set(envelope.keys) == ["suite", "keyId", "nonce", "authTag", "ciphertext"],
              let suiteValue = envelope["suite"] as? NSNumber, CFGetTypeID(suiteValue) != CFBooleanGetTypeID(), suiteValue.intValue == 1,
              let keyID = envelope["keyId"] as? String, keyID.range(of: "^[0-9a-f]{16}$", options: .regularExpression) != nil,
              let nonceData = envelope["nonce"] as? String,
              let nonce = Data(base64Encoded: nonceData), nonce.count == 12,
              let tagData = envelope["authTag"] as? String,
              let tag = Data(base64Encoded: tagData), tag.count == 16,
              let ciphertextData = envelope["ciphertext"] as? String,
              let ciphertext = Data(base64Encoded: ciphertextData),
              key.count == 32, keyID == keyIdentifier(for: key) else {
            throw AIAccountBalanceError.credentialsUnavailable
        }
        let suite = suiteValue.intValue
        do {
            let sealed = try AES.GCM.SealedBox(nonce: .init(data: nonce), ciphertext: ciphertext, tag: tag)
            let plaintext = try AES.GCM.open(sealed, using: SymmetricKey(data: key), authenticating: fieldAAD(keyID: keyID, suite: suite))
            guard let token = String(data: plaintext, encoding: .utf8), !token.isEmpty else {
                throw AIAccountBalanceError.credentialsUnavailable
            }
            return token
        } catch {
            throw AIAccountBalanceError.credentialsUnavailable
        }
    }

    static func derivedKey(home: URL, preferredProvider: AIProvider) -> Data? {
        derivedKey(
            home: home,
            preferredProvider: preferredProvider,
            now: Date(),
            cache: cache,
            resolveExecutable: workBuddyExecutable,
            runKeyPayload: runKeyPayloadProcess
        )
    }

    static func derivedKey(
        home: URL,
        preferredProvider: AIProvider,
        now: Date = Date(),
        cache: KeyPayloadCache,
        resolveExecutable: (URL, AIProvider) -> URL? = workBuddyExecutable,
        runKeyPayload: (URL) -> String? = runKeyPayloadProcess
    ) -> Data? {
        let cacheKey = KeyPayloadCache.CacheKey(home: home, preferredProvider: preferredProvider)
        let cached = cache.read(for: cacheKey, now: now)
        if cached.isCached { return cached.key }
        guard let executable = resolveExecutable(home, preferredProvider),
              let payload = runKeyPayload(executable),
              let key = derivedKey(from: payload) else {
            cache.write(nil, for: cacheKey, at: now)
            return nil
        }
        cache.write(key, for: cacheKey, at: now)
        return key
    }

    private static func derivedKey(from payload: String) -> Data? {
        guard let data = payload.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let version = object["version"] as? NSNumber, CFGetTypeID(version) != CFBooleanGetTypeID(), version.intValue == 1,
              let secret = object["atRestSecretKey"] as? String,
              let decoded = Data(base64Encoded: secret), decoded.count == 32,
              decoded.contains(where: { $0 != 0 }), decoded.base64EncodedString() == secret else { return nil }
        return Data(SHA256.hash(data: Data(secret.utf8)))
    }

    private static func keyIdentifier(for key: Data) -> String {
        String(Data(SHA256.hash(data: key)).map { String(format: "%02x", $0) }.joined().prefix(16))
    }

    private static func fieldAAD(keyID: String, suite: Int) -> Data {
        var data = Data("WB-AAD\0".utf8)
        data.append(1)
        data.append(lengthPrefixed("WBEV1"))
        data.append(lengthPrefixed("sym-v1"))
        var suiteBE = UInt32(suite).bigEndian
        withUnsafeBytes(of: &suiteBE) { data.append(contentsOf: $0) }
        data.append(lengthPrefixed(keyID))
        data.append(contentsOf: [2, 0, 0])
        return data
    }

    private static func lengthPrefixed(_ value: String) -> Data {
        let bytes = Data(value.utf8)
        var lengthBE = UInt32(bytes.count).bigEndian
        var result = Data()
        withUnsafeBytes(of: &lengthBE) { result.append(contentsOf: $0) }
        result.append(bytes)
        return result
    }

    private static func workBuddyExecutable(home: URL, preferredProvider: AIProvider) -> URL? {
        let appNames = preferredProvider == .workbuddyAI
            ? ["WorkBuddy AI.app", "WorkBuddy.app"]
            : ["WorkBuddy.app", "WorkBuddy AI.app"]
        let appDirectories = [URL(fileURLWithPath: "/Applications", isDirectory: true),
                              home.appendingPathComponent("Applications", isDirectory: true)]
        var bundles: [URL] = appNames.flatMap { name in
            appDirectories.map { $0.appendingPathComponent(name, isDirectory: true) }
        }
        for directory in appDirectories {
            for name in (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? [] {
                bundles.append(contentsOf: appNames.map { directory.appendingPathComponent(name, isDirectory: true).appendingPathComponent($0, isDirectory: true) })
            }
        }
        for bundle in bundles {
            guard let info = try? PropertyListSerialization.propertyList(from: Data(contentsOf: bundle.appendingPathComponent("Contents/Info.plist")),
                                                                         format: nil) as? [String: Any],
                let identifier = info["CFBundleIdentifier"] as? String,
                identifier == "com.tencent.workbuddy.mac" || identifier == "com.workbuddy.workbuddy-ai",
                let executableName = info["CFBundleExecutable"] as? String,
                !executableName.isEmpty, !executableName.contains("/"), !executableName.contains("\\") else { continue }
            let executable = bundle.appendingPathComponent("Contents/MacOS/\(executableName)")
            if FileManager.default.isExecutableFile(atPath: executable.path) { return executable }
        }
        return nil
    }

    private static func runKeyPayloadProcess(executable: URL) -> String? {
        let process = Process()
        let outputPipe = Pipe()
        process.executableURL = executable
        process.arguments = ["-e", "try{process.stdout.write(process._linkedBinding('electron_browser_workbuddy_storage').loggerGet())}catch(e){process.exitCode=3;process.stderr.write(String(e&&e.message||e))}"]
        var environment = ProcessInfo.processInfo.environment
        environment["ELECTRON_RUN_AS_NODE"] = "1"
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = outputPipe
        process.standardError = FileHandle.nullDevice
        let output = ProcessOutputCapture()
        let outputReady = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .utility).async {
            output.read(from: outputPipe.fileHandleForReading, limit: maximumKeyPayloadBytes)
            outputReady.signal()
        }
        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }
        do {
            try process.run()
            try? outputPipe.fileHandleForWriting.close()
        } catch {
            try? outputPipe.fileHandleForWriting.close()
            return nil
        }
        if exited.wait(timeout: .now() + keyPayloadTimeout) == .timedOut {
            process.terminate()
            if exited.wait(timeout: .now() + 1) == .timedOut {
                kill(process.processIdentifier, SIGKILL)
                _ = exited.wait(timeout: .now() + 1)
            }
            return nil
        }
        guard outputReady.wait(timeout: .now() + 1) == .success,
              process.terminationStatus == 0, let data = output.data, data.count <= maximumKeyPayloadBytes,
              let payload = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              derivedKey(from: payload) != nil else { return nil }
        return payload
    }

    final class KeyPayloadCache: @unchecked Sendable {
        struct CacheKey: Hashable, Sendable {
            let homePath: String
            let provider: AIProvider

            init(home: URL, preferredProvider: AIProvider) {
                homePath = home.standardizedFileURL.path
                provider = preferredProvider
            }
        }

        private struct Entry {
            var key: Data?
            var loadedAt: Date?
            var unavailableUntil: Date?
        }

        private let lock = NSLock()
        private var entries: [CacheKey: Entry] = [:]

        func read(for cacheKey: CacheKey, now: Date) -> (isCached: Bool, key: Data?) {
            lock.lock()
            defer { lock.unlock() }
            guard let entry = entries[cacheKey] else { return (false, nil) }
            if let loadedAt = entry.loadedAt, now.timeIntervalSince(loadedAt) < 3_600 {
                return (true, entry.key)
            }
            if let unavailableUntil = entry.unavailableUntil, now < unavailableUntil {
                return (true, nil)
            }
            return (false, nil)
        }

        func write(_ value: Data?, for cacheKey: CacheKey, at now: Date) {
            lock.lock()
            defer { lock.unlock() }
            entries[cacheKey] = Entry(
                key: value,
                loadedAt: value == nil ? nil : now,
                unavailableUntil: value == nil ? now.addingTimeInterval(60) : nil
            )
        }
    }
}

private final class ProcessOutputCapture: @unchecked Sendable {
    private let lock = NSLock()
    private var captured = Data()
    private var exceededLimit = false

    var data: Data? {
        lock.lock()
        defer { lock.unlock() }
        return exceededLimit ? nil : captured
    }

    func read(from handle: FileHandle, limit: Int) {
        defer { try? handle.close() }
        while let chunk = try? handle.read(upToCount: 8_192), !chunk.isEmpty {
            lock.lock()
            if captured.count + chunk.count > limit {
                exceededLimit = true
                captured.removeAll(keepingCapacity: false)
            } else if !exceededLimit {
                captured.append(chunk)
            }
            lock.unlock()
        }
    }
}
