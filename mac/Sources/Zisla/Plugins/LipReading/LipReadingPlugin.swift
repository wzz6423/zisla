@preconcurrency import AVFoundation
import Combine
import Foundation
import os
import ZislaCore
import ZislaKit
import ZislaLipReading

@MainActor
final class LipReadingPlugin: ObservableObject {
    private static let logger = Logger(subsystem: "dev.wzz.zisla", category: "LipReading")
    nonisolated static let id = "dev.zisla.lip-reading"
    nonisolated static let titleKey = "LipSense"
    nonisolated static let subtitleKey = "系统语音识别支持中文和英文。启用 LipSense、下载对应语言模型并授权摄像头后，LipSense 会辅助相同语言的灵动岛和插件语音输入。没有对应模型时，系统语音识别照常工作。"
    nonisolated static let symbol = "mouth"

    enum DownloadState: Equatable {
        case notInstalled
        case downloading(Int)
        case installed
        case failed(String)

        var progress: Int? {
            if case let .downloading(percent) = self { return percent }
            return nil
        }
    }

    @Published private(set) var downloadStates = Dictionary(
        uniqueKeysWithValues: LipReadingLanguage.allCases.map { ($0, DownloadState.notInstalled) }
    )
    @Published private(set) var updateErrors: [LipReadingLanguage: String] = [:]

    let modelDirectory: URL
    private let settingsStore: FeatureSettingsStore
    private var proxyURL = ""
    private var proxyEnabled = false
    private var downloads: [LipReadingLanguage: (id: UUID, task: Task<Void, Never>)] = [:]
    private var lifecycles: [LipReadingLanguage: LipReadingModelLifecycle] = [:]
    private var settingsCancellable: AnyCancellable?
    #if DEBUG
        var installSessionConfigurationForTesting: URLSessionConfiguration?
    #endif

    init(
        settingsStore: FeatureSettingsStore,
        modelDirectory: URL = LipReadingPlugin.defaultModelDirectory()
    ) {
        self.settingsStore = settingsStore
        self.modelDirectory = modelDirectory
        refreshState()
        settingsCancellable = settingsStore.$settings
            .map(\.voiceLipReadingEnabled)
            .removeDuplicates()
            .sink { [weak self] enabled in
                guard let self else { return }
                self.objectWillChange.send()
                if enabled {
                    self.refreshState()
                } else {
                    self.unloadModelImmediately()
                }
            }
    }

    static func defaultModelDirectory(environment: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        if let custom = environment["ZISLA_LIP_READING"], custom.hasPrefix("/") {
            return URL(filePath: custom, directoryHint: .isDirectory).standardizedFileURL
        }
        return AppPaths.applicationSupport.appendingPathComponent("Zisla-lip-reading", isDirectory: true)
    }

    var isEnabled: Bool {
        get { settingsStore.settings.voiceLipReadingEnabled }
        set { settingsStore.settings.voiceLipReadingEnabled = newValue }
    }

    var defaultRecognitionMode: VoiceInputRecognitionMode {
        isEnabled ? settingsStore.settings.voiceLipReadingDefaultMode : .voiceOnly
    }

    var recognitionLocale: Locale {
        switch settingsStore.settings.voiceInputLanguage {
        case .simplifiedChinese: Locale(identifier: "zh-CN")
        case .traditionalChinese: Locale(identifier: "zh-TW")
        case .english: Locale(identifier: "en-US")
        default: .autoupdatingCurrent
        }
    }

    func setNetworkProxy(url: String, enabled: Bool) {
        proxyURL = url
        proxyEnabled = enabled
    }

    func refreshState(_ language: LipReadingLanguage? = nil) {
        for item in language.map({ [$0] }) ?? LipReadingLanguage.allCases {
            guard downloads[item] == nil else { continue }
            let installed = LipReadingModelStore.installedFiles(in: modelDirectory, language: item) != nil
            if !installed, case .failed? = downloadStates[item] { continue }
            let nextState: DownloadState = installed ? .installed : .notInstalled
            if downloadStates[item] != nextState {
                downloadStates[item] = nextState
            }
        }
    }

