import AppKit
import AVFoundation
import Combine
import CoreVideo
import Foundation
import LipflowKit
import SwiftUI
import Testing
import ZislaCore
import ZislaKit
@testable import ZislaLipReading

@testable import Zisla

struct LipReadingTests {
    @Test
    func fusionSelectsOnlyAnUnambiguousBetterAudioCandidate() {
        let candidates = ["Call Matt.", "Call Pat!"]
        #expect(LipReadingFusion.select(candidates, visual: "CALL PAT") == "Call Pat!")
        #expect(LipReadingFusion.select(candidates, visual: "CALL SAM") == "Call Matt.")
        #expect(LipReadingFusion.select(candidates, visual: "") == "Call Matt.")
        #expect(LipReadingFusion.select(candidates, visual: "PAT") == "Call Matt.")
        #expect(LipReadingFusion.select(["Yes", "No"], visual: "NO") == "Yes")
        #expect(LipReadingFusion.select(["Call Matt.", "Call Pat!", "Call Pat?"], visual: "CALL PAT") == "Call Matt.")
        #expect(LipReadingFusion.select(["Only one"], visual: "DIFFERENT WORDS") == "Only one")
        #expect(LipReadingFusion.select([], visual: "CALL PAT") == "")
    }

    @Test
    func mandarinFusionMatchesOneCompleteCandidateAndPreservesItsWritingSystem() {
        let candidates = ["開啟相片。", "開啟相機！"]
        #expect(LipReadingFusion.select(candidates, visual: "开启相机") == "開啟相機！")
        #expect(LipReadingFusion.select(candidates, visual: "开") == candidates[0])
        #expect(LipReadingFusion.select(candidates, visual: "关闭相机") == candidates[0])
        #expect(LipReadingFusion.select(candidates + ["开启相机"], visual: "开启相机") == candidates[0])
        #expect(LipReadingFusion.select(["打开文档", "打开文档2"], visual: "打开文档") == "打开文档")
        #expect(LipReadingFusion.select(["一", "二"], visual: "二") == "一")
    }

