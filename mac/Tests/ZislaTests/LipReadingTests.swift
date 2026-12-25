import AVFoundation
import Foundation
import LipflowKit
import Testing
import ZislaCore
import ZislaKit
import ZislaLipReading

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
    func captureRequiresEnabledEnglishNonTranscriptOnlyInstalledAndAuthorized() {
        #expect(LipReadingPlugin.canCapture(
            enabled: true,
            languageCode: "en",
            transcriptOnly: false,
            isInstalled: true,
            cameraStatus: .authorized
        ))
        #expect(!LipReadingPlugin.canCapture(
            enabled: false,
            languageCode: "en",
            transcriptOnly: false,
            isInstalled: true,
            cameraStatus: .authorized
        ))
        #expect(!LipReadingPlugin.canCapture(
            enabled: true,
            languageCode: "zh",
            transcriptOnly: false,
            isInstalled: true,
            cameraStatus: .authorized
        ))
        #expect(!LipReadingPlugin.canCapture(
            enabled: true,
            languageCode: "en",
            transcriptOnly: true,
            isInstalled: true,
            cameraStatus: .authorized
        ))
        #expect(!LipReadingPlugin.canCapture(
            enabled: true,
            languageCode: "en",
            transcriptOnly: false,
            isInstalled: false,
            cameraStatus: .authorized
        ))
        #expect(!LipReadingPlugin.canCapture(
            enabled: true,
            languageCode: "en",
            transcriptOnly: false,
            isInstalled: true,
            cameraStatus: .denied
        ))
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

    @Test
    func modelStoreInstallsVerifiesChecksumsExtractsSingleMemberAndRejectsSymlinks() async throws {
        let fileManager = FileManager.default
        let root = fileManager.temporaryDirectory.appendingPathComponent("zisla-lip-store-\(UUID().uuidString)")
        let sourceDir = root.appendingPathComponent("source", isDirectory: true)
        let archiveRoot = root.appendingPathComponent("archive-src", isDirectory: true)
        let installDir = root.appendingPathComponent("install", isDirectory: true)
        try fileManager.createDirectory(at: sourceDir, withIntermediateDirectories: true)
        try fileManager.createDirectory(
            at: archiveRoot.appendingPathComponent("onnxruntime/lib", isDirectory: true),
            withIntermediateDirectories: true
        )
        defer { try? fileManager.removeItem(at: root) }

        let modelSource = sourceDir.appendingPathComponent("lipread_ctc.int8.onnx")
        let tokensSource = sourceDir.appendingPathComponent("tokens.json")
        let dylibPayload = Data("fake-onnxruntime-binary".utf8)
        let extraPayload = Data("should-not-be-extracted".utf8)
        try Data("fake-onnx-model".utf8).write(to: modelSource)
        try Data("[\"<blank>\",\"<eos>\"]".utf8).write(to: tokensSource)
        try dylibPayload.write(to: archiveRoot.appendingPathComponent("onnxruntime/lib/libonnxruntime.1.23.2.dylib"))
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

        let validManifest = LipReadingModelManifest(
            modelURL: modelSource,
            modelSHA256: modelHash,
            tokensURL: tokensSource,
            tokensSHA256: tokensHash,
            runtimeArchiveURL: archiveURL,
            runtimeArchiveSHA256: archiveHash,
            runtimeArchiveMember: "onnxruntime/lib/libonnxruntime.1.23.2.dylib"
        )

        // Reject corrupted checksum without leaving installed files.
        let badManifest = LipReadingModelManifest(
            modelURL: modelSource,
            modelSHA256: String(repeating: "0", count: 64),
            tokensURL: tokensSource,
            tokensSHA256: tokensHash,
            fallbackModelBaseURL: sourceDir,
            runtimeArchiveURL: archiveURL,
            runtimeArchiveSHA256: archiveHash,
            runtimeArchiveMember: "onnxruntime/lib/libonnxruntime.1.23.2.dylib"
        )
        await #expect(throws: LipReadingDownloadError.checksumMismatch(file: LipReadingModelManifest.modelFileName)) {
            _ = try await LipReadingModelStore.install(into: installDir, manifest: badManifest)
        }
        #expect(LipReadingModelStore.installedFiles(in: installDir) == nil)

        let failedMirror = LipReadingModelManifest(
            modelURL: tokensSource,
            modelSHA256: modelHash,
            tokensURL: sourceDir.appendingPathComponent("missing.json"),
            tokensSHA256: tokensHash,
            fallbackModelBaseURL: sourceDir,
            runtimeArchiveURL: archiveURL,
            runtimeArchiveSHA256: archiveHash,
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
                    let asset = "308474683"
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
        let plugin = LipReadingPlugin(settingsStore: FeatureSettingsStore(defaults: defaults), modelDirectory: directory)
        plugin.startDownload()
        plugin.refreshState()
        #expect(plugin.downloadState == .downloading(0))
        plugin.cancelDownload()
        #expect(plugin.downloadState == .notInstalled)

        for file in [LipReadingModelManifest.tokensFileName, LipReadingModelManifest.modelFileName,
                     LipReadingModelManifest.runtimeLibraryFileName] {
            try Data(file.utf8).write(to: directory.appendingPathComponent(file))
        }
        plugin.startDownload()
        #expect(plugin.downloadState == .downloading(0))
        plugin.cancelDownload()
        #expect(plugin.downloadState == .installed)
    }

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
        let results = PluginDirectoryResults(
            catalog: nil,
            installed: [],
            builtInOfficial: BuiltInOfficialPlugin.all,
            filter: .official,
            query: "plugin:\(LipReadingPlugin.id)",
            locale: english
        )
        #expect(results.builtInOfficial.map(\.id) == [LipReadingPlugin.id])

        let disabledSearch = SettingsSearchIndex.results(
            for: "Lip Reading",
            settings: .default,
            locale: english,
            enabledPlugins: []
        )
        #expect(disabledSearch.contains { $0.section == .plugins && $0.title == LipReadingPlugin.titleKey })

        let enabledSearch = SettingsSearchIndex.results(
            for: "Model Memory",
            settings: .default,
            locale: english,
            enabledPlugins: [.lipReading]
        )
        #expect(enabledSearch.contains { $0.section == .lipReading && $0.title == "模型内存管理" })
    }

    @Test(arguments: AppLanguage.allCases)
    func lipReadingLocalizationCoversAllSeventeenLanguages(language: AppLanguage) throws {
        let keys = [
            "唇读增强",
            "在英文语音输入中同步识别唇语，并结合声音候选提高准确度。",
            "本地唇读模型",
            "用于英文唇语识别的 INT8 ONNX 模型与本地运行时，仅在本机运行。",
            "下载中 %d%%",
            "下载失败：%@",
            "摄像头权限",
            "仅在英文语音输入且本插件开启时采集画面，不保存或上传视频。",
            "允许访问",
            "模型内存管理",
            "已加载 · 空闲 %d 秒后卸载",
            "未加载 · 录音时自动加载",
            "立即卸载",
            "支持范围",
            "仅支持英文语音输入；仅当唇语与另一条音频候选更一致时才修正结果。",
        ]

        let table = try Self.localizationTable(language: language)
        let english = try Self.localizationTable(language: .english)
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

    private static func localizationTable(language: AppLanguage) throws -> [String: String] {
        let packageURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        return try #require(NSDictionary(contentsOf: packageURL.appendingPathComponent(
            "Resources/Localization/\(language.rawValue).lproj/Localizable.strings"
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
    private var scheduleWaiters: [(target: Int, continuation: CheckedContinuation<Void, Never>)] = []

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

    func waitUntilScheduled(count target: Int) async {
        if scheduledCount >= target { return }
        await withCheckedContinuation { continuation in
            if scheduledCount >= target {
                continuation.resume()
            } else {
                scheduleWaiters.append((target, continuation))
            }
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
        var remaining: [(target: Int, continuation: CheckedContinuation<Void, Never>)] = []
        for waiter in scheduleWaiters {
            if scheduledCount >= waiter.target {
                waiter.continuation.resume()
            } else {
                remaining.append(waiter)
            }
        }
        scheduleWaiters = remaining
    }
}
