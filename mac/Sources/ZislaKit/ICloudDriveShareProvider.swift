import Foundation

public protocol ICloudDriveFileOperations: Sendable {
    var isICloudAvailable: Bool { get }
    func isUbiquitousItem(at url: URL) -> Bool
    func fileExists(atPath path: String) -> Bool
    func copyItem(at srcURL: URL, to dstURL: URL) throws
    func urlForPublishingUbiquitousItem(at url: URL, expiration outDate: AutoreleasingUnsafeMutablePointer<NSDate?>?) throws -> URL
}

public struct DefaultICloudDriveFileOperations: ICloudDriveFileOperations, Sendable {
    public init() {}

    public var isICloudAvailable: Bool {
        FileManager.default.ubiquityIdentityToken != nil
    }

    public func isUbiquitousItem(at url: URL) -> Bool {
        FileManager.default.isUbiquitousItem(at: url)
    }

    public func fileExists(atPath path: String) -> Bool {
        FileManager.default.fileExists(atPath: path)
    }

    public func copyItem(at srcURL: URL, to dstURL: URL) throws {
        try FileManager.default.copyItem(at: srcURL, to: dstURL)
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

    public init(files: ICloudDriveFileOperations = DefaultICloudDriveFileOperations()) {
        self.files = files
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
        date: Date = Date()
    ) throws -> CloudShareHistoryEntry {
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
        try files.copyItem(at: fileURL, to: destination)

        var expiration: NSDate?
        let shareURL: URL
        do {
            shareURL = try files.urlForPublishingUbiquitousItem(at: destination, expiration: &expiration)
        } catch {
            throw CloudShareError.iCloudPublishFailed(error.localizedDescription)
        }
        return CloudShareHistoryEntry(
            fileName: destination.lastPathComponent,
            byteSize: Int64(values.fileSize ?? 0),
            provider: .iCloudDrive,
            shareURL: shareURL,
            createdAt: date,
            expiresAt: expiration as Date?
        )
    }
}