    @Test @MainActor
    func captureRequiresTheSelectedModelAndCameraPermissionForEveryVoiceInput() async throws {
        let name = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: name))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        let store = FeatureSettingsStore(defaults: defaults)
        let plugin = LipReadingPlugin(settingsStore: store, modelDirectory: root.appendingPathComponent("installed"))
        defer {
            plugin.shutdown()
            defaults.removePersistentDomain(forName: name)
            try? FileManager.default.removeItem(at: root)
        }
        let english = try Self.modelFixture(in: root.appendingPathComponent("en"))
        let mandarin = try Self.modelFixture(in: root.appendingPathComponent("zh"), language: .mandarin)
        let en = Locale(identifier: "en-GB")
        let zh = Locale(identifier: "zh-Hant-TW")
        #expect(plugin.recognitionLocale == .autoupdatingCurrent)
        plugin.isEnabled = true
        #expect(plugin.downloadStates == [.english: .notInstalled, .mandarin: .notInstalled])
        #expect(plugin.captureLanguage(for: en, cameraStatus: .authorized) == nil)
        try await #require(plugin.startDownload(manifest: english)).value
        #expect(plugin.captureLanguage(for: en, cameraStatus: .authorized) == .english)
        #expect(plugin.captureLanguage(for: zh, cameraStatus: .authorized) == nil)
        try await #require(plugin.startDownload(manifest: mandarin)).value
        for identifier in ["zh", "zh-Hans", "zh-Hant-TW", "zh-CN", "cmn"] {
            #expect(plugin.captureLanguage(for: Locale(identifier: identifier), cameraStatus: .authorized) == .mandarin)
        }
        for identifier in ["ja-JP", "yue-HK", "und", "enc", ""] {
            #expect(plugin.captureLanguage(for: Locale(identifier: identifier), cameraStatus: .authorized) == nil)
        }
        for status in [AVAuthorizationStatus.denied, .notDetermined, .restricted] {
            #expect(plugin.captureLanguage(for: en, cameraStatus: status) == nil)
            #expect(plugin.captureLanguage(for: zh, cameraStatus: status) == nil)
        }
        store.settings.voiceInputEnabled = false
        for (language, locale) in [(AppLanguage.simplifiedChinese, "zh-CN"), (.traditionalChinese, "zh-TW"), (.english, "en-US")] {
            store.settings.voiceInputLanguage = language
            #expect(plugin.recognitionLocale == Locale(identifier: locale))
            #expect(plugin.captureLanguage(for: plugin.recognitionLocale, cameraStatus: .authorized) != nil)
        }
        plugin.deleteModel(.english)
        #expect(plugin.captureLanguage(for: en, cameraStatus: .authorized) == nil)
        #expect(plugin.captureLanguage(for: zh, cameraStatus: .authorized) == .mandarin)
        plugin.isEnabled = false
        #expect(plugin.captureLanguage(for: zh, cameraStatus: .authorized) == nil)
    }

    @Test @MainActor
    func simultaneousModelDownloadsAllowIndependentCancellationDeletionAndRetry() async throws {
        let name = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: name))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        let plugin = LipReadingPlugin(settingsStore: FeatureSettingsStore(defaults: defaults), modelDirectory: root.appendingPathComponent("installed"))
        defer {
            plugin.shutdown()
            defaults.removePersistentDomain(forName: name)
            try? FileManager.default.removeItem(at: root)
        }
        let english = try Self.modelFixture(in: root.appendingPathComponent("en"))
        let mandarin = try Self.modelFixture(in: root.appendingPathComponent("zh"), language: .mandarin)
        let first = try #require(plugin.startDownload(manifest: english))
        let cancelled = try #require(plugin.startDownload(manifest: mandarin))
        #expect(plugin.downloadStates == [.english: .downloading(0), .mandarin: .downloading(0)])
        plugin.cancelDownload(.mandarin)
        #expect(plugin.downloadStates == [.english: .downloading(0), .mandarin: .notInstalled])
        let retry = try #require(plugin.startDownload(manifest: mandarin))
        await cancelled.value
        await first.value
        await retry.value
        #expect(plugin.downloadStates == [.english: .installed, .mandarin: .installed])
        plugin.deleteModel(.mandarin)
        #expect(plugin.downloadStates == [.english: .installed, .mandarin: .notInstalled])
        #expect(LipReadingModelStore.installedFiles(in: plugin.modelDirectory, language: .mandarin) == nil)
        #expect(LipReadingModelStore.installedFiles(in: plugin.modelDirectory) != nil)
    }

    @Test
    func lifecycleDoublesIdleRetentionWithinReuseWindowUpToFiveMinutesAndResetsAfterExpiry() async throws {
        let clock = ControlledClock(Date(timeIntervalSince1970: 1_000))
        let tracker = SessionCounter()
        let sleeper = ControlledSleeper()

        let lifecycle = LipReadingModelLifecycle(
            initialDelay: 30,
            reuseWindow: 30,
            maximumDelay: 300,
            now: { clock.current },
            sleep: { seconds in try await sleeper.wait(seconds: seconds) },
            sessionFactory: {
                tracker.recordLoad()
                return StubLipReadingSession(counter: tracker, response: "CALL PAT")
            }
        )

        let crops = [UInt8](repeating: 0, count: MouthCrops.crop * MouthCrops.crop * 10)
        let first = try await lifecycle.recognize(crops: crops)
        #expect(first == "CALL PAT")
        #expect(await lifecycle.isLoaded)
        #expect(await lifecycle.idleUnloadDelay == 30)
        #expect(tracker.loads == 1)

        // Reusing while loaded doubles delay up to 300s cap: 30 -> 60 -> 120 -> 240 -> 300 -> 300.
        let expectedDelays: [TimeInterval] = [60, 120, 240, 300, 300]
        for expected in expectedDelays {
            clock.advance(by: 10)
            _ = try await lifecycle.recognize(crops: crops)
            #expect(await lifecycle.idleUnloadDelay == expected)
            #expect(tracker.loads == 1)
        }

        // Trigger idle unload and verify session is released.
        await sleeper.waitUntilScheduled(count: 6)
        await sleeper.resumeLatest()
        for _ in 0..<100 where await lifecycle.isLoaded {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(!(await lifecycle.isLoaded))
        #expect(tracker.unloads == 1)

        // Reuse outside the 30s reuse window resets delay back to 30s and reloads model.
        clock.advance(by: 45)
        _ = try await lifecycle.recognize(crops: crops)
        #expect(await lifecycle.isLoaded)
        #expect(await lifecycle.idleUnloadDelay == 30)
        #expect(tracker.loads == 2)

        await lifecycle.unloadNow()
        #expect(!(await lifecycle.isLoaded))
        #expect(tracker.unloads == 2)
    }

    @Test
    func lifecycleCoalescesConcurrentWarmUpsIntoSingleLoad() async throws {
        let tracker = SessionCounter()
        let lifecycle = LipReadingModelLifecycle(
            sleep: { _ in try await Task.sleep(for: .seconds(60)) },
            sessionFactory: {
                tracker.recordLoad()
                Thread.sleep(forTimeInterval: 0.02)
                return StubLipReadingSession(counter: tracker, response: "HELLO WORLD")
            }
        )

        async let first: Void = lifecycle.warmUp()
        async let second: Void = lifecycle.warmUp()
        _ = try await (first, second)

        #expect(tracker.loads == 1)
        #expect(await lifecycle.isLoaded)
        await lifecycle.unloadNow()
        #expect(tracker.unloads == 1)
    }

    private static func modelFixture(in root: URL, language: LipReadingLanguage = .english) throws -> LipReadingModelManifest {
        let fileManager = FileManager.default
        let sourceDir = root.appendingPathComponent("source", isDirectory: true)
        let archiveRoot = root.appendingPathComponent("archive-src", isDirectory: true)
        try fileManager.createDirectory(at: sourceDir, withIntermediateDirectories: true)
        try fileManager.createDirectory(
            at: archiveRoot.appendingPathComponent("onnxruntime/lib", isDirectory: true),
            withIntermediateDirectories: true
        )
        let modelSource = sourceDir.appendingPathComponent("lipread_ctc.int8.onnx")
        let tokensSource = sourceDir.appendingPathComponent("tokens.json")
        let dylibPayload = Data("fake-onnxruntime-binary".utf8)
        let extraPayload = Data("should-not-be-extracted".utf8)
        try Data("fake-onnx-model".utf8).write(to: modelSource)
        try Data("[\"<blank>\",\"<eos>\"]".utf8).write(to: tokensSource)
        try dylibPayload.write(to: archiveRoot.appendingPathComponent("onnxruntime/lib/\(LipReadingModelManifest.runtimeLibraryFileName)"))
        try extraPayload.write(to: archiveRoot.appendingPathComponent("onnxruntime/EXTRA.txt"))

        let archiveURL = sourceDir.appendingPathComponent("onnxruntime.tgz")
        let tar = Process()
        tar.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        tar.arguments = ["-czf", archiveURL.path, "-C", archiveRoot.path, "onnxruntime"]
        try tar.run()
        tar.waitUntilExit()
        #expect(tar.terminationStatus == 0)

        let modelHash = try LipReadingModelStore.sha256Hex(of: modelSource)
        let tokensHash = try LipReadingModelStore.sha256Hex(of: tokensSource)
        let archiveHash = try LipReadingModelStore.sha256Hex(of: archiveURL)

        return LipReadingModelManifest(
            language: language,
            modelURL: modelSource,
            modelSHA256: modelHash,
            tokensURL: tokensSource,
            tokensSHA256: tokensHash,
            runtimeArchiveURL: archiveURL,
            runtimeArchiveSHA256: archiveHash,
            runtimeArchiveMember: "onnxruntime/lib/\(LipReadingModelManifest.runtimeLibraryFileName)"
        )
    }

    @Test
    func modelStoreInstallsVerifiesChecksumsExtractsSingleMemberAndRejectsSymlinks() async throws {
        let fileManager = FileManager.default
        let root = fileManager.temporaryDirectory.appendingPathComponent("zisla-lip-store-\(UUID().uuidString)")
        defer { try? fileManager.removeItem(at: root) }
        let installDir = root.appendingPathComponent("install", isDirectory: true)
        let validManifest = try Self.modelFixture(in: root)
        let sourceDir = validManifest.modelURL.deletingLastPathComponent()
        let modelSource = validManifest.modelURL
        let tokensSource = validManifest.tokensURL
        let dylibPayload = Data("fake-onnxruntime-binary".utf8)

        // Reject corrupted checksum without leaving installed files.
        let badManifest = LipReadingModelManifest(
            modelURL: modelSource,
            modelSHA256: String(repeating: "0", count: 64),
            tokensURL: tokensSource,
            tokensSHA256: validManifest.tokensSHA256,
            fallbackModelBaseURL: sourceDir,
            runtimeArchiveURL: validManifest.runtimeArchiveURL,
            runtimeArchiveSHA256: validManifest.runtimeArchiveSHA256,
            runtimeArchiveMember: validManifest.runtimeArchiveMember
        )
        await #expect(throws: LipReadingDownloadError.checksumMismatch(file: LipReadingModelManifest.modelFileName)) {
            _ = try await LipReadingModelStore.install(into: installDir, manifest: badManifest)
        }
        #expect(LipReadingModelStore.installedFiles(in: installDir) == nil)

        let failedMirror = LipReadingModelManifest(
            modelURL: tokensSource,
            modelSHA256: validManifest.modelSHA256,
            tokensURL: sourceDir.appendingPathComponent("missing.json"),
            tokensSHA256: validManifest.tokensSHA256,
            fallbackModelBaseURL: sourceDir,
            runtimeArchiveURL: validManifest.runtimeArchiveURL,
            runtimeArchiveSHA256: validManifest.runtimeArchiveSHA256,
            runtimeArchiveMember: validManifest.runtimeArchiveMember
        )
        let recovered = try await LipReadingModelStore.install(into: installDir, manifest: failedMirror)
        #expect(try Data(contentsOf: recovered.modelURL) == Data(contentsOf: modelSource))
        #expect(try Data(contentsOf: recovered.tokensURL) == Data(contentsOf: tokensSource))
        try LipReadingModelStore.removeInstalledFiles(in: installDir)

        // Valid install extracts only the expected dylib and passes installedFiles check.
        let installed = try await LipReadingModelStore.install(into: installDir, manifest: validManifest)
        #expect(LipReadingModelStore.installedFiles(in: installDir) == installed)
        #expect(try Data(contentsOf: installed.runtimeLibraryURL) == dylibPayload)
        #expect(!fileManager.fileExists(atPath: installDir.appendingPathComponent("EXTRA.txt").path))

        // Security check: replacing a required file with a symlink must be rejected.
        let decoy = root.appendingPathComponent("decoy.dylib")
        try dylibPayload.write(to: decoy)
        try fileManager.removeItem(at: installed.runtimeLibraryURL)
        try fileManager.createSymbolicLink(at: installed.runtimeLibraryURL, withDestinationURL: decoy)
        #expect(LipReadingModelStore.installedFiles(in: installDir) == nil)

        try LipReadingModelStore.removeInstalledFiles(in: installDir)
        #expect(!fileManager.fileExists(atPath: installed.modelURL.path))
        #expect(!fileManager.fileExists(atPath: installed.tokensURL.path))
        #expect(!fileManager.fileExists(atPath: installed.runtimeLibraryURL.path))
    }

    @Test
    func modelStoreUpdatesSameURLAtomicallyWhileStillVerifyingRuntimeChecksum() async throws {
        let fileManager = FileManager.default
        let root = fileManager.temporaryDirectory.appendingPathComponent("zisla-lip-update-\(UUID().uuidString)")
        defer { try? fileManager.removeItem(at: root) }
        let installDir = root.appendingPathComponent("install", isDirectory: true)
        let manifest = try Self.modelFixture(in: root)
        let original = try await LipReadingModelStore.install(into: installDir, manifest: manifest)
        let oldModelBytes = try Data(contentsOf: original.modelURL)
        let oldTokensBytes = try Data(contentsOf: original.tokensURL)

        // Same URLs now serve updated model & vocabulary bytes with different checksums.
        let newModelBytes = Data("updated-model-weights-v2-longer".utf8)
        let newTokensBytes = Data(#"{"tokens":["a","b","c"]}"#.utf8)
        try newModelBytes.write(to: manifest.modelURL)
        try newTokensBytes.write(to: manifest.tokensURL)

        // Normal install rejects new checksum; update mode accepts valid updated files atomically.
        await #expect(throws: LipReadingDownloadError.self) {
            _ = try await LipReadingModelStore.install(into: installDir, manifest: manifest)
        }
        #expect(try Data(contentsOf: original.modelURL) == oldModelBytes)

        let updated = try await LipReadingModelStore.install(
            into: installDir,
            manifest: manifest,
            allowUpdatedModelChecksum: true
        )
        #expect(try Data(contentsOf: updated.modelURL) == newModelBytes)
        #expect(try Data(contentsOf: updated.tokensURL) == newTokensBytes)

        // Invalid tokens JSON or bad runtime archive checksum keeps existing installed files intact.
        try Data("not-json".utf8).write(to: manifest.tokensURL)
        await #expect(throws: LipReadingDownloadError.checksumMismatch(file: LipReadingModelManifest.tokensFileName)) {
            _ = try await LipReadingModelStore.install(
                into: installDir,
                manifest: manifest,
                allowUpdatedModelChecksum: true
            )
        }
        #expect(try Data(contentsOf: updated.tokensURL) == newTokensBytes)

        try newTokensBytes.write(to: manifest.tokensURL)
        let badRuntime = LipReadingModelManifest(
            modelURL: manifest.modelURL,
            modelSHA256: manifest.modelSHA256,
            tokensURL: manifest.tokensURL,
            tokensSHA256: manifest.tokensSHA256,
            runtimeArchiveURL: manifest.runtimeArchiveURL,
            runtimeArchiveSHA256: String(repeating: "f", count: 64),
            runtimeArchiveMember: manifest.runtimeArchiveMember
        )
        await #expect(throws: LipReadingDownloadError.checksumMismatch(file: "onnxruntime.tgz")) {
            _ = try await LipReadingModelStore.install(
                into: installDir,
                manifest: badRuntime,
                allowUpdatedModelChecksum: true
            )
        }
        #expect(try Data(contentsOf: updated.modelURL) == newModelBytes)
        #expect(oldTokensBytes != newTokensBytes)
    }

    @Test
    func mirrorFailuresRetryOnlyRemoteErrorsAndPreserveInstalledFiles() async throws {
        final class MirrorProtocol: URLProtocol, @unchecked Sendable {
            override class func canInit(with request: URLRequest) -> Bool { true }
            override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

            override func startLoading() {
                let url = request.url!
                switch url.lastPathComponent {
                case "timeout":
                    client?.urlProtocol(self, didFailWithError: URLError(.timedOut))
                case "cancelled":
                    client?.urlProtocol(self, didFailWithError: URLError(.cancelled))
                case "disk-full":
                    client?.urlProtocol(self, didFailWithError: CocoaError(.fileWriteOutOfSpace))
                default:
                    let status = url.host == "backup.invalid" ? 404 : 503
                    let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
                    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                    client?.urlProtocol(self, didLoad: Data("error".utf8))
                    client?.urlProtocolDidFinishLoading(self)
                }
            }

            override func stopLoading() {}
        }

        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MirrorProtocol.self]
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-lip-mirrors-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let names = [LipReadingModelManifest.tokensFileName, LipReadingModelManifest.modelFileName,
                     LipReadingModelManifest.runtimeLibraryFileName]
        for name in names {
            try Data(name.utf8).write(to: root.appendingPathComponent(name))
        }

        func install(_ failure: String, fallback: Bool = true) async throws {
            let primary = URL(string: "https://primary.invalid/")!
            let manifest = LipReadingModelManifest(
                modelURL: primary.appendingPathComponent(LipReadingModelManifest.modelFileName),
                tokensURL: primary.appendingPathComponent(failure),
                fallbackModelBaseURL: fallback ? URL(string: "https://backup.invalid/") : nil
            )
            _ = try await LipReadingModelStore.install(into: root, manifest: manifest, sessionConfiguration: configuration)
        }

        for failure in ["timeout", "unavailable"] {
            await #expect(throws: LipReadingDownloadError.httpError(404)) { try await install(failure) }
        }
        await #expect(throws: LipReadingDownloadError.httpError(503)) { try await install("unavailable", fallback: false) }
        await #expect(throws: LipReadingDownloadError.cancelled) { try await install("cancelled") }
        await #expect {
            try await install("disk-full")
        } throws: { error in
            (error as? CocoaError)?.code == .fileWriteOutOfSpace
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).sorted() == names.sorted())
        for name in names {
            #expect(try Data(contentsOf: root.appendingPathComponent(name)) == Data(name.utf8))
        }
    }

    @Test
    func runtimeRetriesTheOfficialAssetWithTheSameChecksumOnlyForTheBundledURL() async throws {
        final class RuntimeProtocol: URLProtocol, @unchecked Sendable {
            override class func canInit(with request: URLRequest) -> Bool { request.url?.scheme == "https" }
            override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

            override func startLoading() {
                let url = request.url!
                #if arch(arm64)
                    let asset = "743056151"
                #else
                    let asset = "308474652"
                #endif
                let api = "https://api.github.com/repos/microsoft/onnxruntime/releases/assets/" + asset
                guard url.absoluteString == api, request.value(forHTTPHeaderField: "Accept") == "application/octet-stream" else {
                    client?.urlProtocol(self, didFailWithError: URLError(.timedOut))
                    return
                }
                let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: Data("corrupt archive".utf8))
                client?.urlProtocolDidFinishLoading(self)
            }

            override func stopLoading() {}
        }

        let root = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-lip-runtime-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("fixture")
        try Data("fixture".utf8).write(to: source)
        let hash = try LipReadingModelStore.sha256Hex(of: source)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [RuntimeProtocol.self]
        func install(_ runtimeURL: URL) async throws {
            let manifest = LipReadingModelManifest(
                modelURL: source, modelSHA256: hash, tokensURL: source, tokensSHA256: hash,
                runtimeArchiveURL: runtimeURL
            )
            _ = try await LipReadingModelStore.install(into: root, manifest: manifest, sessionConfiguration: configuration)
        }
        await #expect(throws: LipReadingDownloadError.checksumMismatch(file: "onnxruntime.tgz")) {
            try await install(LipReadingModelManifest.defaultRuntimeArchiveURL)
        }
        await #expect {
            try await install(URL(string: "https://custom.invalid/runtime.tgz")!)
        } throws: { error in
            (error as? URLError)?.code == .timedOut
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path) == ["fixture"])
    }

    @Test
    func cancellingAfterExtractionLeavesThePreviousInstallationUntouched() async throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent("zisla-lip-staging-\(UUID())")
        defer { try? manager.removeItem(at: root) }
        let manifest = try Self.modelFixture(in: root)
        let directory = root.appendingPathComponent("installed")
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        let names = [LipReadingModelManifest.tokensFileName, LipReadingModelManifest.modelFileName,
                     LipReadingModelManifest.runtimeLibraryFileName]
        for name in names { try Data(name.utf8).write(to: directory.appendingPathComponent(name)) }

        let task = Task {
            try await LipReadingModelStore.install(into: directory, manifest: manifest) { progress in
                if progress == 0.99 { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }
        await #expect(throws: CancellationError.self) { _ = try await task.value }
        #expect(try manager.contentsOfDirectory(atPath: directory.path).sorted() == names.sorted())
        for name in names {
            #expect(try Data(contentsOf: directory.appendingPathComponent(name)) == Data(name.utf8))
        }
    }

    @Test
    func cancelledInstallDoesNotRecreateTheModelDirectory() async {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-lip-cancel-\(UUID())")
        defer { try? FileManager.default.removeItem(at: directory) }
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await LipReadingModelStore.install(into: directory)
        }
        await #expect(throws: CancellationError.self) { _ = try await task.value }
        #expect(!FileManager.default.fileExists(atPath: directory.path))
    }

    @Test @MainActor
    func cancellingDownloadRestoresInstallStateAndAllowsImmediateRetry() throws {
        let name = "zisla-lip-cancel-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer {
            defaults.removePersistentDomain(forName: name)
            try? FileManager.default.removeItem(at: directory)
        }
        let monitor = AIStateMonitor(directoryURL: directory, activityDetectors: [])
        let otherTasks = monitor.state.tasks
        let manifest = try Self.modelFixture(in: directory.appendingPathComponent("sources"))
        let plugin = LipReadingPlugin(
            settingsStore: FeatureSettingsStore(defaults: defaults), modelDirectory: directory
        )
        plugin.startDownload(manifest: manifest)
        plugin.refreshState()
        #expect(plugin.downloadStates[.english] == .downloading(0))
        #expect(plugin.downloadStates[.english]?.progress == 0)
        #expect(monitor.inAppTasks.isEmpty)
        plugin.startDownload(manifest: manifest)
        #expect(monitor.inAppTasks.isEmpty)
        plugin.cancelDownload(.english)
        #expect(plugin.downloadStates[.english] == .notInstalled)
        #expect(monitor.state.tasks == otherTasks)

        for file in [LipReadingModelManifest.tokensFileName, LipReadingModelManifest.modelFileName,
                     LipReadingModelManifest.runtimeLibraryFileName] {
            try Data(file.utf8).write(to: directory.appendingPathComponent(file))
        }
        plugin.startDownload(manifest: manifest)
        #expect(plugin.downloadStates[.english] == .downloading(0))
        plugin.shutdown()
        #expect(plugin.downloadStates[.english] == .installed)
        #expect(monitor.state.tasks == otherTasks)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func downloadFailureSurvivesRetryWithoutEnteringAIWorkTasks() async throws {
        let name = "zisla-lip-retry-\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        defer {
            defaults.removePersistentDomain(forName: name)
            try? FileManager.default.removeItem(at: root)
        }
        let directory = root.appendingPathComponent("installed")
        let manifest = try Self.modelFixture(in: root)
        let monitor = AIStateMonitor(directoryURL: root, activityDetectors: [])
        let plugin = LipReadingPlugin(
            settingsStore: FeatureSettingsStore(defaults: defaults), modelDirectory: directory
        )
        defer { plugin.shutdown() }
        let corrupt = LipReadingModelManifest(modelURL: manifest.modelURL, tokensURL: manifest.tokensURL)
        try await #require(plugin.startDownload(manifest: corrupt)).value
        let expected = LipReadingDownloadError.checksumMismatch(file: LipReadingModelManifest.tokensFileName)
        plugin.refreshState()
        #expect(plugin.downloadStates[.english] == .failed(expected.localizedDescription))
        #expect(monitor.state.tasks.isEmpty)
        #expect(LipReadingModelStore.installedFiles(in: directory) == nil)

        plugin.startDownload(manifest: corrupt)
        plugin.cancelDownload(.english)
        try await #require(plugin.startDownload(manifest: manifest)).value
        #expect(plugin.downloadStates[.english] == .installed)
        #expect(LipReadingModelStore.installedFiles(in: directory) != nil)
        #expect(monitor.state.tasks.isEmpty)
        plugin.deleteModel(.english)
        #expect(plugin.downloadStates[.english] == .notInstalled)
        #expect(LipReadingModelStore.installedFiles(in: directory) == nil)
    }

    @Test @MainActor
    func pluginUpdatePreservesInstalledStateOnFailureAndCoversLocalizationKeys() async throws {
        let name = "zisla-lip-update-plugin-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        defer {
            defaults.removePersistentDomain(forName: name)
            try? FileManager.default.removeItem(at: root)
        }
        let directory = root.appendingPathComponent("installed")
        let manifest = try Self.modelFixture(in: root)
        let plugin = LipReadingPlugin(
            settingsStore: FeatureSettingsStore(defaults: defaults),
            modelDirectory: directory
        )
        defer { plugin.shutdown() }
        try await #require(plugin.startDownload(manifest: manifest)).value
        #expect(plugin.downloadStates[.english] == .installed)

        let updatedBytes = Data("updated-plugin-weights-v2".utf8)
        try updatedBytes.write(to: manifest.modelURL)
        try await #require(plugin.startUpdate(manifest: manifest)).value
        #expect(plugin.downloadStates[.english] == .installed)
        #expect(plugin.updateErrors[.english] == nil)
        let installed = try #require(LipReadingModelStore.installedFiles(in: directory))
        #expect(try Data(contentsOf: installed.modelURL) == updatedBytes)

        let badTokens = manifest.tokensURL
        try Data("bad".utf8).write(to: badTokens)
        try await #require(plugin.startUpdate(manifest: manifest)).value
        #expect(plugin.downloadStates[.english] == .installed)
        #expect(plugin.updateErrors[.english] != nil)
        #expect(try Data(contentsOf: installed.modelURL) == updatedBytes)

        // Verify all 17 locales contain the new update keys with matching placeholders.
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let localizationRoot = packageRoot.appendingPathComponent("Resources/Localization", isDirectory: true)
        for language in AppLanguage.allCases {
            let url = localizationRoot.appendingPathComponent("\(language.rawValue).lproj/Localizable.strings")
            let table = try #require(NSDictionary(contentsOf: url) as? [String: String])
            for key in ["更新模型", "更新失败", "更新失败：%@"] {
                let value = try #require(table[key], "Missing '\(key)' in \(language.rawValue)")
                #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if key.contains("%@") {
                    #expect(value.contains("%@"), "Missing %@ in '\(key)' for \(language.rawValue)")
                }
            }
        }
    }

    @Test @MainActor
    func installedSettingsRowMergesUpdateIntoSingleCapsule() async throws {
        let name = "zisla-lip-settings-merged-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        defer {
            defaults.removePersistentDomain(forName: name)
            try? FileManager.default.removeItem(at: root)
        }
        let directory = root.appendingPathComponent("installed")
        let manifest = try Self.modelFixture(in: root)
        let plugin = LipReadingPlugin(
            settingsStore: FeatureSettingsStore(defaults: defaults),
            modelDirectory: directory
        )
        defer { plugin.shutdown() }
        try await #require(plugin.startDownload(manifest: manifest)).value
        #expect(plugin.downloadStates[.english] == .installed)

        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let locale = AppLocalization.currentLanguage.locale
        let host = NSHostingView(
            rootView: LipReadingSettingsView(plugin: plugin)
                .environment(\.locale, locale)
                .frame(width: 658)
        )
        let panel = NSPanel(
            contentRect: CGRect(x: -10000, y: 0, width: 658, height: 320),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        panel.isReleasedWhenClosed = false
        panel.contentView = host
        defer { panel.contentView = nil; panel.close() }
        for _ in 0..<4 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
        }
        func allElements(in object: NSObject) -> [NSObject] {
            guard object.responds(to: NSSelectorFromString("accessibilityChildren")) else { return [object] }
            let children = object.value(forKey: "accessibilityChildren") as? [NSObject] ?? []
            return [object] + children.flatMap { allElements(in: $0) }
        }
        let buttons = allElements(in: host).compactMap { element -> String? in
            guard element.responds(to: NSSelectorFromString("accessibilityRole")),
                  element.value(forKey: "accessibilityRole") as? String == NSAccessibility.Role.button.rawValue,
                  element.responds(to: NSSelectorFromString("accessibilityLabel")) else {
                return nil
            }
            return element.value(forKey: "accessibilityLabel") as? String
        }
        #expect(buttons.filter { $0 == AppLocalization.text("更新模型") }.count == 1)
        #expect(buttons.contains(AppLocalization.string("删除", locale: locale)))
        #expect(!buttons.contains(AppLocalization.text("下载完成")))
    }

    #if DEBUG
        @Test @MainActor
        func simulatedUpdateCompletesAndCancelsCleanly() async throws {
            let name = "zisla-lip-simulated-update-\(UUID().uuidString)"
            let defaults = try #require(UserDefaults(suiteName: name))
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(name)
            defer {
                defaults.removePersistentDomain(forName: name)
                try? FileManager.default.removeItem(at: root)
            }
            let directory = root.appendingPathComponent("installed")
            let manifest = try Self.modelFixture(in: root)
            let plugin = LipReadingPlugin(
                settingsStore: FeatureSettingsStore(defaults: defaults),
                modelDirectory: directory
            )
            defer { plugin.shutdown() }
            try await #require(plugin.startDownload(manifest: manifest)).value
            #expect(plugin.downloadStates[.english] == .installed)

            try await #require(plugin.startSimulatedUpdate(.english, pause: { _ in })).value
            #expect(plugin.downloadStates[.english] == .installed)
            #expect(plugin.updateErrors[.english] == nil)

            try await #require(plugin.startSimulatedUpdate(.english, pause: { _ in throw CancellationError() })).value
            #expect(plugin.downloadStates[.english] == .installed)
            #expect(plugin.updateErrors[.english] == nil)
        }
    #endif

    @Test
    func mirrorsUseLowercaseRepositoryNameAndRegionalPriority() {
        let domestic = LipReadingModelManifest.resolved(environment: [:], regionCode: "CN")
        let international = LipReadingModelManifest.resolved(environment: [:], regionCode: "US")
        let modelScope = "https://modelscope.cn/models/wzz6423/zisla-lip-reading/resolve/553c48d28dde5980c9dc16f18d8561296fded12c/"
        let huggingFace = "https://huggingface.co/wzz6423/zisla-lip-reading/resolve/0b232a7d002c95214bd40d1b684176e6edb425da/"
        #expect(domestic.modelURL.absoluteString == modelScope + "lipread_ctc.int8.onnx?view=false")
        #expect(domestic.tokensURL.absoluteString == modelScope + "tokens.json?view=false")
        #expect(international.modelURL.absoluteString == huggingFace + "lipread_ctc.int8.onnx")
        #expect(international.tokensURL.absoluteString == huggingFace + "tokens.json")
        #expect(domestic.fallbackModelBaseURL?.appendingPathComponent("tokens.json") == international.tokensURL)
        #expect(international.fallbackModelBaseURL?.appendingPathComponent("lipread_ctc.int8.onnx") == domestic.modelURL)
        #expect(LipReadingModelManifest.resolved(environment: [:], regionCode: nil) == international)
        #expect(domestic.modelSHA256 == international.modelSHA256)
        #expect(domestic.tokensSHA256 == international.tokensSHA256)
        #expect(domestic.runtimeArchiveURL == international.runtimeArchiveURL)
    }

    @Test
    func mandarinManifestUsesMatchedRegionalWeightsAndSeparateVocabulary() {
        let domestic = LipReadingModelManifest.resolved(language: .mandarin, regionCode: "CN")
        let other = LipReadingModelManifest.resolved(language: .mandarin, regionCode: "US")
        #expect(domestic.language == .mandarin && other.language == .mandarin)
        #expect(domestic.modelURL.host == "modelscope.cn")
        #expect(other.modelURL.host == "huggingface.co")
        #expect(domestic.modelURL.lastPathComponent == "model_avg_cncvs_2_3_cnvsrc.pth")
        #expect(domestic.fallbackModelBaseURL?.appendingPathComponent(domestic.modelURL.lastPathComponent) == other.modelURL)
        #expect(other.fallbackModelBaseURL?.appendingPathComponent(other.modelURL.lastPathComponent) == domestic.modelURL)
        #expect(domestic.modelSHA256 == other.modelSHA256 && domestic.modelSHA256 != LipReadingModelManifest.modelSHA256)
        #expect(domestic.tokensURL.lastPathComponent == "char_units.txt")
        #expect(domestic.tokensSHA256 == other.tokensSHA256 && domestic.tokensSHA256 != LipReadingModelManifest.tokensSHA256)
    }

    @Test
    func installingAndRemovingMandarinKeepsEnglishFilesAndRejectsLinkedWeights() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let directory = root.appendingPathComponent("installed")
        let english = try Self.modelFixture(in: root.appendingPathComponent("en"))
        let mandarin = try Self.modelFixture(in: root.appendingPathComponent("zh"), language: .mandarin)
        let first = try await LipReadingModelStore.install(into: directory, manifest: english)
        #expect(LipReadingModelStore.installedFiles(in: directory, language: .mandarin) == nil)
        let second = try await LipReadingModelStore.install(into: directory, manifest: mandarin)
        #expect(second.modelURL.lastPathComponent == "cnvsrc2025.onnx")
        #expect(second.tokensURL.lastPathComponent == "char_units.txt")
        #expect(LipReadingModelStore.installedFiles(in: directory, language: .mandarin) == second)
        let weights = second.directory.appendingPathComponent("model_avg_cncvs_2_3_cnvsrc.pth")
        #expect(try Data(contentsOf: weights) == Data(contentsOf: mandarin.modelURL))
        try FileManager.default.removeItem(at: weights)
        try FileManager.default.createSymbolicLink(at: weights, withDestinationURL: first.modelURL)
        #expect(LipReadingModelStore.installedFiles(in: directory, language: .mandarin) == nil)
        try LipReadingModelStore.removeInstalledFiles(in: directory, language: .mandarin)
        #expect(try FileManager.default.contentsOfDirectory(atPath: second.directory.path).isEmpty)
        #expect(LipReadingModelStore.installedFiles(in: directory) == first)
        try FileManager.default.removeItem(at: second.directory)
        try FileManager.default.createSymbolicLink(at: second.directory, withDestinationURL: first.directory)
        try LipReadingModelStore.removeInstalledFiles(in: directory, language: .mandarin)
        #expect(LipReadingModelStore.installedFiles(in: directory) == first)
        await #expect(throws: (any Error).self) {
            _ = try await LipReadingModelStore.install(into: directory, manifest: mandarin)
        }
        #expect(LipReadingModelStore.installedFiles(in: directory) == first)
    }

    @Test
    func manifestOverrideAllowsOnlyHTTPSBaseURLs() {
        let custom = LipReadingModelManifest.resolved(environment: [
            "ZISLA_LIP_READING_MODEL_BASE_URL": "https://example.com/custom",
        ], regionCode: "CN")
        #expect(custom.modelURL.absoluteString == "https://example.com/custom/lipread_ctc.int8.onnx")
        #expect(custom.tokensURL.absoluteString == "https://example.com/custom/tokens.json")
        #expect(custom.fallbackModelBaseURL == nil)

        for rejected in ["http://example.com/model", "file:///tmp/model", "https:///missing-host", "not a url"] {
            let fallback = LipReadingModelManifest.resolved(environment: [
                "ZISLA_LIP_READING_MODEL_BASE_URL": rejected,
            ], regionCode: "CN")
            #expect(fallback == LipReadingModelManifest.resolved(environment: [:], regionCode: "CN"))
        }
    }

    @Test
    func featureSettingsDefaultsLipReadingOffAndDecodesLegacyPayload() throws {
        #expect(!FeatureSettings.default.voiceLipReadingEnabled)
        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: Data("{}".utf8))
        #expect(!decoded.voiceLipReadingEnabled)
    }

    @Test
    func pluginDirectoryAndSettingsSearchExposeLipReadingPlugin() {
        let english = Locale(identifier: "en")
        for query in ["LipSense", "Lip Reading Enhancement", "Lip Reading", "plugin:\(LipReadingPlugin.id)"] {
            let results = PluginDirectoryResults(
                catalog: nil,
                installed: [],
                builtInOfficial: BuiltInOfficialPlugin.all,
                filter: .official,
                query: query,
                locale: english
            )
            #expect(results.builtInOfficial.map(\.id) == [LipReadingPlugin.id])

            let disabledSearch = SettingsSearchIndex.results(
                for: query, settings: .default, locale: english, displayCount: 1
            )
            #expect(disabledSearch.contains { $0.section == .plugins && $0.title == "LipSense" })
        }

        #expect(!SettingsSection.lipReading.isVisible(settings: .default, enabledPlugins: [.lipReading]))
        let enabledItems = SettingsSearchIndex.items(settings: .default, displayCount: 1, enabledPlugins: [.lipReading])
        #expect(enabledItems.filter { $0.section == .lipReading }.isEmpty)
        #expect(enabledItems.contains { $0.section == .plugins && $0.title == "LipSense" })
        #expect(Set(enabledItems.filter { $0.section == .voice }.map(\.title)).isSuperset(of: [
            "LipSense（英文）", "LipSense（中文）",
        ]))
        #expect(enabledItems.contains { $0.section == .permissions && $0.title == OnboardingPermissionID.camera.titleKey })

        let legacySearch = SettingsSearchIndex.results(
            for: "唇读增强", settings: .default, locale: AppLanguage.simplifiedChinese.locale,
            displayCount: 1, enabledPlugins: [.lipReading]
        )
        #expect(legacySearch.contains { $0.section == .plugins && $0.title == "LipSense" })
    }

    @Test
    func voiceSettingsOwnTheCombinedRecognitionControlAndPluginPageHasNoSecondSwitch() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let settings = try String(contentsOf: root.appendingPathComponent("Sources/Zisla/SettingsView.swift"), encoding: .utf8)
        let groupStart = try #require(settings.range(of: "private var voiceInputGroup: some View"))
        let groupEnd = try #require(settings[groupStart.upperBound...].range(of: "private var petContent: some View"))
        let group = String(settings[groupStart.lowerBound..<groupEnd.lowerBound])
        #expect(group.contains("voiceInputHotkeyPreset"))
        #expect(group.contains("voiceInputLanguage"))
        #expect(group.contains("title: \"组合识别\""))
        #expect(group.contains("lipReading.downloadStates"))
        #expect(group.contains("LipReadingLanguage.allCases"))
        #expect(group.contains("lipReading.startDownload(language)"))
        #expect(group.contains("lipReading.deleteModel(language)"))
        #expect(group.contains("AVCaptureDevice.authorizationStatus(for: .video) != .authorized"))
        #expect(group.contains(".permissions, searchTarget: .row(OnboardingPermissionID.camera.titleKey)"))
        #expect(group.contains("voiceLipReadingDefaultMode"))
        #expect(group.contains("if !lipReading.isEnabled { primaryVoiceHotkeyRow }"))
        let picker = try #require(group.range(of: "title: \"默认识别方式\""))
        let primary = try #require(group[picker.upperBound...].range(of: "primaryVoiceHotkeyRow"))
        #expect(group[primary.upperBound...].contains("mode != model.settingsStore.settings.voiceLipReadingDefaultMode"))
        #expect(group[primary.upperBound...].contains("optionalVoiceHotkeyRow(mode)"))
        #expect(group.contains("voiceCombinedHotkey"))
        #expect(group.contains("voiceAudioOnlyHotkey"))
        #expect(group.contains("voiceLipOnlyHotkey"))
        #expect(group.contains(".fixedSize()"))
        #expect(group.components(separatedBy: ".fixedSize()").count - 1 >= 5)

        let pluginDirectory = try String(
            contentsOf: root.appendingPathComponent("Sources/Zisla/PluginSettingsView.swift"),
            encoding: .utf8
        )
        #expect(pluginDirectory.contains("case .lipReading: Binding(get: { lipReading.isEnabled }"))
        #expect(pluginDirectory.contains("if enabled.wrappedValue, plugin.hasSettingsPage"))
        #expect(BuiltInOfficialPlugin.all.first { $0.section == .lipReading }?.hasSettingsPage == false)
        #expect(pluginDirectory.contains(#"Toggle(AppLocalization.text("启用"), isOn: enabled)"#))
    }

    @Test(arguments: AppLanguage.allCases)
    func lipReadingAndCombinationSettingsAreLocalized(language: AppLanguage) throws {
        let keys = [
            "唇读增强",
            "用于英文唇语识别的 INT8 ONNX 模型与本地运行时，仅在本机运行。",
            "组合识别",
            "识别语言",
            "跟随系统",
            "LipSense（英文）",
            "LipSense（中文）",
            "用于中文唇语识别的本地模型和运行时。模型约 1.1 GB，仅限非商业研究使用。",
            "打开插件",
            "管理模型",
            "系统语音识别支持中文和英文。启用 LipSense、下载对应语言模型并授权摄像头后，LipSense 会辅助相同语言的灵动岛和插件语音输入。没有对应模型时，系统语音识别照常工作。",
            "正在下载 %ld%%",
            "下载失败：%@",
            "音频与唇读",
            "仅语音",
            "仅唇读",
            "默认识别方式",
            "主快捷键默认使用的识别方式",
            "组合识别快捷键",
            "按下后同时使用语音与唇读识别",
            "单独语音快捷键",
            "按下后仅使用麦克风语音识别",
            "单独唇读快捷键",
            "按下后仅使用摄像头唇读识别，无需麦克风",
            "请先在「设置 → 插件」中启用 LipSense",
            "请先在「设置 → 语音输入」中下载当前语言模型",
            "未获得摄像头权限。请在系统设置的“隐私与安全性 > 摄像头”中允许 zisla。",
            "正在唇读识别",
            "正在准备唇读识别",
            "正在唇读识别…",
            "已启用",
        ]

        let table = try Self.localizationTable(language: language)
        let english = try Self.localizationTable(language: .english)
        #expect(table[LipReadingPlugin.titleKey] == "LipSense")
        #expect(AppLocalization.string(LipReadingPlugin.titleKey, locale: language.locale) == "LipSense")
        #expect(table[OnboardingPermissionID.camera.bodyKey]?.contains("LipSense") == true)
        let usage = try Self.localizationTable(language: language, name: "InfoPlist")
        #expect(usage["NSCameraUsageDescription"]?.contains("LipSense") == true)
        for key in keys {
            let translated = try #require(table[key], "\(language.rawValue) is missing \(key)")
            #expect(!translated.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(Self.placeholders(translated) == Self.placeholders(key),
                    "\(language.rawValue) changed placeholders in \(key)")
            #expect(AppLocalization.string(key, locale: language.locale) == translated)
            if language != .english && language != .simplifiedChinese {
                #expect(translated != english[key], "\(language.rawValue) copied English for \(key)")
            }
        }
    }

    @Test
    func lipReadingModeAndDedicatedHotkeysPersistAndCheckConflicts() throws {
        var settings = FeatureSettings.default
        settings.voiceInputEnabled = true
        settings.voiceLipReadingEnabled = false
        settings.voiceTranslationEnabled = false
        let combined = VoiceInputHotkeyPreset(keyCode: 18, carbonModifiers: 0x1000 | 0x0800, keyDisplayName: "1")
        let audioOnly = VoiceInputHotkeyPreset(keyCode: 19, carbonModifiers: 0x1000 | 0x0800, keyDisplayName: "2")
        let lipOnly = VoiceInputHotkeyPreset(keyCode: 20, carbonModifiers: 0x1000 | 0x0800, keyDisplayName: "3")
        settings.voiceLipReadingDefaultMode = .lipOnly
        settings.voiceCombinedHotkey = combined
        settings.voiceAudioOnlyHotkey = audioOnly
        settings.voiceLipOnlyHotkey = lipOnly
        #expect(settings.activeVoiceInputHotkeys.count == 1)

        settings.voiceLipReadingEnabled = true
        #expect(settings.activeVoiceInputBindings.map(\.mode) == [.lipOnly, .audioAndLip, .voiceOnly])
        #expect(settings.recordingShortcutConflict(for: lipOnly) == nil)
        settings.voiceLipReadingDefaultMode = .voiceOnly
        #expect(settings.recordingShortcutConflict(for: lipOnly) == "单独唇读快捷键")
        settings.voiceLipReadingDefaultMode = .lipOnly
        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.voiceLipReadingDefaultMode == .lipOnly)
        #expect(decoded.voiceCombinedHotkey == combined)
        #expect(decoded.voiceAudioOnlyHotkey == audioOnly)
        #expect(decoded.voiceLipOnlyHotkey == lipOnly)
    }

    @Test @MainActor
    func lipOnlyStartValidatesPluginModelAndCameraPermission() async throws {
        let name = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: name))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        let store = FeatureSettingsStore(defaults: defaults)
        store.settings.voiceInputLanguage = .english
        let plugin = LipReadingPlugin(settingsStore: store, modelDirectory: root.appendingPathComponent("models"))
        defer {
            plugin.shutdown()
            defaults.removePersistentDomain(forName: name)
            try? FileManager.default.removeItem(at: root)
        }
        let controller = VoiceInputController(transcriptOnly: true)
        controller.lipReading = plugin
        controller.cameraAuthorizationStatus = { .denied }

        controller.start(mode: .lipOnly)
        #expect(controller.activeRecognitionMode == .lipOnly)
        #expect(controller.errorDescription == AppLocalization.text("请先在「设置 → 插件」中启用 LipSense"))
        #expect(!controller.isRecording && !controller.isPreparing)

        plugin.isEnabled = true
        controller.start(mode: .lipOnly)
        #expect(controller.errorDescription == AppLocalization.text("请先在「设置 → 语音输入」中下载当前语言模型"))

        let english = try Self.modelFixture(in: root.appendingPathComponent("en"))
        try await #require(plugin.startDownload(manifest: english)).value
        controller.start(mode: .lipOnly)
        #expect(controller.errorDescription == AppLocalization.text("未获得摄像头权限。请在系统设置的“隐私与安全性 > 摄像头”中允许 zisla。"))
    }

    @Test @MainActor
    func combinedRecognitionTrailingButtonKeepsReadableWidthAcrossLocales() async throws {
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        for language in [AppLanguage.simplifiedChinese, .english, .arabic] {
            let title = AppLocalization.string("打开插件", locale: language.locale)
            let row = HStack(spacing: 10) {
                Image(systemName: "waveform.badge.mic")
                    .frame(width: 32, height: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(AppLocalization.string("组合识别", locale: language.locale))
                        .font(.system(size: 13, weight: .medium))
                    Text(AppLocalization.string(
                        "系统语音识别支持中文和英文。启用 LipSense 后，已下载且语言匹配的模型会辅助所有灵动岛和插件语音输入。未下载模型时，系统语音识别照常工作。",
                        locale: language.locale
                    ))
                    .font(.system(size: 11))
                }
                .layoutPriority(1)
                Spacer(minLength: 8)
                Button(title) {}
                    .buttonStyle(SettingsTintedButtonStyle())
                    .fixedSize()
            }
            .padding(.horizontal, 16)
            .frame(width: 560, height: 88)
            .environment(\.locale, language.locale)
            .environment(\.layoutDirection, language == .arabic ? .rightToLeft : .leftToRight)

            let host = NSHostingView(rootView: row)
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 88),
                                  styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            defer { window.contentView = nil; window.close() }
            host.layoutSubtreeIfNeeded()
            for _ in 0..<3 {
                host.layoutSubtreeIfNeeded()
                await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
            }
            var foundWidth: CGFloat?
            var stack: [NSObject] = [host]
            while let current = stack.popLast() {
                let role = current.responds(to: NSSelectorFromString("accessibilityRole"))
                    ? current.value(forKey: "accessibilityRole") as? String : nil
                let label = (current.responds(to: NSSelectorFromString("accessibilityLabel"))
                    ? current.value(forKey: "accessibilityLabel") as? String : nil)
                    ?? (current.responds(to: NSSelectorFromString("accessibilityTitle"))
                        ? current.value(forKey: "accessibilityTitle") as? String : nil)
                    ?? ""
                if role == NSAccessibility.Role.button.rawValue, label == title,
                   let frame = current.value(forKey: "accessibilityFrame") as? NSRect {
                    foundWidth = frame.width
                    break
                }
                if let children = current.value(forKey: "accessibilityChildren") as? [NSObject] {
                    stack.append(contentsOf: children)
                }
            }
            let width = try #require(foundWidth, "Could not locate trailing button for \(language.rawValue)")
            #expect(width >= 60, "\(language.rawValue) button crushed to \(width)pt")
        }
    }

    @Test
    func nativeMandarinInstallAndInferenceWhenFixtureEnvIsSet() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let path = environment["ZISLA_LIP_READING_TEST_ZH_ROOT"] else { return }
        let source = URL(filePath: path, directoryHint: .isDirectory)
        let manifest = LipReadingModelManifest.resolved(language: .mandarin)
        let local = LipReadingModelManifest(
            language: .mandarin,
            modelURL: source.appendingPathComponent(manifest.modelURL.lastPathComponent),
            modelSHA256: manifest.modelSHA256,
            tokensURL: source.appendingPathComponent(manifest.tokensURL.lastPathComponent),
            tokensSHA256: manifest.tokensSHA256,
            runtimeArchiveURL: source.appendingPathComponent("runtime.tgz")
        )
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let files = try await LipReadingModelStore.install(into: directory, manifest: local)
        #expect(LipReadingModelStore.installedFiles(in: directory) == nil)
        let session = try LipReadingONNXSession(
            dylibURL: files.runtimeLibraryURL, modelURL: files.modelURL, tokensURL: files.tokensURL, language: .mandarin
        )
        defer { session.unload() }
        let crops = try Data(contentsOf: source.appendingPathComponent("test.crops"))
        let text = try session.recognize(crops: Array(crops))
        #expect(text.unicodeScalars.contains { $0.properties.isIdeographic })
        if let expected = environment["ZISLA_LIP_READING_TEST_ZH_EXPECTED"] { #expect(text == expected) }
    }

    @Test
    func nativeONNXSessionOptInSmokeTestWhenFixtureEnvIsSet() throws {
        let env = ProcessInfo.processInfo.environment
        guard let modelDirPath = env["ZISLA_LIP_READING_TEST_MODEL_DIR"],
              let cropsPath = env["ZISLA_LIP_READING_TEST_CROPS"] else {
            return
        }
        let dir = URL(filePath: modelDirPath, directoryHint: .isDirectory)
        let files = try #require(LipReadingModelStore.installedFiles(in: dir))
        let crops = Array(try Data(contentsOf: URL(filePath: cropsPath)))
        let session = try LipReadingONNXSession(
            dylibURL: files.runtimeLibraryURL,
            modelURL: files.modelURL,
            tokensURL: files.tokensURL
        )
        defer { session.unload() }
        let text = try session.recognize(crops: crops)
        #expect(!text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    @Test
    func entitlementsEnableCameraUnderHardenedRuntime() throws {
        let packageURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let url = packageURL.appendingPathComponent("Resources/Zisla.entitlements")
        let plist = try #require(
            PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: Any]
        )
        #expect(plist["com.apple.security.device.camera"] as? Bool == true)
        #expect(plist["com.apple.security.cs.disable-library-validation"] as? Bool == true)
    }

    @Test
    func lipflowKitOptimizedKernelsMatchScalarReferenceBitExactly() throws {
        let width = 64
        let height = 48
        let box = FaceBox(x0: 7, y0: 5, x1: 55, y1: 41)

        // 420f full-range (full frame and sub-box)
        var pb420f: CVPixelBuffer?
        #expect(CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange, nil, &pb420f) == kCVReturnSuccess)
        let fullBuffer = try #require(pb420f)
        CVPixelBufferLockBaseAddress(fullBuffer, [])
        if let base = CVPixelBufferGetBaseAddressOfPlane(fullBuffer, 0) {
            let rowBytes = CVPixelBufferGetBytesPerRowOfPlane(fullBuffer, 0)
            let p = base.assumingMemoryBound(to: UInt8.self)
            for y in 0..<height {
                for x in 0..<width {
                    p[y * rowBytes + x] = UInt8((x * 7 + y * 13) & 0xFF)
                }
            }
        }
        CVPixelBufferUnlockBaseAddress(fullBuffer, [])

        let fullGray = try #require(GrayFrame(pixelBuffer: fullBuffer))
        for y in 0..<height {
            for x in 0..<width {
                #expect(fullGray.pixels[y * width + x] == UInt8((x * 7 + y * 13) & 0xFF))
            }
        }
        let subGray = try #require(GrayFrame(pixelBuffer: fullBuffer, box: box))
        #expect(subGray.width == box.width && subGray.height == box.height)
        for y in 0..<box.height {
            for x in 0..<box.width {
                #expect(subGray.pixels[y * box.width + x] == UInt8(((box.x0 + x) * 7 + (box.y0 + y) * 13) & 0xFF))
            }
        }

        // 420v video-range
        var pb420v: CVPixelBuffer?
        #expect(CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, nil, &pb420v) == kCVReturnSuccess)
        let videoBuffer = try #require(pb420v)
        CVPixelBufferLockBaseAddress(videoBuffer, [])
        if let base = CVPixelBufferGetBaseAddressOfPlane(videoBuffer, 0) {
            let rowBytes = CVPixelBufferGetBytesPerRowOfPlane(videoBuffer, 0)
            let p = base.assumingMemoryBound(to: UInt8.self)
            for y in 0..<height {
                for x in 0..<width {
                    p[y * rowBytes + x] = UInt8((x * 4 + y * 17) & 0xFF)
                }
            }
        }
        CVPixelBufferUnlockBaseAddress(videoBuffer, [])
        let videoGray = try #require(GrayFrame(pixelBuffer: videoBuffer, box: box))
        for y in 0..<box.height {
            for x in 0..<box.width {
                let raw = Int(UInt8(((box.x0 + x) * 4 + (box.y0 + y) * 17) & 0xFF))
                let expected = UInt8(min(max(((raw - 16) * 255 + 109) / 219, 0), 255))
                #expect(videoGray.pixels[y * box.width + x] == expected)
            }
        }

        // 32BGRA
        var pbBGRA: CVPixelBuffer?
        #expect(CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, nil, &pbBGRA) == kCVReturnSuccess)
        let bgraBuffer = try #require(pbBGRA)
        CVPixelBufferLockBaseAddress(bgraBuffer, [])
        if let base = CVPixelBufferGetBaseAddress(bgraBuffer) {
            let rowBytes = CVPixelBufferGetBytesPerRow(bgraBuffer)
            let p = base.assumingMemoryBound(to: UInt8.self)
            for y in 0..<height {
                let row = p + y * rowBytes
                for x in 0..<width {
                    row[4 * x] = UInt8((x * 3 + y) & 0xFF)
                    row[4 * x + 1] = UInt8((x * 5 + y * 2) & 0xFF)
                    row[4 * x + 2] = UInt8((x + y * 9) & 0xFF)
                    row[4 * x + 3] = 255
                }
            }
        }
        CVPixelBufferUnlockBaseAddress(bgraBuffer, [])
        let bgraGray = try #require(GrayFrame(pixelBuffer: bgraBuffer, box: box))
        for y in 0..<box.height {
            for x in 0..<box.width {
                let gx = box.x0 + x
                let gy = box.y0 + y
                let expected = Gray.fromBGR(
                    b: UInt8((gx * 3 + gy) & 0xFF),
                    g: UInt8((gx * 5 + gy * 2) & 0xFF),
                    r: UInt8((gx + gy * 9) & 0xFF)
                )
                #expect(bgraGray.pixels[y * box.width + x] == expected)
            }
        }

        // Warp interior, border, and out-of-bounds pixels vs scalar reference
        let srcW = 32
        let srcH = 24
        let srcPixels = (0..<(srcW * srcH)).map { UInt8(($0 * 29 + 11) & 0xFF) }
        let src = GrayFrame(width: srcW, height: srcH, pixels: srcPixels)
        let tf = Affine2D(a: 0.93, b: 0.14, tx: 3.5, ty: -2.25)
        let warped = Warp.affineLinear(src, tf, x0: -4, y0: -4, width: 42, height: 32)
        // Re-check against a fresh buffer prefilled with 255 to confirm out-of-bounds writes 0.
        var nonZeroDst = [UInt8](repeating: 255, count: 42 * 32)
        nonZeroDst.withUnsafeMutableBufferPointer { dst in
            Warp.affineLinear(src, tf, x0: -4, y0: -4, width: 42, height: 32, into: dst.baseAddress!)
        }
        #expect(nonZeroDst == warped)
        #expect(nonZeroDst[0] == 0)

        // Compare every pixel of Warp against the scalar reference formula.
        let det = tf.m[0] * tf.m[4] - tf.m[1] * tf.m[3]
        let invD = 1.0 / det
        let inv0 = tf.m[4] * invD
        let inv1 = -tf.m[1] * invD
        let inv3 = -tf.m[3] * invD
        let inv4 = tf.m[0] * invD
        let inv2 = -inv0 * tf.m[2] - inv1 * tf.m[5]
        let inv5 = -inv3 * tf.m[2] - inv4 * tf.m[5]
        func cvRound(_ v: Double) -> Int { Int(v.rounded(.toNearestOrEven)) }
        for j in 0..<32 {
            let y = Double(-4 + j)
            let X0 = cvRound((inv1 * y + inv2) * 1024.0) + 16
            let Y0 = cvRound((inv4 * y + inv5) * 1024.0) + 16
            for i in 0..<42 {
                let x = Double(-4 + i)
                let X = (X0 + cvRound(inv0 * x * 1024.0)) >> 5
                let Y = (Y0 + cvRound(inv3 * x * 1024.0)) >> 5
                let sx = min(max(X >> 5, Int(Int16.min)), Int(Int16.max))
                let sy = min(max(Y >> 5, Int(Int16.min)), Int(Int16.max))
                let expected: UInt8
                if sx >= srcW || sx + 1 < 0 || sy >= srcH || sy + 1 < 0 {
                    expected = 0
                } else {
                    let fx = X & 31
                    let fy = Y & 31
                    let w0 = (32 - fy) * (32 - fx) * 32
                    let w1 = (32 - fy) * fx * 32
                    let w2 = fy * (32 - fx) * 32
                    let w3 = fy * fx * 32
                    func at(_ xx: Int, _ yy: Int) -> Int {
                        (xx >= 0 && xx < srcW && yy >= 0 && yy < srcH) ? Int(srcPixels[yy * srcW + xx]) : 0
                    }
                    let sum = at(sx, sy) * w0 + at(sx + 1, sy) * w1 + at(sx, sy + 1) * w2 + at(sx + 1, sy + 1) * w3
                    expected = UInt8(min(max((sum + (1 << 14)) >> 15, 0), 255))
                }
                #expect(warped[j * 42 + i] == expected)
            }
        }

        // Parallel MouthCrops.rois (>= 16 frames) matches sequential MouthCrops.patch
        let cropFrames = (0..<24).map { idx in
            let px = (0..<(80 * 80)).map { UInt8(($0 + idx * 17) & 0xFF) }
            return GrayFrame(width: 80, height: 80, pixels: px, originX: 100, originY: 80)
        }
        let cropAnchors: [Anchors?] = (0..<24).map { idx in
            Anchors(
                rightEye: SIMD2(120 + Double(idx % 3), 100),
                leftEye: SIMD2(160 + Double(idx % 3), 100),
                noseBase: SIMD2(140, 125),
                mouth: SIMD2(140, 142)
            )
        }
        let batch = try #require(MouthCrops.rois(frames: cropFrames, anchors: cropAnchors))
        let lms = try #require(MouthCrops.interpolate(cropAnchors.map { $0.map { $0.points.map { SIMD2<Float>(Float($0.x), Float($0.y)) } } }))
        let stride = MouthCrops.crop * MouthCrops.crop
        for idx in 0..<24 {
            let single = MouthCrops.patch(cropFrames[idx], lms: lms, i: idx)
            #expect(Array(batch[(idx * stride)..<((idx + 1) * stride)]) == single)
        }

        // Normalize.frames matches Normalize.fill bit-for-bit
        let normFrames = Normalize.frames(batch, count: 24)
        var normFill = [Float](repeating: -999, count: normFrames.count)
        Normalize.fill(batch, count: 24) { idx, val in normFill[idx] = val }
        #expect(normFrames == normFill)
    }

    @Test
    func captureSessionThrottlingBoundsAndDeadlockFreeLifecycle() async {
        // Frame acceptance throttling and monotonicity
        #expect(LipReadingCaptureSession.shouldAcceptFrame(relativeTime: 0, lastAcceptedTime: nil))
        #expect(!LipReadingCaptureSession.shouldAcceptFrame(relativeTime: -0.01, lastAcceptedTime: nil))
        #expect(!LipReadingCaptureSession.shouldAcceptFrame(relativeTime: .nan, lastAcceptedTime: nil))
        #expect(!LipReadingCaptureSession.shouldAcceptFrame(relativeTime: 1.0 / 60.0, lastAcceptedTime: 0))
        #expect(LipReadingCaptureSession.shouldAcceptFrame(relativeTime: 1.0 / 30.0, lastAcceptedTime: 0))
        #expect(!LipReadingCaptureSession.shouldAcceptFrame(relativeTime: 0.02, lastAcceptedTime: 0.05))
        #expect(!LipReadingCaptureSession.shouldAcceptFrame(relativeTime: 0.05, lastAcceptedTime: 0.05))

        // Build crops boundary checks
        let dummyFrame = GrayFrame(width: 8, height: 8, pixels: [UInt8](repeating: 128, count: 64))
        let dummyAnchor = Anchors(
            rightEye: SIMD2(2, 2), leftEye: SIMD2(6, 2), noseBase: SIMD2(4, 4), mouth: SIMD2(4, 6)
        )
        let shortTimes = (0..<5).map { Double($0) / 30.0 }
        #expect(LipReadingCaptureSession.buildCrops(
            times: shortTimes,
            frames: Array(repeating: dummyFrame, count: shortTimes.count),
            anchors: Array(repeating: dummyAnchor, count: shortTimes.count)
        ) == nil)

        // 19.96s max duration produces <= 500 frames and succeeds; 20.04s exceeds 500 and is rejected.
        let maxTimes = stride(from: 0.0, through: LipReadingCaptureSession.maximumCaptureDuration, by: 0.04).map { $0 }
        #expect(Resample.indices(times: maxTimes).count <= LipReadingONNXSession.maximumFrames)
        let maxCrops = LipReadingCaptureSession.buildCrops(
            times: maxTimes,
            frames: Array(repeating: dummyFrame, count: maxTimes.count),
            anchors: Array(repeating: dummyAnchor, count: maxTimes.count)
        )
        #expect(maxCrops?.count == Resample.indices(times: maxTimes).count * MouthCrops.crop * MouthCrops.crop)

        #expect(LipReadingCaptureSession.buildCrops(
            times: maxTimes,
            frames: Array(repeating: dummyFrame, count: maxTimes.count),
            anchors: Array(repeating: dummyAnchor, count: maxTimes.count),
            expired: true
        ) == nil)

        let overMaxTimes = (0..<502).map { Double($0) * 0.04 }
        #expect(LipReadingCaptureSession.buildCrops(
            times: overMaxTimes,
            frames: Array(repeating: dummyFrame, count: overMaxTimes.count),
            anchors: Array(repeating: dummyAnchor, count: overMaxTimes.count)
        ) == nil)

        // Low effective FPS (< 15 fps) rejected.
        let sparseTimes = [0.0, 0.2, 0.4, 0.6, 0.8, 1.0]
        #expect(LipReadingCaptureSession.buildCrops(
            times: sparseTimes,
            frames: Array(repeating: dummyFrame, count: sparseTimes.count),
            anchors: Array(repeating: dummyAnchor, count: sparseTimes.count)
        ) == nil)

        // Rapid start/stop/cancel stress check for deadlock-free termination.
        for _ in 0..<5 {
            let capture = LipReadingCaptureSession(deviceProvider: { nil })
            capture.start()
            async let first = capture.stopAndExtractCrops()
            async let second = capture.stopAndExtractCrops()
            let (a, b) = await (first, second)
            #expect(a == nil && b == nil)
        }
        let cancelled = LipReadingCaptureSession(deviceProvider: { nil })
        cancelled.start()
        cancelled.cancel()
        #expect(await cancelled.extractCrops() == nil)
    }

    @Test
    func engineStripsUnknownTokensAndBoundsThreadRecommendation() {
        let threads = LipReadingONNXSession.recommendedIntraThreads()
        #expect((2...6).contains(threads))

        let tokens = Tokens(["<blank>", "<unk>", "▁HELLO", "▁WORLD", "<eos>"])
        // CTC greedy decoding drops blank, <unk>, and <eos> while continuing past an interior <eos>.
        #expect(LipReadingONNXSession.decodeTokenIDs([0, 1, 2, 2, 0, 1, 3, 4, 2], tokens: tokens) == "HELLO WORLD HELLO")
        #expect(LipReadingONNXSession.decodeTokenIDs([1, 0, 1], tokens: tokens).isEmpty)
    }

    @Test
    func lifecycleUnloadsLateLoadKeepsSharedLoadForActiveWaiterAndCancelsInference() async throws {
        // 1) unloadNow() during an in-flight load unloads the late-arriving session.
        let lateGate = DispatchSemaphore(value: 0)
        let loadStarted = AsyncSignal()
        let lateCounter = SessionCounter()
        let lateLifecycle = LipReadingModelLifecycle(
            sleep: { _ in try await Task.sleep(for: .seconds(60)) },
            sessionFactory: {
                lateCounter.recordLoad()
                loadStarted.signal()
                lateGate.wait()
                return StubLipReadingSession(counter: lateCounter, response: "LATE")
            }
        )
        let warmTask = Task { try await lateLifecycle.warmUp() }
        await loadStarted.wait()
        await lateLifecycle.unloadNow()
        lateGate.signal()
        await #expect(throws: CancellationError.self) { try await warmTask.value }
        #expect(!(await lateLifecycle.isLoaded))
        #expect(lateCounter.loads == 1 && lateCounter.unloads == 1)

        // 2) Cancelling one concurrent waiter must not unload the session for another waiter.
        let sharedCounter = SessionCounter()
        let sharedGate = DispatchSemaphore(value: 0)
        let sharedStarted = AsyncSignal()
        let sharedLifecycle = LipReadingModelLifecycle(
            sleep: { _ in try await Task.sleep(for: .seconds(60)) },
            sessionFactory: {
                sharedCounter.recordLoad()
                sharedStarted.signal()
                sharedGate.wait()
                return StubLipReadingSession(counter: sharedCounter, response: "SHARED")
            }
        )
        let waiter1 = Task { try await sharedLifecycle.warmUp() }
        await sharedStarted.wait()
        let waiter2 = Task { try await sharedLifecycle.warmUp() }
        waiter1.cancel()
        await Task.yield()
        sharedGate.signal()
        _ = try await waiter2.value
        #expect(await sharedLifecycle.isLoaded)
        #expect(sharedCounter.loads == 1 && sharedCounter.unloads == 0)
        await sharedLifecycle.unloadNow()
        #expect(sharedCounter.unloads == 1)

        // 3) Failed load does not double idleUnloadDelay.
        let clock = ControlledClock(Date(timeIntervalSince1970: 2_000))
        let failCounter = SessionCounter()
        let failLifecycle = LipReadingModelLifecycle(
            initialDelay: 30,
            reuseWindow: 30,
            maximumDelay: 300,
            now: { clock.current },
            sleep: { _ in try await Task.sleep(for: .seconds(60)) },
            sessionFactory: {
                failCounter.recordLoad()
                if failCounter.loads == 2 { throw LipReadingError.loadFailed("boom") }
                return StubLipReadingSession(counter: failCounter, response: "OK")
            }
        )
        let crops = [UInt8](repeating: 0, count: MouthCrops.crop * MouthCrops.crop * 10)
        _ = try await failLifecycle.recognize(crops: crops)
        await failLifecycle.unloadNow()
        clock.advance(by: 5)
        await #expect(throws: LipReadingError.loadFailed("boom")) {
            _ = try await failLifecycle.recognize(crops: crops)
        }
        #expect(await failLifecycle.idleUnloadDelay == 30)

        // 4) Cancelling recognize() invokes cancelCurrentInference().
        let cancelProbe = CancellationProbeSession()
        let cancelLifecycle = LipReadingModelLifecycle(
            sleep: { _ in try await Task.sleep(for: .seconds(60)) },
            sessionFactory: { cancelProbe }
        )
        try await cancelLifecycle.warmUp()
        let inferTask = Task { try await cancelLifecycle.recognize(crops: crops) }
        await cancelProbe.waitUntilStarted()
        inferTask.cancel()
        await #expect(throws: CancellationError.self) { _ = try await inferTask.value }
        #expect(cancelProbe.cancelCount >= 1)
        await cancelLifecycle.unloadNow()
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func startInstallCommitsStateBeforeUnloadSoDeleteAndRestartAreNotClobbered() async throws {
        final class PendingInstallProtocol: URLProtocol, @unchecked Sendable {
            override class func canInit(with request: URLRequest) -> Bool {
                request.url?.host == "pending.invalid"
            }
            override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
            override func startLoading() {}
            override func stopLoading() {
                client?.urlProtocol(self, didFailWithError: URLError(.cancelled))
            }
        }

        let name = "zisla-lip-install-race-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        let directory = root.appendingPathComponent("installed")
        let plugin = LipReadingPlugin(settingsStore: FeatureSettingsStore(defaults: defaults), modelDirectory: directory)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [PendingInstallProtocol.self]
        plugin.installSessionConfigurationForTesting = configuration
        defer {
            plugin.shutdown()
            defaults.removePersistentDomain(forName: name)
            try? FileManager.default.removeItem(at: root)
        }
        let manifest = try Self.modelFixture(in: root)
        let pendingManifest = LipReadingModelManifest(
            modelURL: URL(string: "https://pending.invalid/\(LipReadingModelManifest.modelFileName)")!,
            modelSHA256: manifest.modelSHA256,
            tokensURL: URL(string: "https://pending.invalid/\(LipReadingModelManifest.tokensFileName)")!,
            tokensSHA256: manifest.tokensSHA256,
            runtimeArchiveURL: URL(string: "https://pending.invalid/onnxruntime.tgz")!,
            runtimeArchiveSHA256: manifest.runtimeArchiveSHA256,
            runtimeArchiveMember: manifest.runtimeArchiveMember
        )

        // 1) deleteModel during gated oldLifecycle.unloadNow() must stay .notInstalled.
        let deleteUnloadEntered = AsyncSignal()
        let deleteUnloadRelease = DispatchSemaphore(value: 0)
        defer { deleteUnloadRelease.signal() }
        let deleteLifecycle = LipReadingModelLifecycle(
            sleep: { _ in try await Task.sleep(for: .seconds(60)) },
            sessionFactory: {
                GatedUnloadSession(
                    onUnloadEntered: { deleteUnloadEntered.signal() },
                    waitForRelease: { deleteUnloadRelease.wait() }
                )
            }
        )
        try await deleteLifecycle.warmUp()
        plugin.installLifecycleForTesting(deleteLifecycle, for: .english)
        let deleteUpdate = try #require(plugin.startUpdate(manifest: manifest))
        await deleteUnloadEntered.wait()
        plugin.deleteModel(.english)
        #expect(plugin.downloadStates[.english] == .notInstalled)
        deleteUnloadRelease.signal()
        await deleteUpdate.value
        #expect(plugin.downloadStates[.english] == .notInstalled)
        #expect(LipReadingModelStore.installedFiles(in: directory, language: .english) == nil)

        // 2) cancelDownload + startDownload during gated oldLifecycle.unloadNow() keeps the new download tracked.
        let restartUnloadEntered = AsyncSignal()
        let restartUnloadRelease = DispatchSemaphore(value: 0)
        defer { restartUnloadRelease.signal() }
        let restartLifecycle = LipReadingModelLifecycle(
            sleep: { _ in try await Task.sleep(for: .seconds(60)) },
            sessionFactory: {
                GatedUnloadSession(
                    onUnloadEntered: { restartUnloadEntered.signal() },
                    waitForRelease: { restartUnloadRelease.wait() }
                )
            }
        )
        try await restartLifecycle.warmUp()
        plugin.installLifecycleForTesting(restartLifecycle, for: .english)
        let restartUpdate = try #require(plugin.startUpdate(manifest: manifest))
        await restartUnloadEntered.wait()
        plugin.cancelDownload(.english)
        let secondDownload = try #require(plugin.startDownload(manifest: pendingManifest))
        #expect(plugin.downloadStates[.english] == .downloading(0))
        restartUnloadRelease.signal()
        await restartUpdate.value
        #expect(plugin.downloadStates[.english] == .downloading(0))
        #expect(plugin.startDownload(manifest: pendingManifest) == nil)
        plugin.cancelDownload(.english)
        await secondDownload.value
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func unloadModelImmediatelyRemovesLifecycleSoNextCallAllocatesFreshInstance() async throws {
        let name = "zisla-lip-unload-race-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        let directory = root.appendingPathComponent("installed")
        let plugin = LipReadingPlugin(settingsStore: FeatureSettingsStore(defaults: defaults), modelDirectory: directory)
        defer {
            plugin.shutdown()
            defaults.removePersistentDomain(forName: name)
            try? FileManager.default.removeItem(at: root)
        }
        plugin.isEnabled = true
        let manifest = try Self.modelFixture(in: root)
        try await #require(plugin.startDownload(manifest: manifest)).value

        let unloadEntered = AsyncSignal()
        let unloadRelease = DispatchSemaphore(value: 0)
        defer { unloadRelease.signal() }
        let oldLifecycle = LipReadingModelLifecycle(
            sleep: { _ in try await Task.sleep(for: .seconds(60)) },
            sessionFactory: {
                GatedUnloadSession(
                    onUnloadEntered: { unloadEntered.signal() },
                    waitForRelease: { unloadRelease.wait() }
                )
            }
        )
        try await oldLifecycle.warmUp()
        plugin.installLifecycleForTesting(oldLifecycle, for: .english)

        plugin.unloadModelImmediately(.english)
        #expect(plugin.lifecycleForTesting(.english) == nil)
        _ = await plugin.recognize(crops: [], language: .english)
        let freshLifecycle = try #require(plugin.lifecycleForTesting(.english))
        #expect(ObjectIdentifier(freshLifecycle) != ObjectIdentifier(oldLifecycle))

        await unloadEntered.wait()
        unloadRelease.signal()
        for _ in 0..<100 where await oldLifecycle.isLoaded {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(!(await oldLifecycle.isLoaded))
        #expect(plugin.lifecycleForTesting(.english).map(ObjectIdentifier.init) == ObjectIdentifier(freshLifecycle))
    }

    @Test(.timeLimit(.minutes(1)))
    func cancelledWarmUpAndRecognizeDuringLoadStillScheduleIdleUnload() async throws {
        let crops = [UInt8](repeating: 0, count: MouthCrops.crop * MouthCrops.crop * 10)
        for useRecognize in [false, true] {
            let counter = SessionCounter()
            let loadStarted = AsyncSignal()
            let loadGate = DispatchSemaphore(value: 0)
            let sleeper = ControlledSleeper()
            defer { loadGate.signal() }
            let lifecycle = LipReadingModelLifecycle(
                initialDelay: 30,
                sleep: { seconds in try await sleeper.wait(seconds: seconds) },
                sessionFactory: {
                    counter.recordLoad()
                    loadStarted.signal()
                    loadGate.wait()
                    return StubLipReadingSession(counter: counter, response: "LOADED")
                }
            )

            let caller = Task {
                if useRecognize {
                    _ = try await lifecycle.recognize(crops: crops)
                } else {
                    try await lifecycle.warmUp()
                }
            }
            await loadStarted.wait()
            caller.cancel()
            await #expect(throws: CancellationError.self) {
                try await caller.value
            }
            #expect(!(await lifecycle.isLoaded))

            loadGate.signal()
            let scheduled = await sleeper.waitUntilScheduled(count: 1, timeout: .seconds(2))
            #expect(scheduled, "Expected idle unload to be scheduled after cancelled load finished")
            #expect(await lifecycle.isLoaded)
            #expect(counter.unloads == 0)
            guard scheduled else { continue }

            await sleeper.resumeLatest()
            for _ in 0..<100 where await lifecycle.isLoaded {
                try await Task.sleep(for: .milliseconds(5))
            }
            #expect(!(await lifecycle.isLoaded))
            #expect(counter.loads == 1)
            #expect(counter.unloads == 1)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func lateCancelAfterCompletionAndQueuedWaiterCancelDoNotAbortOtherRuns() async throws {
        let crops = [UInt8](repeating: 0, count: MouthCrops.crop * MouthCrops.crop * 10)

        // 1) Late onCancel fired after recognize() completed must not invoke cancelInference.
        let lateProbe = RunScopedProbeSession()
        let lateLifecycle = LipReadingModelLifecycle(
            sleep: { _ in try await Task.sleep(for: .seconds(60)) },
            sessionFactory: { lateProbe }
        )
        try await lateLifecycle.warmUp()
        let holdingAfterReturn = AsyncSignal()
        let releaseReturn = AsyncSignal()
        await lateLifecycle.setBeforeReturningRecognitionResultForTesting {
            holdingAfterReturn.signal()
            await releaseReturn.wait()
        }
        let firstRun = Task { try await lateLifecycle.recognize(crops: crops) }
        await holdingAfterReturn.wait()
        firstRun.cancel()
        releaseReturn.signal()
        let firstID = try #require(lateProbe.startedRunIDs.first)
        #expect(try await firstRun.value == "RUN-\(firstID)")
        #expect(lateProbe.cancelledRunIDs.isEmpty)

        await lateLifecycle.setBeforeReturningRecognitionResultForTesting(nil)
        let secondText = try await lateLifecycle.recognize(crops: crops)
        #expect(secondText == "RUN-\(firstID + 1)")
        #expect(lateProbe.cancelledRunIDs.isEmpty)
        await lateLifecycle.unloadNow()

        // 2) Cancelling a second concurrent recognize() must only cancel its own runID.
        let scopedProbe = RunScopedProbeSession(gateEveryRun: true)
        let scopedLifecycle = LipReadingModelLifecycle(
            sleep: { _ in try await Task.sleep(for: .seconds(60)) },
            sessionFactory: { scopedProbe }
        )
        try await scopedLifecycle.warmUp()
        let activeTask = Task { try await scopedLifecycle.recognize(crops: crops) }
        await scopedProbe.waitUntilStarted(count: 1)
        let waiterTask = Task { try await scopedLifecycle.recognize(crops: crops) }
        await scopedProbe.waitUntilStarted(count: 2)
        let startedIDs = scopedProbe.startedRunIDs
        let activeID = startedIDs[0]
        let waiterID = startedIDs[1]
        #expect(activeID != waiterID)

        waiterTask.cancel()
        await #expect(throws: CancellationError.self) {
            _ = try await waiterTask.value
        }
        #expect(scopedProbe.cancelledRunIDs == [waiterID])

        scopedProbe.release(runID: activeID)
        #expect(try await activeTask.value == "RUN-\(activeID)")
        await scopedLifecycle.unloadNow()
    }

    @Test
    func modelStoreHandlesGzipContentEncodingPreCancelAndThrottlesProgress() async throws {
        final class GzipProtocol: URLProtocol, @unchecked Sendable {
            override class func canInit(with request: URLRequest) -> Bool {
                request.url?.host == "gzip.invalid"
            }
            override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

            override func startLoading() {
                let url = request.url!
                let body = Data(url.lastPathComponent.utf8)
                let headers = [
                    "Content-Encoding": "gzip",
                    "Content-Length": String(max(1, body.count / 2)),
                ]
                let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: headers)!
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: body)
                client?.urlProtocolDidFinishLoading(self)
            }

            override func stopLoading() {}
        }

        let root = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-lip-gzip-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let manifestFixture = try Self.modelFixture(in: root)
        let modelURL = URL(string: "https://gzip.invalid/\(LipReadingModelManifest.modelFileName)")!
        let tokensURL = URL(string: "https://gzip.invalid/\(LipReadingModelManifest.tokensFileName)")!
        let gzipConfig = URLSessionConfiguration.ephemeral
        gzipConfig.protocolClasses = [GzipProtocol.self]
        let gzipManifest = LipReadingModelManifest(
            modelURL: modelURL,
            modelSHA256: try LipReadingModelStore.sha256Hex(of: {
                let p = root.appendingPathComponent("expected-model")
                try Data(LipReadingModelManifest.modelFileName.utf8).write(to: p)
                return p
            }()),
            tokensURL: tokensURL,
            tokensSHA256: try LipReadingModelStore.sha256Hex(of: {
                let p = root.appendingPathComponent("expected-tokens")
                try Data(LipReadingModelManifest.tokensFileName.utf8).write(to: p)
                return p
            }()),
            runtimeArchiveURL: manifestFixture.runtimeArchiveURL,
            runtimeArchiveSHA256: manifestFixture.runtimeArchiveSHA256,
            runtimeArchiveMember: manifestFixture.runtimeArchiveMember
        )
        let recorder = ProgressRecorder()
        let installed = try await LipReadingModelStore.install(
            into: root.appendingPathComponent("installed"),
            manifest: gzipManifest,
            sessionConfiguration: gzipConfig
        ) { value in
            recorder.record(value)
        }
        let updates = recorder.values
        #expect(try Data(contentsOf: installed.modelURL) == Data(LipReadingModelManifest.modelFileName.utf8))
        #expect(updates.last == 1)
        #expect(updates.count <= 250)

        // Pre-cancelled sha256HexAsync exits with CancellationError promptly.
        let cancelTask = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await LipReadingModelStore.sha256HexAsync(of: manifestFixture.runtimeArchiveURL)
        }
        await #expect(throws: CancellationError.self) { _ = try await cancelTask.value }
    }

    @Test @MainActor
    func voiceControllerHandlesLipOnlyStartupFailureAndSkipsSingleCandidateInference() async throws {
        let name = "zisla-lip-voice-ctrl-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        let store = FeatureSettingsStore(defaults: defaults)
        store.settings.voiceInputLanguage = .english
        let plugin = LipReadingPlugin(settingsStore: store, modelDirectory: root.appendingPathComponent("models"))
        defer {
            plugin.shutdown()
            defaults.removePersistentDomain(forName: name)
            try? FileManager.default.removeItem(at: root)
        }
        plugin.isEnabled = true
        let english = try Self.modelFixture(in: root.appendingPathComponent("en"))
        try await #require(plugin.startDownload(manifest: english)).value

        // 1) .lipOnly stays isPreparing until camera starts and reports localized error on failure.
        let failingCapture = StubCaptureController(startResult: false)
        let controller = VoiceInputController(transcriptOnly: true)
        controller.lipReading = plugin
        controller.cameraAuthorizationStatus = { .authorized }
        controller.makeLipReadingCapture = { failingCapture }
        controller.start(mode: .lipOnly)
        #expect(controller.isPreparing && !controller.isRecording)
        await failingCapture.waitForStartAttempt()
        for _ in 0..<50 where controller.isPreparing {
            await Task.yield()
        }
        #expect(!controller.isRecording && !controller.isPreparing)
        #expect(controller.errorDescription == AppLocalization.text("无法开启摄像头"))
        #expect(failingCapture.cancelCount >= 1)

        // 2) Cancel during .lipOnly preparation cancels the camera cleanly.
        let gatedCapture = StubCaptureController(startResult: true, gatesStart: true)
        controller.makeLipReadingCapture = { gatedCapture }
        controller.start(mode: .lipOnly)
        #expect(controller.isPreparing)
        controller.stop()
        gatedCapture.releaseStart()
        for _ in 0..<50 where controller.isPreparing {
            await Task.yield()
        }
        #expect(!controller.isRecording && !controller.isPreparing)
        #expect(gatedCapture.cancelCount >= 1)

        // 3) .audioAndLip with a single candidate calls stopCapture() and skips extractCrops().
        let singleCapture = StubCaptureController(startResult: true, crops: [UInt8](repeating: 0, count: 96 * 96 * 10))
        let singleID = UUID()
        controller.installActiveAudioTakeForTesting(
            id: singleID,
            transcript: "Call Matt.",
            alternatives: ["Call Matt."],
            capture: singleCapture,
            language: .english
        )
        controller.stopActiveAudioInputForTesting(id: singleID)
        #expect(singleCapture.stopCaptureCount == 1)
        #expect(singleCapture.extractCropsCount == 0)
        controller.finishActiveTakeForTesting(id: singleID)
        #expect(singleCapture.extractCropsCount == 0)
        #expect(singleCapture.cancelCount == 1)
        #expect(controller.transcript == "Call Matt.")

        // 4) .audioAndLip with >=2 candidates extracts crops once and waits for fusion.
        let multiCapture = StubCaptureController(startResult: true, crops: [UInt8](repeating: 0, count: 96 * 96 * 10))
        let multiID = UUID()
        controller.installActiveAudioTakeForTesting(
            id: multiID,
            transcript: "Call Matt.",
            alternatives: ["Call Matt.", "Call Pat!"],
            capture: multiCapture,
            language: .english
        )
        controller.stopActiveAudioInputForTesting(id: multiID)
        #expect(multiCapture.stopCaptureCount == 1)
        controller.finishActiveTakeForTesting(id: multiID)
        for _ in 0..<100 where controller.isFinalizingForTesting {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(multiCapture.extractCropsCount == 1)

        // 5) toggle() during finalization completes previous take and begins the next take.
        let toggleCapture = StubCaptureController(startResult: true, crops: nil)
        let toggleID = UUID()
        controller.installActiveAudioTakeForTesting(
            id: toggleID,
            transcript: "First take",
            alternatives: ["First take"],
            capture: toggleCapture,
            language: .english
        )
        controller.stopActiveAudioInputForTesting(id: toggleID)
        #expect(controller.isFinalizingForTesting)
        controller.makeLipReadingCapture = { StubCaptureController(startResult: true, gatesStart: true) }
        controller.toggle(mode: .lipOnly)
        #expect(controller.isPreparing)
        #expect(toggleCapture.cancelCount == 1)
        controller.cancel()
    }

    @Test(arguments: AppLanguage.allCases)
    func cameraFailureAndEmptyTranscriptStringsAreLocalized(language: AppLanguage) throws {
        let table = try Self.localizationTable(language: language)
        for key in ["无法开启摄像头", "未识别到文字"] {
            let value = try #require(table[key], "\(language.rawValue) is missing \(key)")
            #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private static func localizationTable(language: AppLanguage, name: String = "Localizable") throws -> [String: String] {
        let packageURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try #require(NSDictionary(contentsOf: packageURL.appendingPathComponent(
            "Resources/Localization/\(language.rawValue).lproj/\(name).strings"
        )) as? [String: String])
    }

    private static func placeholders(_ source: String) -> [String] {
        source.matches(of: /%(?:\d+\$)?(?:\.[0-9]+)?(?:ld|@|d|f)/).map { String($0.output) }
    }
}

