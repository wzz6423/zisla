import AppKit
import Combine
import Foundation
import os
import SwiftUI
import ZislaCore
import ZislaKit

@MainActor
final class CloudSharePlugin: NSObject, ObservableObject, NSWindowDelegate {
    nonisolated static let id = "dev.zisla.cloud-share"
    nonisolated static let titleKey = "Beam"
    nonisolated static let subtitleKey = "上传文件至自建 S3 / R2 存储，生成分享链接与二维码。"
    nonisolated static let symbol = "icloud.and.arrow.up"

    enum UploadState: Equatable {
        case idle
        case preparing
        case uploading(Double)
        case ready(CloudShareHistoryEntry)
        case cancelled
        case failed(String)
    }

    enum ConnectionTestState: Equatable {
        case idle
        case testing
        case succeeded
        case failed(String)
    }

    @Published var configuration: CloudShareConfiguration {
        didSet {
            guard !isLoading, configuration != oldValue else { return }
            if configuration.s3EndpointURL != oldValue.s3EndpointURL
                || configuration.s3Bucket != oldValue.s3Bucket
                || configuration.s3Region != oldValue.s3Region
                || configuration.s3AddressingStyle != oldValue.s3AddressingStyle {
                invalidateConnectionTest()
            }
            schedulePersistConfiguration()
        }
    }
    @Published private(set) var history: [CloudShareHistoryEntry] = []
    @Published private(set) var hasStoredCredentials = false
    @Published private(set) var storedAccessKeyHint: String?
    @Published private(set) var historyErrorMessage: String?
    @Published private(set) var uploadState: UploadState = .idle
    @Published private(set) var connectionTestState: ConnectionTestState = .idle
    @Published private(set) var deletingEntryIDs: Set<UUID> = []
    @Published private(set) var statusMessage: String?

    private let shelf: FileShelfStore
    private let settingsStore: FeatureSettingsStore
    private let persistence: CloudSharePersistence
    private let credentialStore: CloudShareCredentialStoring
    private let s3Provider: S3CloudShareProvider
    private let temporaryDirectory: URL
    private let configPersistDebounce: Duration
    private let archive: @Sendable ([URL], URL) async throws -> Void
    private var settingsCancellable: AnyCancellable?
    private var uploadTask: Task<Void, Never>?
    private var uploadID: UUID?
    private let activeStagingDirectoriesLock = OSAllocatedUnfairLock<[UUID: URL]>(initialState: [:])
    private var connectionTestTask: Task<Void, Never>?
    private var connectionTestGeneration = 0
    private var configPersistTask: Task<Void, Never>?
    private var hasPendingConfigSave = false
    private var window: NSWindow?
    private var windowItemIDs: [UUID] = []
    private var windowLanguage: AppLanguage?
    private var windowDidMoveByUser = false
    private var isProgrammaticWindowFrameChange = false
    private var isLoading = true
    private var cachedQRImages: (entryID: UUID, image: CGImage?)?
    private var progressThrottle = CloudShareProgressThrottle()

