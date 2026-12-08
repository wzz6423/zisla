import Foundation
import ZislaCore

// MARK: - Cleanup models

public struct DiskCleanupCandidate: Equatable, Identifiable, Sendable {
    public var id: URL { url }
    public var url: URL
    public var kind: DiskCleanupKind
    public var safetyLevel: DiskCleanupSafetyLevel
    public var byteSize: UInt64
    public var displayName: String
    public var detail: String?
    public var source: String?

    var retainedCopyURL: URL? = nil

    public var isActionable: Bool {
        safetyLevel != .analysisOnly && kind.safetyLevel != .analysisOnly
    }

    public init(
        url: URL,
        kind: DiskCleanupKind,
        byteSize: UInt64,
        displayName: String,
        detail: String? = nil,
        safetyLevel: DiskCleanupSafetyLevel? = nil,
        source: String? = nil
    ) {
        self.url = url
        self.kind = kind
        self.safetyLevel = safetyLevel ?? kind.safetyLevel
        self.byteSize = byteSize
        self.displayName = displayName
        self.detail = detail
        self.source = source
    }
}

public enum DiskCleanupSafetyLevel: String, Equatable, Sendable {
    case safeToClean
    case requiresManualReview
    case analysisOnly

    public var title: String {
        switch self {
        case .safeToClean: "可安全清理"
        case .requiresManualReview: "需人工复核"
        case .analysisOnly: "仅分析"
        }
    }

    public var reason: String {
        switch self {
        case .safeToClean: "可再生数据；下次使用时可能重新生成或下载"
        case .requiresManualReview: "可能是用户文件、诊断资料或仍有保留价值的数据"
        case .analysisOnly: "可能包含持久数据或系统状态；只展示，不会移入废纸篓"
        }
    }
}

/// Controls breadth and thresholds for a read-only cleanup scan.
public struct DiskCleanupScanOptions: Equatable, Sendable {
    public var largeFileThreshold: UInt64
    public var oldFileAge: TimeInterval
    public var unfinishedDownloadAge: TimeInterval
    public var userFileMaxDepth: Int
    /// Kept for source compatibility; analysis-only categories are no longer scanned.
    public var includeAnalysisOnly: Bool
    public var referenceDate: Date?
    public var additionalUserDirectories: [URL]

    public init(
        largeFileThreshold: UInt64 = 50 * 1024 * 1024,
        oldFileAge: TimeInterval = 30 * 24 * 3600,
        unfinishedDownloadAge: TimeInterval = 3 * 24 * 3600,
        userFileMaxDepth: Int = 8,
        includeAnalysisOnly: Bool = true,
        referenceDate: Date? = nil,
        additionalUserDirectories: [URL] = []
    ) {
        self.largeFileThreshold = max(1, largeFileThreshold)
        self.oldFileAge = max(0, oldFileAge)
        self.unfinishedDownloadAge = max(0, unfinishedDownloadAge)
        self.userFileMaxDepth = min(16, max(1, userFileMaxDepth))
        self.includeAnalysisOnly = includeAnalysisOnly
        self.referenceDate = referenceDate
        self.additionalUserDirectories = additionalUserDirectories
    }

    public static let `default` = DiskCleanupScanOptions()
}

public enum DiskCleanupKind: String, Equatable, Sendable, CaseIterable {
    /// Rebuilable app, sandbox, and group container caches under the current user's Library.
    case appCache
    case cache
    case log
    case trash
    case developerArtifacts
    case temporaryFiles
    /// Rebuilable caches for package managers and language toolchains (not user project directories).
    case packageManagerCache
    case crashReport
    case diskImage
    case largeFile
    case duplicateFile
    case browserCache
    case mailDownloads
    case unfinishedDownload
    case iosBackup
    case projectBuildArtifact
    case xcodeArchive
    case simulatorData
    case applicationResidual
    case timeMachineSnapshot
    case dockerData
    case virtualMachineData
    case aiToolCache
    case aiSessionWorkspace
    case languagePack
    case cloudStorageCache

    public var safetyLevel: DiskCleanupSafetyLevel {
        switch self {
        case .appCache, .cache, .developerArtifacts, .packageManagerCache,
             .browserCache, .projectBuildArtifact, .aiToolCache:
            .safeToClean
        case .log, .trash, .temporaryFiles, .crashReport, .diskImage, .largeFile, .duplicateFile,
             .mailDownloads, .unfinishedDownload, .iosBackup, .xcodeArchive, .applicationResidual,
             .languagePack, .aiSessionWorkspace:
            .requiresManualReview
        case .simulatorData, .timeMachineSnapshot, .dockerData, .virtualMachineData, .cloudStorageCache:
            .analysisOnly
        }
    }

    /// When the same path appears in multiple scan categories, the higher value (more specific kind) takes precedence.
    public var classificationPriority: Int {
        switch self {
        case .crashReport: 90
        case .temporaryFiles: 85
        case .packageManagerCache: 80
        case .developerArtifacts: 70
        case .diskImage: 60
        case .duplicateFile: 50
        case .largeFile: 40
        case .appCache: 35
        case .cache: 30
        case .log: 20
        case .trash: 10
        case .iosBackup: 95
        case .timeMachineSnapshot: 94
        case .applicationResidual: 93
        case .mailDownloads: 92
        case .browserCache: 88
        case .projectBuildArtifact: 86
        case .xcodeArchive: 84
        case .simulatorData: 83
        case .dockerData: 82
        case .virtualMachineData: 81
        case .aiToolCache: 79
        case .aiSessionWorkspace: 96
        case .languagePack: 78
        case .cloudStorageCache: 77
        case .unfinishedDownload: 76
        }
    }
}

public struct DiskCleanupFailure: Equatable, Sendable {
    public var url: URL
    public var message: String
    public var isPermissionDenied: Bool

    public init(url: URL, message: String, isPermissionDenied: Bool = false) {
        self.url = url
        self.message = message
        self.isPermissionDenied = isPermissionDenied
    }
}

public struct DiskCleanupResult: Equatable, Sendable {
    public var successCount: Int
    public var freedBytes: UInt64
    public var failures: [DiskCleanupFailure]
    public var alreadyAbsentCount: Int

    public init(successCount: Int, freedBytes: UInt64, failures: [DiskCleanupFailure], alreadyAbsentCount: Int = 0) {
        self.successCount = successCount
        self.freedBytes = freedBytes
        self.failures = failures
        self.alreadyAbsentCount = alreadyAbsentCount
    }
}

public enum DiskCleanupError: Error, LocalizedError, Equatable, Sendable {
    case pathOutsideAllowedRoots
    case notAFileURL
    case analysisOnlyCandidate
    case sessionWorkspaceProtected
    case applicationInstallationChanged

    public var errorDescription: String? {
        switch self {
        case .pathOutsideAllowedRoots: "目标不在允许清理的用户目录内"
        case .notAFileURL: "仅支持本地文件路径"
        case .analysisOnlyCandidate: "该项目仅用于分析，不能移入废纸篓"
        case .sessionWorkspaceProtected: AppLocalization.text("会话仍保留或无法确认删除状态，已保留工作目录")
        case .applicationInstallationChanged: AppLocalization.text("应用副本或当前版本状态已变化，已保留目标")
        }
    }
}