private final class ControlledClock: @unchecked Sendable {
    private let lock = NSLock()
    private var date: Date

    init(_ initial: Date) {
        date = initial
    }

    var current: Date {
        lock.withLock { date }
    }

    func advance(by seconds: TimeInterval) {
        lock.withLock { date = date.addingTimeInterval(seconds) }
    }
}

private final class SessionCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var loadCount = 0
    private var unloadCount = 0

    var loads: Int { lock.withLock { loadCount } }
    var unloads: Int { lock.withLock { unloadCount } }

    func recordLoad() { lock.withLock { loadCount += 1 } }
    func recordUnload() { lock.withLock { unloadCount += 1 } }
}

private final class StubLipReadingSession: LipReadingInferenceSession, @unchecked Sendable {
    private let counter: SessionCounter
    private let response: String

    init(counter: SessionCounter, response: String) {
        self.counter = counter
        self.response = response
    }

    func recognize(crops _: [UInt8]) throws -> String {
        response
    }

    func unload() {
        counter.recordUnload()
    }
}

private actor ControlledSleeper {
    private var nextID: UInt64 = 0
    private var scheduledCount = 0
    private var continuations: [UInt64: CheckedContinuation<Void, Error>] = [:]
    private var scheduleWaiters: [(id: UInt64, target: Int, continuation: CheckedContinuation<Bool, Never>)] = []

    func wait(seconds _: TimeInterval) async throws {
        let id = allocateID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                continuations[id] = continuation
                scheduledCount += 1
                notifyScheduleWaiters()
            }
        } onCancel: {
            Task { await self.cancel(id: id) }
        }
    }

    @discardableResult
    func waitUntilScheduled(count target: Int, timeout: Duration = .seconds(60)) async -> Bool {
        if scheduledCount >= target { return true }
        let waiterID = allocateID()
        let timeoutTask = Task {
            try? await Task.sleep(for: timeout)
            self.expireScheduleWaiter(id: waiterID)
        }
        defer { timeoutTask.cancel() }
        return await withCheckedContinuation { continuation in
            if scheduledCount >= target {
                continuation.resume(returning: true)
            } else {
                scheduleWaiters.append((waiterID, target, continuation))
            }
        }
    }

    private func expireScheduleWaiter(id: UInt64) {
        if let index = scheduleWaiters.firstIndex(where: { $0.id == id }) {
            let waiter = scheduleWaiters.remove(at: index)
            waiter.continuation.resume(returning: false)
        }
    }

    func resumeLatest() {
        guard let latestID = continuations.keys.max(),
              let continuation = continuations.removeValue(forKey: latestID) else {
            return
        }
        continuation.resume()
    }

    private func allocateID() -> UInt64 {
        nextID &+= 1
        return nextID
    }

    private func cancel(id: UInt64) {
        if let continuation = continuations.removeValue(forKey: id) {
            continuation.resume(throwing: CancellationError())
        }
    }

    private func notifyScheduleWaiters() {
        var remaining: [(id: UInt64, target: Int, continuation: CheckedContinuation<Bool, Never>)] = []
        for waiter in scheduleWaiters {
            if scheduledCount >= waiter.target {
                waiter.continuation.resume(returning: true)
            } else {
                remaining.append(waiter)
            }
        }
        scheduleWaiters = remaining
    }
}