    init(
        shelf: FileShelfStore,
        settingsStore: FeatureSettingsStore,
        persistence: CloudSharePersistence = CloudSharePersistence(),
        credentialStore: CloudShareCredentialStoring = KeychainCloudShareCredentialStore(),
        s3Provider: S3CloudShareProvider = S3CloudShareProvider(),
        temporaryDirectory: URL = FileManager.default.temporaryDirectory,
        configPersistDebounce: Duration = .milliseconds(300),
        archive: @escaping @Sendable ([URL], URL) async throws -> Void = { sources, destination in
            if let error = await AppModel.zipArchiveError(sources: sources, destination: destination) {
                throw CloudShareError.archiveFailed(error)
            }
        }
    ) {
        self.shelf = shelf
        self.settingsStore = settingsStore
        self.persistence = persistence
        self.credentialStore = credentialStore
        self.s3Provider = s3Provider
        self.temporaryDirectory = temporaryDirectory
        self.configPersistDebounce = configPersistDebounce
        self.archive = archive
        configuration = .default
        super.init()
        CloudShareArchiveStaging.cleanupStaleStagingDirectories(in: temporaryDirectory)
        loadInitialState()
        isLoading = false
        settingsCancellable = settingsStore.$settings
            .map(\.cloudShareEnabled)
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] enabled in
                guard let self else { return }
                self.objectWillChange.send()
                if enabled {
                    self.refreshCredentialStatus()
                } else {
                    self.shutdown()
                }
            }
    }

    var isEnabled: Bool {
        get { settingsStore.settings.cloudShareEnabled }
        set { settingsStore.settings.cloudShareEnabled = newValue }
    }

    var isUploading: Bool {
        uploadID != nil
    }

    func qrImage(for entry: CloudShareHistoryEntry) -> CGImage? {
        if let cached = cachedQRImages, cached.entryID == entry.id {
            return cached.image
        }
        let image = ShelfLANTransfer.qrImage(entry.shareURL)
        cachedQRImages = (entryID: entry.id, image: image)
        return image
    }

    private func loadInitialState() {
        do {
            configuration = try persistence.loadConfiguration()
        } catch {
            statusMessage = error.localizedDescription
        }
        do {
            history = try persistence.loadHistory()
        } catch {
            historyErrorMessage = error.localizedDescription
        }
        // Defer Keychain presence checks until the plugin is enabled or Settings is opened.
        if isEnabled {
            refreshCredentialStatus()
        }
    }

    func refreshCredentialStatus() {
        hasStoredCredentials = credentialStore.hasCredentials()
        storedAccessKeyHint = hasStoredCredentials ? credentialStore.storedAccessKeyHint() : nil
    }

    func saveCredentials(accessKeyID: String, secretAccessKey: String) async -> Bool {
        flushConfiguration()
        let store = credentialStore
        let credentials = AWSSigV4Signer.Credentials(
            accessKeyID: accessKeyID,
            secretAccessKey: secretAccessKey
        )
        let result = await Self.runOffMain {
            try store.save(credentials)
        }
        switch result {
        case .success:
            hasStoredCredentials = true
            storedAccessKeyHint = KeychainCloudShareCredentialStore.maskedAccessKeyHint(accessKeyID)
            invalidateConnectionTest()
            statusMessage = nil
            return true
        case let .failure(error):
            refreshCredentialStatus()
            statusMessage = error.localizedDescription
            return false
        }
    }

    func clearCredentials() async {
        let store = credentialStore
        let result = await Self.runOffMain {
            try store.delete()
        }
        switch result {
        case .success:
            hasStoredCredentials = false
            storedAccessKeyHint = nil
            invalidateConnectionTest()
            statusMessage = nil
        case let .failure(error):
            refreshCredentialStatus()
            statusMessage = error.localizedDescription
        }
    }

    func testConnection() {
        guard isEnabled else { return }
        flushConfiguration()
        invalidateConnectionTest()
        let generation = connectionTestGeneration
        connectionTestState = .testing
        let currentConfig = configuration
        let store = credentialStore
        connectionTestTask = Task { [weak self, s3Provider] in
            defer {
                if self?.connectionTestGeneration == generation {
                    self?.connectionTestTask = nil
                }
            }
            let credentialResult = await Self.runOffMain {
                try store.credentials()
            }
            guard !Task.isCancelled, self?.connectionTestGeneration == generation else { return }
            let credentials: AWSSigV4Signer.Credentials
            switch credentialResult {
            case let .success(stored?):
                credentials = stored
            case .success(nil):
                self?.connectionTestState = .failed(CloudShareError.missingCredentials.localizedDescription)
                return
            case let .failure(error):
                self?.connectionTestState = .failed(error.localizedDescription)
                return
            }
            do {
                try await s3Provider.testConnection(configuration: currentConfig, credentials: credentials)
                guard !Task.isCancelled, self?.connectionTestGeneration == generation else { return }
                self?.connectionTestState = .succeeded
            } catch {
                guard !Task.isCancelled, self?.connectionTestGeneration == generation else { return }
                self?.connectionTestState = .failed(error.localizedDescription)
            }
        }
    }

    private func invalidateConnectionTest() {
        connectionTestGeneration += 1
        connectionTestTask?.cancel()
        connectionTestTask = nil
        connectionTestState = .idle
    }

    func presentShareWindow(_ items: [FileShelfItem], language: AppLanguage) {
        guard isEnabled else { return }
        let ids = items.map(\.id)
        if window != nil, windowItemIDs != ids {
            if isUploading {
                statusMessage = AppLocalization.string("当前正在上传，请等待完成或先取消后再切换文件", language: language)
                if let window {
                    NSApp.activate(ignoringOtherApps: true)
                    window.makeKeyAndOrderFront(nil)
                }
                return
            }
            closeWindowAndCancel()
        } else if window != nil, windowLanguage != language {
            if let window {
                window.title = AppLocalization.string(Self.titleKey, language: language)
                window.contentView = NSHostingView(
                    rootView: CloudShareWindowView(plugin: self, items: items, language: language)
                        .environment(\.locale, language.locale)
                        .environment(\.layoutDirection, language.isRightToLeft ? .rightToLeft : .leftToRight)
                        .environment(\.islandVisualStyle, settingsStore.settings.islandVisualStyle)
                        .environment(\.islandControlStyle, settingsStore.settings.islandControlStyle)
                )
                windowLanguage = language
            }
        }
        if window == nil {
            uploadState = .idle
            statusMessage = nil
            windowDidMoveByUser = false
            let window = CloudShareWindow(
                contentRect: .zero,
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = false
            window.title = AppLocalization.string(Self.titleKey, language: language)
            window.delegate = self
            window.contentView = NSHostingView(
                rootView: CloudShareWindowView(plugin: self, items: items, language: language)
                    .environment(\.locale, language.locale)
                    .environment(\.layoutDirection, language.isRightToLeft ? .rightToLeft : .leftToRight)
                    .environment(\.islandVisualStyle, settingsStore.settings.islandVisualStyle)
                    .environment(\.islandControlStyle, settingsStore.settings.islandControlStyle)
            )
            windowItemIDs = ids
            windowLanguage = language
            self.window = window
            centerWindowProgrammatically(window)
        }
        if let window {
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
        }
    }

    func startUpload(items: [FileShelfItem], expiry: CloudShareExpiry? = nil) {
        guard isEnabled, uploadID == nil else { return }
        flushConfiguration()
        guard ShelfContextAction.compressFiles.supports(items) else {
            uploadState = .failed(ShelfContextActionError.unsupportedSelection.localizedDescription)
            return
        }
        let id = UUID()
        uploadID = id
        uploadState = .preparing
        statusMessage = nil
        progressThrottle = CloudShareProgressThrottle()
        let currentConfig = configuration
        let chosenExpiry = expiry ?? currentConfig.defaultExpiry
        let shelf = self.shelf
        let credentialStore = self.credentialStore
        let s3Provider = self.s3Provider
        let tempDir = temporaryDirectory
        let archive = self.archive
        let stagingLock = activeStagingDirectoriesLock
        let onProgress: @Sendable (Double) -> Void = { [weak self] progress in
            Task { @MainActor in
                guard let self, self.uploadID == id else { return }
                if self.progressThrottle.shouldEmit(progress) {
                    self.uploadState = .uploading(progress)
                }
            }
        }

        uploadTask = Task { [weak self] in
            defer {
                if self?.uploadID == id {
                    self?.uploadID = nil
                    self?.uploadTask = nil
                }
            }
            do {
                try Task.checkCancellation()
                let urls = try ShelfContextActions.fileURLs(items, in: shelf, requiresRegularFile: false)
                defer { urls.forEach(shelf.endAccessing) }
                let entry: CloudShareHistoryEntry = try await CloudShareArchiveStaging.withPreparedFile(
                    urls: urls,
                    temporaryDirectory: tempDir,
                    archive: archive,
                    onStagingDirectoryChange: { dir in
                        stagingLock.withLock { $0[id] = dir }
                    }
                ) { preparedURL, displayName in
                    try Task.checkCancellation()
                    let stored: AWSSigV4Signer.Credentials?
                    switch await Self.runOffMain({ try credentialStore.credentials() }) {
                    case let .success(value): stored = value
                    case let .failure(error): throw error
                    }
                    guard let credentials = stored else {
                        throw CloudShareError.missingCredentials
                    }
                    return try await s3Provider.upload(
                        fileURL: preparedURL,
                        displayName: displayName,
                        configuration: currentConfig,
                        credentials: credentials,
                        expiry: chosenExpiry,
                        onProgress: { onProgress($0) }
                    )
                }
                if Task.isCancelled || self?.uploadID != id {
                    let cleanupTask = Task.detached(priority: .utility) { [weak self] in
                        await Self.handleCancelledCompletedUpload(
                            entry,
                            configuration: currentConfig,
                            credentialStore: credentialStore,
                            s3Provider: s3Provider,
                            recordFallback: { leaked in
                                self?.recordHistory(leaked)
                            }
                        )
                    }
                    _ = await cleanupTask.value
                    if let self, self.uploadID == id {
                        self.uploadState = .cancelled
                    }
                    return
                }
                guard let self else { return }
                self.recordHistory(entry)
                self.uploadState = .ready(entry)
            } catch {
                guard let self, self.uploadID == id else { return }
                if error is CancellationError || (error as? URLError)?.code == .cancelled || Task.isCancelled {
                    self.uploadState = .cancelled
                } else {
                    self.uploadState = .failed(error.localizedDescription)
                }
            }
        }
    }

    func cancelUpload() {
        uploadTask?.cancel()
        uploadTask = nil
        uploadID = nil
        if case .preparing = uploadState { uploadState = .cancelled }
        if case .uploading = uploadState { uploadState = .cancelled }
    }

    func deleteHistoryEntry(_ entry: CloudShareHistoryEntry, deleteRemote: Bool) async {
        guard !deletingEntryIDs.contains(entry.id) else { return }
        deletingEntryIDs.insert(entry.id)
        defer { deletingEntryIDs.remove(entry.id) }
        if deleteRemote, entry.provider == .s3, let objectKey = entry.objectKey {
            do {
                let store = credentialStore
                let stored: AWSSigV4Signer.Credentials?
                switch await Self.runOffMain({ try store.credentials() }) {
                case let .success(value): stored = value
                case let .failure(error): throw error
                }
                guard let credentials = stored else {
                    throw CloudShareError.missingCredentials
                }
                let targetConfig = try Self.deletionConfiguration(for: entry, current: configuration)
                try await s3Provider.deleteObject(key: objectKey, configuration: targetConfig, credentials: credentials)
                historyErrorMessage = nil
            } catch {
                historyErrorMessage = error.localizedDescription
                return
            }
        } else {
            historyErrorMessage = nil
        }
        history.removeAll { $0.id == entry.id }
        if cachedQRImages?.entryID == entry.id {
            cachedQRImages = nil
        }
        persistHistory()
        if case let .ready(current) = uploadState, current.id == entry.id {
            uploadState = .idle
        }
    }

    static func deletionConfiguration(
        for entry: CloudShareHistoryEntry,
        current: CloudShareConfiguration
    ) throws -> CloudShareConfiguration {
        guard let storedEndpoint = entry.endpointURL,
              let originalKey = CloudShareURLValidator.normalizedEndpointComparisonKey(storedEndpoint),
              let currentKey = CloudShareURLValidator.normalizedEndpointComparisonKey(current.s3EndpointURL),
              originalKey == currentKey
        else {
            throw CloudShareError.remoteDestinationMismatch
        }
        var target = current
        target.s3EndpointURL = storedEndpoint
        if let bucket = entry.bucket, !bucket.isEmpty {
            target.s3Bucket = bucket
        }
        if let region = entry.region, !region.isEmpty {
            target.s3Region = region
        }
        if let addressingStyle = entry.addressingStyle {
            target.s3AddressingStyle = addressingStyle
        }
        return target
    }

    private static func handleCancelledCompletedUpload(
        _ entry: CloudShareHistoryEntry,
        configuration: CloudShareConfiguration,
        credentialStore: CloudShareCredentialStoring,
        s3Provider: S3CloudShareProvider,
        recordFallback: @MainActor (CloudShareHistoryEntry) -> Void
    ) async {
        if entry.provider == .s3, let objectKey = entry.objectKey {
            do {
                guard let credentials = try credentialStore.credentials() else {
                    throw CloudShareError.missingCredentials
                }
                let targetConfig = try deletionConfiguration(for: entry, current: configuration)
                try await s3Provider.deleteObject(key: objectKey, configuration: targetConfig, credentials: credentials)
                return
            } catch {
                // Keep the completed entry in history so the user can inspect or delete it manually.
            }
        }
        await MainActor.run {
            recordFallback(entry)
        }
    }

    func shutdown() {
        flushConfiguration()
        invalidateConnectionTest()
        closeWindowAndCancel()
        let stagingDirectories = activeStagingDirectoriesLock.withLock { directories -> [URL] in
            let current = Array(directories.values)
            directories.removeAll()
            return current
        }
        for stagingDirectory in stagingDirectories {
            try? FileManager.default.removeItem(at: stagingDirectory)
        }
        uploadState = .idle
        statusMessage = nil
        historyErrorMessage = nil
    }

    func windowDidMove(_ notification: Notification) {
        if !isProgrammaticWindowFrameChange {
            windowDidMoveByUser = true
        }
    }

    func windowDidResize(_ notification: Notification) {
        guard let window, !windowDidMoveByUser else { return }
        centerWindowProgrammatically(window, on: window.screen)
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
        windowItemIDs = []
        windowLanguage = nil
        windowDidMoveByUser = false
        cancelUpload()
        uploadState = .idle
        statusMessage = nil
        historyErrorMessage = nil
    }

    private func centerWindowProgrammatically(_ window: NSWindow, on screen: NSScreen? = nil) {
        isProgrammaticWindowFrameChange = true
        defer { isProgrammaticWindowFrameChange = false }
        WindowPlacement.center(window, on: screen)
    }

    private func closeWindowAndCancel() {
        cancelUpload()
        uploadState = .idle
        statusMessage = nil
        historyErrorMessage = nil
        let activeWindow = window
        window = nil
        windowItemIDs = []
        windowLanguage = nil
        windowDidMoveByUser = false
        activeWindow?.delegate = nil
        activeWindow?.close()
    }

    private static func runOffMain<T: Sendable>(_ operation: @escaping @Sendable () throws -> T) async -> Result<T, Error> {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: Result { try operation() })
            }
        }
    }

    private func recordHistory(_ entry: CloudShareHistoryEntry) {
        history.insert(entry, at: 0)
        if history.count > CloudSharePersistence.maxHistoryCount {
            history = Array(history.prefix(CloudSharePersistence.maxHistoryCount))
        }
        persistHistory()
    }

    private func schedulePersistConfiguration() {
        hasPendingConfigSave = true
        configPersistTask?.cancel()
        let delay = configPersistDebounce
        configPersistTask = Task { [weak self] in
            do {
                try await Task.sleep(for: delay)
            } catch {
                return
            }
            guard let self, !Task.isCancelled else { return }
            self.flushConfiguration()
        }
    }

    func flushConfiguration() {
        configPersistTask?.cancel()
        configPersistTask = nil
        guard hasPendingConfigSave else { return }
        hasPendingConfigSave = false
        persistConfiguration()
    }

    private func persistConfiguration() {
        do {
            try persistence.saveConfiguration(configuration)
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    private func persistHistory() {
        do {
            try persistence.saveHistory(history)
        } catch {
            historyErrorMessage = error.localizedDescription
        }
    }
}

struct CloudShareProgressThrottle {
    private var lastEmissionTime: ContinuousClock.Instant?
    private var lastProgress: Double?
    private let clock = ContinuousClock()
    private let minInterval: Duration
    private let minDelta: Double

    init(minInterval: Duration = .milliseconds(50), minDelta: Double = 0.01) {
        self.minInterval = minInterval
        self.minDelta = minDelta
    }

    mutating func shouldEmit(_ progress: Double) -> Bool {
        let now = clock.now
        if progress >= 1.0 {
            lastEmissionTime = now
            lastProgress = 1.0
            return true
        }
        guard let previousTime = lastEmissionTime, let previousProgress = lastProgress else {
            lastEmissionTime = now
            lastProgress = progress
            return true
        }
        if now - previousTime >= minInterval || abs(progress - previousProgress) >= minDelta {
            lastEmissionTime = now
            lastProgress = progress
            return true
        }
        return false
    }
}
