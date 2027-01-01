import Foundation

public enum ICloudItemUploadState: Equatable, Sendable {
    case pending
    case uploaded
    case failed(String)
}

public protocol ICloudDriveFileOperations: Sendable {
    var isICloudAvailable: Bool { get }
    func isUbiquitousItem(at url: URL) -> Bool
    func isItemUploaded(at url: URL) -> Bool
    func uploadState(at url: URL) -> ICloudItemUploadState
    func fileExists(atPath path: String) -> Bool
    func copyItem(at srcURL: URL, to dstURL: URL) throws
    func removeItem(at url: URL) throws
    func urlForPublishingUbiquitousItem(at url: URL, expiration outDate: AutoreleasingUnsafeMutablePointer<NSDate?>?) throws -> URL
}

public extension ICloudDriveFileOperations {
    func uploadState(at url: URL) -> ICloudItemUploadState {
        isItemUploaded(at: url) ? .uploaded : .pending
    }
}

public struct DefaultICloudDriveFileOperations: ICloudDriveFileOperations, Sendable {
    public init() {}

    public var isICloudAvailable: Bool {
        FileManager.default.ubiquityIdentityToken != nil
    }

    public func isUbiquitousItem(at url: URL) -> Bool {
        FileManager.default.isUbiquitousItem(at: url)
    }

    public func isItemUploaded(at url: URL) -> Bool {
        uploadState(at: url) == .uploaded
    }

    public func uploadState(at url: URL) -> ICloudItemUploadState {
        var url = url
        // Clear cached ubiquity values so repeated polling observes fresh CloudDocs upload state and errors.
        url.removeCachedResourceValue(forKey: .ubiquitousItemIsUploadedKey)
        url.removeCachedResourceValue(forKey: .ubiquitousItemUploadingErrorKey)
        guard let values = try? url.resourceValues(forKeys: [.ubiquitousItemIsUploadedKey, .ubiquitousItemUploadingErrorKey]) else {
            return .pending
        }
        if let error = values.ubiquitousItemUploadingError {
            return .failed(error.localizedDescription)
        }
        return values.ubiquitousItemIsUploaded == true ? .uploaded : .pending
    }

    public func fileExists(atPath path: String) -> Bool {
        FileManager.default.fileExists(atPath: path)
    }

    public func copyItem(at srcURL: URL, to dstURL: URL) throws {
        try FileManager.default.copyItem(at: srcURL, to: dstURL)
    }

    public func removeItem(at url: URL) throws {
        try FileManager.default.removeItem(at: url)
    }

    public func urlForPublishingUbiquitousItem(
        at url: URL,
        expiration outDate: AutoreleasingUnsafeMutablePointer<NSDate?>?
    ) throws -> URL {
        try FileManager.default.url(forPublishingUbiquitousItemAt: url, expiration: outDate)
    }
}

public struct ICloudDriveShareProvider: Sendable {
    private let files: ICloudDriveFileOperations
    private let uploadPollInterval: Duration
    private let uploadTimeout: Duration
    private let waitForPoll: @Sendable (Duration) async throws -> Void

    public init(
        files: ICloudDriveFileOperations = DefaultICloudDriveFileOperations(),
        uploadPollInterval: Duration = .milliseconds(250),
        uploadTimeout: Duration = .seconds(60),
        waitForPoll: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.files = files
        self.uploadPollInterval = uploadPollInterval
        self.uploadTimeout = uploadTimeout
        self.waitForPoll = waitForPoll
    }

    public var isICloudAvailable: Bool {
        files.isICloudAvailable
    }

    public func isUbiquitousItem(at url: URL) -> Bool {
        files.isUbiquitousItem(at: url)
    }

    public func uniqueDestinationURL(for fileName: String, in folderURL: URL) -> URL {
        let sanitized = CloudShareURLValidator.sanitizeFileName(fileName)
        let candidate = folderURL.appendingPathComponent(sanitized, isDirectory: false)
        if !files.fileExists(atPath: candidate.path) {
            return candidate
        }
        let stem = (sanitized as NSString).deletingPathExtension
        let ext = (sanitized as NSString).pathExtension
        for suffix in 2...10_000 {
            let numbered = ext.isEmpty ? "\(stem)-\(suffix)" : "\(stem)-\(suffix).\(ext)"
            let next = folderURL.appendingPathComponent(numbered, isDirectory: false)
            if !files.fileExists(atPath: next.path) {
                return next
            }
        }
        let fallback = ext.isEmpty ? "\(stem)-\(UUID().uuidString)" : "\(stem)-\(UUID().uuidString).\(ext)"
        return folderURL.appendingPathComponent(fallback, isDirectory: false)
    }

    public func share(
        fileURL: URL,
        displayName: String,
        targetFolderURL: URL,
        date: Date = Date(),
        onUploadStarted: @Sendable () -> Void = {}
    ) async throws -> CloudShareHistoryEntry {
        guard files.isICloudAvailable else {
            throw CloudShareError.iCloudUnavailable
        }
        guard files.fileExists(atPath: targetFolderURL.path) else {
            throw CloudShareError.iCloudFolderMissing
        }
        guard files.isUbiquitousItem(at: targetFolderURL) else {
            throw CloudShareError.iCloudFolderNotSynced
        }
        let values = try fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values.isRegularFile == true else {
            throw CloudShareError.fileUnavailable
        }

        let destination = uniqueDestinationURL(for: displayName, in: targetFolderURL)
        onUploadStarted()
        try files.copyItem(at: fileURL, to: destination)
        var shouldRemoveCopy = true
        defer {
            if shouldRemoveCopy {
                try? files.removeItem(at: destination)
            }
        }

        try await waitUntilUploaded(at: destination)
        try Task.checkCancellation()

        var expiration: NSDate?
        let shareURL: URL
        do {
            shareURL = try files.urlForPublishingUbiquitousItem(at: destination, expiration: &expiration)
        } catch {
            throw CloudShareError.iCloudPublishFailed(error.localizedDescription)
        }
        try Task.checkCancellation()
        shouldRemoveCopy = false
        return CloudShareHistoryEntry(
            fileName: destination.lastPathComponent,
            byteSize: Int64(values.fileSize ?? 0),
            provider: .iCloudDrive,
            shareURL: shareURL,
            createdAt: date,
            expiresAt: expiration as Date?
        )
    }

    private func waitUntilUploaded(at destination: URL) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: uploadTimeout)
        while true {
            switch files.uploadState(at: destination) {
            case .uploaded:
                return
            case let .failed(detail):
                throw CloudShareError.iCloudUploadFailed(detail)
            case .pending:
                break
            }
            try Task.checkCancellation()
            guard clock.now < deadline else {
                throw CloudShareError.iCloudUploadTimedOut
            }
            try await waitForPoll(uploadPollInterval)
        }
    }
}