private final class AsyncSignal: @unchecked Sendable {
    private let lock = NSLock()
    private var signaled = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func signal() {
        let toResume = lock.withLock { () -> [CheckedContinuation<Void, Never>] in
            signaled = true
            let current = waiters
            waiters.removeAll()
            return current
        }
        for waiter in toResume { waiter.resume() }
    }

    func wait() async {
        await withCheckedContinuation { continuation in
            let ready = lock.withLock { () -> Bool in
                if signaled { return true }
                waiters.append(continuation)
                return false
            }
            if ready { continuation.resume() }
        }
    }
}

private final class ProgressRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [Double] = []

    var values: [Double] { lock.withLock { entries } }

    func record(_ value: Double) {
        lock.withLock { entries.append(value) }
    }
}

private final class CancellationProbeSession: LipReadingInferenceSession, @unchecked Sendable {
    private let lock = NSLock()
    private var started = false
    private var startWaiters: [CheckedContinuation<Void, Never>] = []
    private var cancelled = false
    private var cancellations = 0
    private let gate = DispatchSemaphore(value: 0)

    var cancelCount: Int { lock.withLock { cancellations } }

    func waitUntilStarted() async {
        await withCheckedContinuation { continuation in
            let resumeNow = lock.withLock { () -> Bool in
                if started { return true }
                startWaiters.append(continuation)
                return false
            }
            if resumeNow { continuation.resume() }
        }
    }

