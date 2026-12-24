@preconcurrency import AVFoundation
import AppKit
import Combine
import Foundation
import ZislaCore
import ZislaKit
import ZislaLipReading

@MainActor
final class LipReadingPlugin: ObservableObject {
    nonisolated static let id = "dev.zisla.lip-reading"
    nonisolated static let titleKey = "唇读增强"
    nonisolated static let subtitleKey = "在英文语音输入中同步识别唇语，并结合声音候选提高准确度。"
    nonisolated static let symbol = "mouth"

    enum DownloadState: Equatable {
        case notInstalled
        case downloading(Double)
        case installed
        case failed(String)
    }

    @Published private(set) var downloadState: DownloadState = .notInstalled
    @Published private(set) var isModelLoaded = false
    @Published private(set) var idleUnloadDelay: TimeInterval = LipReadingModelLifecycle.initialIdleUnloadDelay
    @Published private(set) var cameraAuthorizationStatus: AVAuthorizationStatus =
        AVCaptureDevice.authorizationStatus(for: .video)

    let modelDirectory: URL
    private let settingsStore: FeatureSettingsStore
    private var proxyURL = ""
    private var proxyEnabled = false
    private var downloadTask: Task<Void, Never>?
    private var lifecycle: LipReadingModelLifecycle?
    private var settingsCancellable: AnyCancellable?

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
                if !enabled {
                    self.unloadModelImmediately()
                } else {
                    self.refreshState()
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
        set {
            settingsStore.settings.voiceLipReadingEnabled = newValue
        }
    }

    func setNetworkProxy(url: String, enabled: Bool) {
        proxyURL = url
        proxyEnabled = enabled
    }

    func refreshState() {
        cameraAuthorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
        if case .downloading = downloadState {
            return
        }
        downloadState = LipReadingModelStore.installedFiles(in: modelDirectory) != nil ? .installed : .notInstalled
    }

    nonisolated static func canCapture(
        enabled: Bool,
        languageCode: String?,
        transcriptOnly: Bool,
        isInstalled: Bool,
        cameraStatus: AVAuthorizationStatus
    ) -> Bool {
        enabled
            && !transcriptOnly
            && languageCode?.lowercased() == "en"
            && isInstalled
            && cameraStatus == .authorized
    }

    func canCapture(transcriptOnly: Bool, locale: Locale = .autoupdatingCurrent) -> Bool {
        refreshState()
        return Self.canCapture(
            enabled: isEnabled,
            languageCode: locale.language.languageCode?.identifier,
            transcriptOnly: transcriptOnly,
            isInstalled: downloadState == .installed,
            cameraStatus: cameraAuthorizationStatus
        )
    }

    func requestCameraAccess() {
        Self.requestVideoAccess { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshState()
            }
        }
    }

    func openCameraPrivacySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") else {
            return
        }
        NSWorkspace.shared.open(url)
    }

    func startDownload() {
        guard downloadTask == nil else { return }
        downloadState = .downloading(0)
        let directory = modelDirectory
        let configuration = NetworkProxy.sessionConfiguration(from: proxyURL, enabled: proxyEnabled)
        downloadTask = Task { [weak self] in
            do {
                _ = try await LipReadingModelStore.install(
                    into: directory,
                    sessionConfiguration: configuration
                ) { [weak plugin = self] progress in
                    Task { @MainActor in
                        guard let plugin, case .downloading = plugin.downloadState else { return }
                        plugin.downloadState = .downloading(progress)
                    }
                }
                guard let self else { return }
                self.downloadTask = nil
                self.downloadState = .installed
                self.lifecycle = nil
            } catch is CancellationError {
                guard let self else { return }
                self.downloadTask = nil
                self.refreshState()
            } catch LipReadingDownloadError.cancelled {
                guard let self else { return }
                self.downloadTask = nil
                self.refreshState()
            } catch {
                guard let self else { return }
                self.downloadTask = nil
                self.downloadState = .failed(error.localizedDescription)
            }
        }
    }

    func cancelDownload() {
        downloadTask?.cancel()
        downloadTask = nil
        refreshState()
    }

    func deleteModel() {
        cancelDownload()
        unloadModelImmediately()
        try? LipReadingModelStore.removeInstalledFiles(in: modelDirectory)
        lifecycle = nil
        refreshState()
    }

    func warmUpModel() {
        guard let activeLifecycle = activeLifecycleIfInstalled() else { return }
        Task {
            try? await activeLifecycle.warmUp()
        }
    }

    func recognize(crops: [UInt8]) async -> String {
        guard let activeLifecycle = activeLifecycleIfInstalled() else { return "" }
        return (try? await activeLifecycle.recognize(crops: crops)) ?? ""
    }

    func unloadModelImmediately() {
        guard let activeLifecycle = lifecycle else {
            isModelLoaded = false
            idleUnloadDelay = LipReadingModelLifecycle.initialIdleUnloadDelay
            return
        }
        Task {
            await activeLifecycle.unloadNow()
        }
    }

    func shutdown() {
        cancelDownload()
        unloadModelImmediately()
    }

    private func activeLifecycleIfInstalled() -> LipReadingModelLifecycle? {
        guard let files = LipReadingModelStore.installedFiles(in: modelDirectory) else {
            lifecycle = nil
            isModelLoaded = false
            return nil
        }
        if let lifecycle {
            return lifecycle
        }
        let created = LipReadingModelLifecycle(
            onStateChange: { [weak self] loaded, delay in
                Task { @MainActor [weak self] in
                    self?.isModelLoaded = loaded
                    self?.idleUnloadDelay = delay
                }
            },
            sessionFactory: {
                try LipReadingONNXSession(
                    dylibURL: files.runtimeLibraryURL,
                    modelURL: files.modelURL,
                    tokensURL: files.tokensURL
                )
            }
        )
        lifecycle = created
        return created
    }

    nonisolated private static func requestVideoAccess(
        _ completion: @escaping @Sendable (Bool) -> Void
    ) {
        AVCaptureDevice.requestAccess(for: .video, completionHandler: completion)
    }
}
