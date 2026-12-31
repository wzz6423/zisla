import AppKit
import Combine
import Darwin
import Foundation
import SwiftUI
import ZislaCore
import ZislaKit

@MainActor
final class CloudSharePlugin: NSObject, ObservableObject, NSWindowDelegate {
    nonisolated static let id = "dev.zisla.cloud-share"
    nonisolated static let titleKey = "云端分享"
    nonisolated static let subtitleKey = "上传文件至自建 S3 / R2 或 iCloud Drive，生成分享链接与二维码。"
    nonisolated static let symbol = "icloud.and.arrow.up"

    enum UploadState: Equatable {
        case idle
        case preparing
        case uploading(Double?)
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
            if configuration.provider != oldValue.provider
                || configuration.s3EndpointURL != oldValue.s3EndpointURL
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
    @Published private(set) var uploadState: UploadState = .idle
    @Published private(set) var connectionTestState: ConnectionTestState = .idle
    @Published private(set) var deletingEntryIDs: Set<UUID> = []
    @Published private(set) var statusMessage: String?

    private let shelf: FileShelfStore
    private let settingsStore: FeatureSettingsStore
    private let persistence: CloudSharePersistence
    private let credentialStore: CloudShareCredentialStoring
    private let s3Provider: S3CloudShareProvider
    private let iCloudProvider: ICloudDriveShareProvider
    private let temporaryDirectory: URL
    private let configPersistDebounce: Duration
    private let archive: @Sendable ([URL], URL) async throws -> Void
    private var settingsCancellable: AnyCancellable?
    private var uploadTask: Task<Void, Never>?
    private var uploadID: UUID?
    private var connectionTestTask: Task<Void, Never>?
    private var connectionTestGeneration = 0
    private var configPersistTask: Task<Void, Never>?
    private var hasPendingConfigSave = false
    private var activeICloudFolderURL: URL?
    private var window: NSWindow?
    private var windowItemIDs: [UUID] = []
    private var isLoading = true