    func recognize(crops _: [UInt8]) throws -> String {
        let waiters: [CheckedContinuation<Void, Never>] = lock.withLock {
            started = true
            let current = startWaiters
            startWaiters.removeAll()
            return current
        }
        for waiter in waiters { waiter.resume() }
        gate.wait()
        let wasCancelled = lock.withLock { cancelled }
        if wasCancelled { throw CancellationError() }
        return "DONE"
    }

    func cancelCurrentInference() {
        lock.withLock {
            cancelled = true
            cancellations += 1
        }
        gate.signal()
    }

    func unload() {
        gate.signal()
    }
}

private final class GatedUnloadSession: LipReadingInferenceSession, @unchecked Sendable {
    private let onUnloadEntered: @Sendable () -> Void
    private let waitForRelease: @Sendable () -> Void

    init(onUnloadEntered: @escaping @Sendable () -> Void, waitForRelease: @escaping @Sendable () -> Void) {
        self.onUnloadEntered = onUnloadEntered
        self.waitForRelease = waitForRelease
    }

    func recognize(crops _: [UInt8]) throws -> String {
        "OK"
    }

    func unload() {
        onUnloadEntered()
        waitForRelease()
    }
}

private final class RunScopedProbeSession: LipReadingInferenceSession, @unchecked Sendable {
    private let lock = NSLock()
    private let gateEveryRun: Bool
    private var started: [UInt64] = []
    private var cancelled: Set<UInt64> = []
    private var cancelledOrder: [UInt64] = []
    private var gates: [UInt64: DispatchSemaphore] = [:]
    private var startWaiters: [(target: Int, continuation: CheckedContinuation<Void, Never>)] = []