    func captureLanguage(for locale: Locale, cameraStatus: AVAuthorizationStatus) -> LipReadingLanguage? {
        guard isEnabled, cameraStatus == .authorized,
              let language = LipReadingLanguage(locale: locale),
              downloadStates[language] == .installed,
              LipReadingModelStore.installedFiles(in: modelDirectory, language: language) != nil else {
            return nil
        }
        return language
    }

    func canCapture(locale: Locale = .autoupdatingCurrent, transcriptOnly _: Bool = false) -> Bool {
        refreshState(LipReadingLanguage(locale: locale))
        return captureLanguage(for: locale, cameraStatus: AVCaptureDevice.authorizationStatus(for: .video)) != nil
    }

    func startDownload() {
        startDownload(.english)
    }

    @discardableResult
    func startDownload(manifest: LipReadingModelManifest) -> Task<Void, Never>? {
        startInstall(manifest: manifest, isUpdate: false)
    }

    @discardableResult
    func startUpdate(_ language: LipReadingLanguage) -> Task<Void, Never>? {
        #if DEBUG
            if ModelUpdateDebugPreview.isEnabled() {
                return startSimulatedUpdate(language)
            }
        #endif
        return startUpdate(manifest: .resolved(language: language))
    }

    #if DEBUG
        @discardableResult
        func startSimulatedUpdate(
            _ language: LipReadingLanguage,
            pause: @escaping @MainActor (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
        ) -> Task<Void, Never>? {
            guard downloads[language] == nil else { return nil }
            let id = UUID()
            updateErrors[language] = nil
            downloadStates[language] = .downloading(0)
            let downloadTask = Task { [weak self] in
                do {
                    try await ModelUpdateDebugPreview.simulate(pause: pause) { percent in
                        guard let self, self.downloads[language]?.id == id else { return }
                        if self.downloadStates[language]?.progress != percent {
                            self.downloadStates[language] = .downloading(percent)
                        }
                    }
                    guard let self, self.downloads[language]?.id == id else { return }
                    self.downloads[language] = nil
                    self.downloadStates[language] = .installed
                    self.updateErrors[language] = nil
                } catch {
                    guard let self, self.downloads[language]?.id == id else { return }
                    self.downloads[language] = nil
                    self.refreshState(language)
                }
            }
            downloads[language] = (id, downloadTask)
            return downloadTask
        }
    #endif

    @discardableResult
    func startUpdate(manifest: LipReadingModelManifest) -> Task<Void, Never>? {
        startInstall(manifest: manifest, isUpdate: true)
    }

    private func startInstall(manifest: LipReadingModelManifest, isUpdate: Bool) -> Task<Void, Never>? {
        guard downloads[manifest.language] == nil else { return nil }
        let language = manifest.language
        let id = UUID()
        updateErrors[language] = nil
        downloadStates[language] = .downloading(0)
        let directory = modelDirectory
        #if DEBUG
            let configuration = installSessionConfigurationForTesting
                ?? NetworkProxy.sessionConfiguration(from: proxyURL, enabled: proxyEnabled)
        #else
            let configuration = NetworkProxy.sessionConfiguration(from: proxyURL, enabled: proxyEnabled)
        #endif
        let downloadTask = Task { [weak self] in
            do {
                _ = try await LipReadingModelStore.install(
                    into: directory,
                    manifest: manifest,
                    sessionConfiguration: configuration,
                    allowUpdatedModelChecksum: isUpdate
                ) { [weak self] progress in
                    Task { @MainActor in
                        guard let self, self.downloads[language]?.id == id else { return }
                        let percent = Int((progress * 100).rounded())
                        if self.downloadStates[language]?.progress != percent {
                            self.downloadStates[language] = .downloading(percent)
                        }
                    }
                }
                guard let self, self.downloads[language]?.id == id else { return }
                let oldLifecycle = self.lifecycles.removeValue(forKey: language)
                // Commit installed state before awaiting unload so concurrent delete or
                // cancel+restart calls during unload cannot be overwritten afterward.
                self.downloads[language] = nil
                self.downloadStates[language] = .installed
                self.updateErrors[language] = nil
                if let oldLifecycle {
                    await oldLifecycle.unloadNow()
                }
            } catch {
                guard let self, self.downloads[language]?.id == id else { return }
                self.downloads[language] = nil
                if error is CancellationError || (error as? LipReadingDownloadError) == .cancelled {
                    self.refreshState(language)
                } else if isUpdate, LipReadingModelStore.installedFiles(in: directory, language: language) != nil {
                    self.downloadStates[language] = .installed
                    self.updateErrors[language] = error.localizedDescription
                } else {
                    self.downloadStates[language] = .failed(error.localizedDescription)
                }
            }
        }
        downloads[language] = (id, downloadTask)
        return downloadTask
    }

    @discardableResult
    func startDownload(_ language: LipReadingLanguage) -> Task<Void, Never>? {
        startDownload(manifest: .resolved(language: language))
    }

    func cancelDownload(_ language: LipReadingLanguage) {
        downloads[language]?.task.cancel()
        downloads[language] = nil
        refreshState(language)
    }

    func deleteModel(_ language: LipReadingLanguage) {
        cancelDownload(language)
        unloadModelImmediately(language)
        updateErrors[language] = nil
        try? LipReadingModelStore.removeInstalledFiles(in: modelDirectory, language: language)
        lifecycles[language] = nil
        refreshState(language)
    }

    func warmUpModel(_ language: LipReadingLanguage) {
        guard let activeLifecycle = activeLifecycleIfInstalled(language) else { return }
        Task {
            do {
                try await activeLifecycle.warmUp()
            } catch is CancellationError {
                return
            } catch {
                Self.logger.error("LipSense warm-up failed (\(language.rawValue, privacy: .public)): \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    func recognize(crops: [UInt8], language: LipReadingLanguage) async -> String {
        guard isEnabled, let activeLifecycle = activeLifecycleIfInstalled(language) else { return "" }
        do {
            return try await activeLifecycle.recognize(crops: crops)
        } catch is CancellationError {
            return ""
        } catch {
            Self.logger.error("LipSense inference failed (\(language.rawValue, privacy: .public)): \(error.localizedDescription, privacy: .public)")
            return ""
        }
    }

    func unloadModelImmediately(_ language: LipReadingLanguage) {
        guard let activeLifecycle = lifecycles.removeValue(forKey: language) else { return }
        Task { await activeLifecycle.unloadNow() }
    }

    #if DEBUG
        func installLifecycleForTesting(_ lifecycle: LipReadingModelLifecycle, for language: LipReadingLanguage) {
            lifecycles[language] = lifecycle
        }

        func lifecycleForTesting(_ language: LipReadingLanguage) -> LipReadingModelLifecycle? {
            lifecycles[language]
        }
    #endif

    func unloadModelImmediately() {
        for language in LipReadingLanguage.allCases { unloadModelImmediately(language) }
    }

    func shutdown() {
        for language in LipReadingLanguage.allCases { cancelDownload(language) }
        unloadModelImmediately()
    }

    private func activeLifecycleIfInstalled(_ language: LipReadingLanguage) -> LipReadingModelLifecycle? {
        guard let files = LipReadingModelStore.installedFiles(in: modelDirectory, language: language) else {
            if let stale = lifecycles.removeValue(forKey: language) {
                Task { await stale.unloadNow() }
            }
            return nil
        }
        if let lifecycle = lifecycles[language] { return lifecycle }
        let created = LipReadingModelLifecycle {
            try LipReadingONNXSession(
                dylibURL: files.runtimeLibraryURL,
                modelURL: files.modelURL,
                tokensURL: files.tokensURL,
                language: language
            )
        }
        lifecycles[language] = created
        return created
    }
}