    init(
        shelf: FileShelfStore,
        settingsStore: FeatureSettingsStore,
        persistence: CloudSharePersistence = CloudSharePersistence(),
        credentialStore: CloudShareCredentialStoring = KeychainCloudShareCredentialStore(),
        s3Provider: S3CloudShareProvider = S3CloudShareProvider(),
        iCloudProvider: ICloudDriveShareProvider = ICloudDriveShareProvider(),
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
        self.iCloudProvider = iCloudProvider
        self.temporaryDirectory = temporaryDirectory
        self.configPersistDebounce = configPersistDebounce
        self.archive = archive
        configuration = .default
        super.init()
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

    private func loadInitialState() {
        do {
            configuration = try persistence.loadConfiguration()
        } catch {
            statusMessage = error.localizedDescription
        }
        do {
            history = try persistence.loadHistory()
        } catch {
            statusMessage = error.localizedDescription
        }
        // Defer Keychain presence checks until the plugin is enabled or Settings is opened.
        if isEnabled {
            refreshCredentialStatus()
        }
    }

    func refreshCredentialStatus() {
        hasStoredCredentials = credentialStore.hasCredentials()
    }

    func saveCredentials(accessKeyID: String, secretAccessKey: String) -> Bool {
        flushConfiguration()
        do {
            try credentialStore.save(AWSSigV4Signer.Credentials(
                accessKeyID: accessKeyID,
                secretAccessKey: secretAccessKey
            ))
            hasStoredCredentials = true
            invalidateConnectionTest()
            statusMessage = nil
            return true
        } catch {
            statusMessage = error.localizedDescription
            return false
        }
    }

    func clearCredentials() {
        do {
            try credentialStore.delete()
            hasStoredCredentials = false
            invalidateConnectionTest()
            statusMessage = nil
        } catch {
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
        let credentials: AWSSigV4Signer.Credentials
        do {
            guard let stored = try credentialStore.credentials() else {
                connectionTestState = .failed(CloudShareError.missingCredentials.localizedDescription)
                return
            }
            credentials = stored
        } catch {
            connectionTestState = .failed(error.localizedDescription)
            return
        }
        connectionTestTask = Task { [weak self, s3Provider] in
            defer {
                if self?.connectionTestGeneration == generation {
                    self?.connectionTestTask = nil
                }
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

    func chooseICloudFolder(
        present: (NSOpenPanel) -> (NSApplication.ModalResponse, URL?) = { panel in
            WindowPlacement.prepareModal(panel, on: WindowPlacement.screenUnderMouse())
            return (panel.runModal(), panel.url)
        },
        makeBookmark: (URL) throws -> Data = { try ShelfDropPreset.Destination.makeBookmark(for: $0) }
    ) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = AppLocalization.text("选择")
        let iCloudRoot = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true)
        if FileManager.default.fileExists(atPath: iCloudRoot.path) {
            panel.directoryURL = iCloudRoot
        }
        let (response, url) = present(panel)
        panel.orderOut(nil)
        guard response == .OK, let url else { return }
        do {
            let bookmark = try makeBookmark(url)
            configuration.iCloudFolderBookmarkData = bookmark
            configuration.iCloudFolderDisplayPath = url.path
            statusMessage = nil
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    func clearICloudFolder() {
        releaseActiveICloudFolderScope()
        configuration.iCloudFolderBookmarkData = nil
        configuration.iCloudFolderDisplayPath = nil
    }

    func presentShareWindow(_ items: [FileShelfItem], language: AppLanguage) {
        guard isEnabled else { return }
        let ids = items.map(\.id)
        if window != nil, windowItemIDs != ids {
            closeWindowAndCancel()
        }
        if window == nil {
            uploadState = .idle
            statusMessage = nil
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
            )
            windowItemIDs = ids
            self.window = window
        }
        if let window {
            WindowPlacement.center(window)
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
        let currentConfig = configuration
        let chosenExpiry = expiry ?? currentConfig.defaultExpiry
        let shelf = self.shelf
        let credentialStore = self.credentialStore
        let s3Provider = self.s3Provider
        let iCloudProvider = self.iCloudProvider
        let tempDir = temporaryDirectory
        let archive = self.archive
        let onProgress: @Sendable (Double?) -> Void = { [weak self] progress in
            Task { @MainActor in
                guard let self, self.uploadID == id else { return }
                self.uploadState = .uploading(progress)
            }
        }

        uploadTask = Task { [weak self] in
            defer {
                if self?.uploadID == id {
                    self?.uploadID = nil
                    self?.uploadTask = nil
                }
                self?.releaseActiveICloudFolderScope()
            }
            do {
                try Task.checkCancellation()
                let urls = try ShelfContextActions.fileURLs(items, in: shelf, requiresRegularFile: false)
                defer { urls.forEach(shelf.endAccessing) }
                let iCloudFolderURL: URL?
                if currentConfig.provider == .iCloudDrive {
                    guard let owner = self else { return }
                    iCloudFolderURL = try owner.resolveAndAccessICloudFolder(
                        from: currentConfig.iCloudFolderBookmarkData,
                        fallbackPath: currentConfig.iCloudFolderDisplayPath
                    )
                } else {
                    iCloudFolderURL = nil
                }
                let entry: CloudShareHistoryEntry = try await CloudShareArchiveStaging.withPreparedFile(
                    urls: urls,
                    temporaryDirectory: tempDir,
                    archive: archive
                ) { preparedURL, displayName in
                    try Task.checkCancellation()
                    switch currentConfig.provider {
                    case .s3:
                        guard let credentials = try credentialStore.credentials() else {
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
                    case .iCloudDrive:
                        guard let iCloudFolderURL else { throw CloudShareError.iCloudFolderMissing }
                        return try await iCloudProvider.share(
                            fileURL: preparedURL,
                            displayName: displayName,
                            targetFolderURL: iCloudFolderURL,
                            onUploadStarted: { onProgress(nil) }
                        )
                    }
                }
                if Task.isCancelled || self?.uploadID != id {
                    await Self.handleCancelledCompletedUpload(
                        entry,
                        configuration: currentConfig,
                        credentialStore: credentialStore,
                        s3Provider: s3Provider,
                        recordFallback: { [weak self] leaked in
                            self?.recordHistory(leaked)
                        }
                    )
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
        releaseActiveICloudFolderScope()
        if case .preparing = uploadState { uploadState = .cancelled }
        if case .uploading = uploadState { uploadState = .cancelled }
    }

    func deleteHistoryEntry(_ entry: CloudShareHistoryEntry, deleteRemote: Bool) async {
        guard !deletingEntryIDs.contains(entry.id) else { return }
        deletingEntryIDs.insert(entry.id)
        defer { deletingEntryIDs.remove(entry.id) }
        if deleteRemote, entry.provider == .s3, let objectKey = entry.objectKey {
            do {
                guard let credentials = try credentialStore.credentials() else {
                    throw CloudShareError.missingCredentials
                }
                let targetConfig = try Self.deletionConfiguration(for: entry, current: configuration)
                try await s3Provider.deleteObject(key: objectKey, configuration: targetConfig, credentials: credentials)
                statusMessage = nil
            } catch {
                statusMessage = error.localizedDescription
                return
            }
        }
        history.removeAll { $0.id == entry.id }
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
              let originalURL = try? CloudShareURLValidator.validateEndpointURL(storedEndpoint),
              let currentURL = try? CloudShareURLValidator.validateEndpointURL(current.s3EndpointURL),
              originalURL.absoluteString == currentURL.absoluteString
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
        uploadState = .idle
        statusMessage = nil
    }

    func windowDidResize(_ notification: Notification) {
        if let window { WindowPlacement.center(window, on: window.screen) }
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
        windowItemIDs = []
        cancelUpload()
        uploadState = .idle
        statusMessage = nil
    }

    private func closeWindowAndCancel() {
        cancelUpload()
        uploadState = .idle
        statusMessage = nil
        let activeWindow = window
        window = nil
        windowItemIDs = []
        activeWindow?.delegate = nil
        activeWindow?.close()
    }

    static func resolveICloudFolderURL(
        bookmarkData: Data?,
        fallbackPath: String?,
        resolveScoped: (Data, inout Bool) throws -> URL = { data, isStale in
            try URL(resolvingBookmarkData: data, options: [.withSecurityScope, .withoutUI], relativeTo: nil, bookmarkDataIsStale: &isStale)
        },
        resolveMinimal: (Data, inout Bool) throws -> URL = { data, isStale in
            try URL(resolvingBookmarkData: data, options: .withoutUI, relativeTo: nil, bookmarkDataIsStale: &isStale)
        }
    ) throws -> (url: URL, isStale: Bool) {
        if let bookmarkData {
            var isStale = false
            if let url = try? resolveScoped(bookmarkData, &isStale), url.isFileURL {
                return (url, isStale)
            }
            isStale = false
            if let url = try? resolveMinimal(bookmarkData, &isStale), url.isFileURL {
                return (url, isStale)
            }
        }
        guard let fallbackPath,
              !fallbackPath.isEmpty,
              fallbackPath.hasPrefix("/"),
              isNonSymlinkDirectory(path: fallbackPath)
        else { throw CloudShareError.iCloudFolderMissing }
        return (URL(fileURLWithPath: fallbackPath, isDirectory: true), false)
    }

    private static func isNonSymlinkDirectory(path: String) -> Bool {
        var info = stat()
        return lstat(path, &info) == 0 && (info.st_mode & S_IFMT) == S_IFDIR
    }

    private func resolveAndAccessICloudFolder(from bookmarkData: Data?, fallbackPath: String?) throws -> URL {
        let (url, isStale) = try Self.resolveICloudFolderURL(bookmarkData: bookmarkData, fallbackPath: fallbackPath)
        releaseActiveICloudFolderScope()
        if url.startAccessingSecurityScopedResource() {
            activeICloudFolderURL = url
        }
        if isStale, let refreshed = try? ShelfDropPreset.Destination.makeBookmark(for: url) {
            configuration.iCloudFolderBookmarkData = refreshed
        }
        return url
    }

    private func releaseActiveICloudFolderScope() {
        activeICloudFolderURL?.stopAccessingSecurityScopedResource()
        activeICloudFolderURL = nil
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
            statusMessage = error.localizedDescription
        }
    }
}