    init(gateEveryRun: Bool = false) {
        self.gateEveryRun = gateEveryRun
    }

    var startedRunIDs: [UInt64] { lock.withLock { started } }
    var cancelledRunIDs: [UInt64] { lock.withLock { cancelledOrder } }

    func waitUntilStarted(count target: Int) async {
        await withCheckedContinuation { continuation in
            let ready = lock.withLock { () -> Bool in
                if started.count >= target { return true }
                startWaiters.append((target, continuation))
                return false
            }
            if ready { continuation.resume() }
        }
    }

    func release(runID: UInt64) {
        let gate = lock.withLock { gates[runID] }
        gate?.signal()
    }

    func recognize(crops _: [UInt8]) throws -> String {
        try recognize(crops: [], runID: 0)
    }

    func recognize(crops _: [UInt8], runID: UInt64) throws -> String {
        let (gate, waiters) = lock.withLock { () -> (DispatchSemaphore?, [CheckedContinuation<Void, Never>]) in
            started.append(runID)
            let gate = gateEveryRun ? DispatchSemaphore(value: 0) : nil
            if let gate { gates[runID] = gate }
            var ready: [CheckedContinuation<Void, Never>] = []
            startWaiters.removeAll { waiter in
                if started.count >= waiter.target {
                    ready.append(waiter.continuation)
                    return true
                }
                return false
            }
            return (gate, ready)
        }
        for waiter in waiters { waiter.resume() }
        gate?.wait()
        let wasCancelled = lock.withLock { cancelled.contains(runID) }
        if wasCancelled { throw CancellationError() }
        return "RUN-\(runID)"
    }

    func cancelCurrentInference() {
        let allGates = lock.withLock { () -> [DispatchSemaphore] in
            for id in started where !cancelled.contains(id) {
                cancelled.insert(id)
                cancelledOrder.append(id)
            }
            return Array(gates.values)
        }
        for gate in allGates { gate.signal() }
    }

    func cancelInference(runID: UInt64) {
        let gate = lock.withLock { () -> DispatchSemaphore? in
            cancelled.insert(runID)
            cancelledOrder.append(runID)
            return gates[runID]
        }
        gate?.signal()
    }

    func unload() {
        let allGates = lock.withLock { Array(gates.values) }
        for gate in allGates { gate.signal() }
    }
}

private final class StubCaptureController: VoiceInputLipReadingCapturing, @unchecked Sendable {
    private let lock = NSLock()
    private let startResult: Bool
    private let crops: [UInt8]?
    private let gatesStart: Bool
    private var startAttempted = false
    private var startReleased = false
    private var startAttemptWaiters: [CheckedContinuation<Void, Never>] = []
    private var startReleaseWaiters: [CheckedContinuation<Void, Never>] = []
    private var _stopCaptureCount = 0
    private var _extractCropsCount = 0
    private var _cancelCount = 0

    init(startResult: Bool, crops: [UInt8]? = nil, gatesStart: Bool = false) {
        self.startResult = startResult
        self.crops = crops
        self.gatesStart = gatesStart
    }

    var stopCaptureCount: Int { lock.withLock { _stopCaptureCount } }
    var extractCropsCount: Int { lock.withLock { _extractCropsCount } }
    var cancelCount: Int { lock.withLock { _cancelCount } }

    func start() {}

    func waitForStartAttempt() async {
        await withCheckedContinuation { continuation in
            let ready = lock.withLock { () -> Bool in
                if startAttempted { return true }
                startAttemptWaiters.append(continuation)
                return false
            }
            if ready { continuation.resume() }
        }
    }

    func releaseStart() {
        let waiters = lock.withLock { () -> [CheckedContinuation<Void, Never>] in
            startReleased = true
            let current = startReleaseWaiters
            startReleaseWaiters.removeAll()
            return current
        }
        for waiter in waiters { waiter.resume() }
    }

    func startAndWaitUntilRunning() async -> Bool {
        let waiters = lock.withLock { () -> [CheckedContinuation<Void, Never>] in
            startAttempted = true
            let current = startAttemptWaiters
            startAttemptWaiters.removeAll()
            return current
        }
        for waiter in waiters { waiter.resume() }
        if gatesStart {
            await withCheckedContinuation { continuation in
                let ready = lock.withLock { () -> Bool in
                    if startReleased { return true }
                    startReleaseWaiters.append(continuation)
                    return false
                }
                if ready { continuation.resume() }
            }
        }
        return startResult
    }

    func stopCapture() {
        lock.withLock { _stopCaptureCount += 1 }
    }

    func extractCrops() async -> [UInt8]? {
        lock.withLock { _extractCropsCount += 1 }
        return crops
    }

    func stopAndExtractCrops() async -> [UInt8]? {
        await extractCrops()
    }

    func cancel() {
        lock.withLock { _cancelCount += 1 }
    }
}
