import CryptoKit
import Foundation

public struct LipReadingModelManifest: Sendable, Equatable {
    public static let modelFileName = "lipread_ctc.int8.onnx"
    public static let tokensFileName = "tokens.json"
    public static let runtimeLibraryFileName = "libonnxruntime.1.23.2.dylib"
    public static let modelSHA256 = "da02d72ee472eb3d7d50f7dd309bfe81973acb4cac8bb770dd86aa97872f195b"
    public static let tokensSHA256 = "97f0f20cfebadaf51f7cdb9e7a26835fa0fbd6a956701434e899a4f9934d979c"
    public static let defaultModelBaseURL = URL(
        string: "https://huggingface.co/wzz6423/zisla-lip-reading/resolve/0b232a7d002c95214bd40d1b684176e6edb425da/"
    )!
    private static let modelScopeBaseURL = URL(
        string: "https://modelscope.cn/models/wzz6423/zisla-lip-reading/resolve/553c48d28dde5980c9dc16f18d8561296fded12c/?view=false"
    )!

    #if arch(arm64)
        private static let runtimeAssetID = "308474683"
        public static let defaultRuntimeArchiveURL = URL(
            string: "https://github.com/microsoft/onnxruntime/releases/download/v1.23.2/onnxruntime-osx-arm64-1.23.2.tgz"
        )!
        public static let defaultRuntimeArchiveSHA256 =
            "b4d513ab2b26f088c66891dbbc1408166708773d7cc4163de7bdca0e9bbb7856"
        public static let defaultRuntimeArchiveMember =
            "onnxruntime-osx-arm64-1.23.2/lib/libonnxruntime.1.23.2.dylib"
    #else
        private static let runtimeAssetID = "308474652"
        public static let defaultRuntimeArchiveURL = URL(
            string: "https://github.com/microsoft/onnxruntime/releases/download/v1.23.2/onnxruntime-osx-x86_64-1.23.2.tgz"
        )!
        public static let defaultRuntimeArchiveSHA256 =
            "d10359e16347b57d9959f7e80a225a5b4a66ed7d7e007274a15cae86836485a6"
        public static let defaultRuntimeArchiveMember =
            "onnxruntime-osx-x86_64-1.23.2/lib/libonnxruntime.1.23.2.dylib"
    #endif

    public let modelURL: URL
    public let modelSHA256: String
    public let tokensURL: URL
    public let tokensSHA256: String
    public let fallbackModelBaseURL: URL?
    public let runtimeArchiveURL: URL
    public let runtimeArchiveSHA256: String
    public let runtimeArchiveMember: String

    fileprivate var fallbackRuntimeRequest: URLRequest? {
        guard runtimeArchiveURL == Self.defaultRuntimeArchiveURL else { return nil }
        let url = URL(string: "https://api.github.com/repos/microsoft/onnxruntime/releases/assets/\(Self.runtimeAssetID)")!
        var request = URLRequest(url: url)
        request.setValue("application/octet-stream", forHTTPHeaderField: "Accept")
        return request
    }

    public init(
        modelURL: URL,
        modelSHA256: String = LipReadingModelManifest.modelSHA256,
        tokensURL: URL,
        tokensSHA256: String = LipReadingModelManifest.tokensSHA256,
        fallbackModelBaseURL: URL? = nil,
        runtimeArchiveURL: URL = LipReadingModelManifest.defaultRuntimeArchiveURL,
        runtimeArchiveSHA256: String = LipReadingModelManifest.defaultRuntimeArchiveSHA256,
        runtimeArchiveMember: String = LipReadingModelManifest.defaultRuntimeArchiveMember
    ) {
        self.modelURL = modelURL
        self.modelSHA256 = modelSHA256
        self.tokensURL = tokensURL
        self.tokensSHA256 = tokensSHA256
        self.fallbackModelBaseURL = fallbackModelBaseURL
        self.runtimeArchiveURL = runtimeArchiveURL
        self.runtimeArchiveSHA256 = runtimeArchiveSHA256
        self.runtimeArchiveMember = runtimeArchiveMember
    }

    public static func resolved(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        regionCode: String? = Locale.current.region?.identifier
    ) -> Self {
        if let raw = environment["ZISLA_LIP_READING_MODEL_BASE_URL"],
           let candidate = URL(string: raw),
           candidate.scheme?.lowercased() == "https",
           candidate.host?.isEmpty == false {
            return Self(
                modelURL: candidate.appendingPathComponent(modelFileName),
                tokensURL: candidate.appendingPathComponent(tokensFileName)
            )
        }
        let preferModelScope = regionCode == "CN"
        let base = preferModelScope ? modelScopeBaseURL : defaultModelBaseURL
        return Self(
            modelURL: base.appendingPathComponent(modelFileName),
            tokensURL: base.appendingPathComponent(tokensFileName),
            fallbackModelBaseURL: preferModelScope ? defaultModelBaseURL : modelScopeBaseURL
        )
    }
}

public enum LipReadingDownloadError: LocalizedError, Equatable, Sendable {
    case httpError(Int)
    case checksumMismatch(file: String)
    case extractionFailed(String)
    case cancelled

    public var errorDescription: String? {
        switch self {
        case let .httpError(code):
            "HTTP \(code)"
        case let .checksumMismatch(file):
            "Checksum verification failed for \(file)."
        case let .extractionFailed(message):
            message
        case .cancelled:
            "Download cancelled."
        }
    }
}

public struct LipReadingInstalledFiles: Equatable, Sendable {
    public let directory: URL
    public let modelURL: URL
    public let tokensURL: URL
    public let runtimeLibraryURL: URL
}

public enum LipReadingModelStore {
    public static func installedFiles(in directory: URL) -> LipReadingInstalledFiles? {
        let modelURL = directory.appendingPathComponent(LipReadingModelManifest.modelFileName, isDirectory: false)
        let tokensURL = directory.appendingPathComponent(LipReadingModelManifest.tokensFileName, isDirectory: false)
        let runtimeLibraryURL = directory.appendingPathComponent(
            LipReadingModelManifest.runtimeLibraryFileName,
            isDirectory: false
        )
        guard isRegularNonSymlinkFile(modelURL),
              isRegularNonSymlinkFile(tokensURL),
              isRegularNonSymlinkFile(runtimeLibraryURL) else {
            return nil
        }
        return LipReadingInstalledFiles(
            directory: directory,
            modelURL: modelURL,
            tokensURL: tokensURL,
            runtimeLibraryURL: runtimeLibraryURL
        )
    }

    public static func removeInstalledFiles(in directory: URL) throws {
        let fileManager = FileManager.default
        for name in [
            LipReadingModelManifest.modelFileName,
            LipReadingModelManifest.tokensFileName,
            LipReadingModelManifest.runtimeLibraryFileName,
        ] {
            let target = directory.appendingPathComponent(name, isDirectory: false)
            if fileManager.fileExists(atPath: target.path) {
                try fileManager.removeItem(at: target)
            }
        }
    }

    public static func sha256Hex(of fileURL: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = try handle.read(upToCount: 1_048_576) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    public static func install(
        into directory: URL,
        manifest: LipReadingModelManifest = .resolved(),
        sessionConfiguration: URLSessionConfiguration = .ephemeral,
        onProgress: @escaping @Sendable (Double) -> Void = { _ in }
    ) async throws -> LipReadingInstalledFiles {
        try Task.checkCancellation()
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let stagingDirectory = directory.appendingPathComponent(".staging-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: stagingDirectory, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: stagingDirectory) }

        let tokensStage = stagingDirectory.appendingPathComponent(LipReadingModelManifest.tokensFileName)
        let modelStage = stagingDirectory.appendingPathComponent(LipReadingModelManifest.modelFileName)
        let runtimeArchiveStage = stagingDirectory.appendingPathComponent("onnxruntime.tgz")
        let runtimeLibraryStage = stagingDirectory.appendingPathComponent(
            LipReadingModelManifest.runtimeLibraryFileName
        )

        onProgress(0)
        try await downloadAndVerify(
            from: manifest.tokensURL,
            fallback: manifest.fallbackModelBaseURL.map { URLRequest(url: $0.appendingPathComponent(tokensStage.lastPathComponent)) },
            to: tokensStage,
            expectedSHA256: manifest.tokensSHA256,
            fileLabel: LipReadingModelManifest.tokensFileName,
            sessionConfiguration: sessionConfiguration
        ) { fraction in
            onProgress(fraction * 0.02)
        }

        try await downloadAndVerify(
            from: manifest.modelURL,
            fallback: manifest.fallbackModelBaseURL.map { URLRequest(url: $0.appendingPathComponent(modelStage.lastPathComponent)) },
            to: modelStage,
            expectedSHA256: manifest.modelSHA256,
            fileLabel: LipReadingModelManifest.modelFileName,
            sessionConfiguration: sessionConfiguration
        ) { fraction in
            onProgress(0.02 + fraction * 0.86)
        }

        try await downloadAndVerify(
            from: manifest.runtimeArchiveURL,
            fallback: manifest.fallbackRuntimeRequest,
            to: runtimeArchiveStage,
            expectedSHA256: manifest.runtimeArchiveSHA256,
            fileLabel: "onnxruntime.tgz",
            sessionConfiguration: sessionConfiguration
        ) { fraction in
            onProgress(0.88 + fraction * 0.10)
        }

        try Task.checkCancellation()
        try extractMember(
            manifest.runtimeArchiveMember,
            fromArchive: runtimeArchiveStage,
            to: runtimeLibraryStage
        )

        let finalModelURL = directory.appendingPathComponent(LipReadingModelManifest.modelFileName)
        let finalTokensURL = directory.appendingPathComponent(LipReadingModelManifest.tokensFileName)
        let finalRuntimeURL = directory.appendingPathComponent(LipReadingModelManifest.runtimeLibraryFileName)

        try replaceFile(at: finalTokensURL, with: tokensStage)
        try replaceFile(at: finalModelURL, with: modelStage)
        try replaceFile(at: finalRuntimeURL, with: runtimeLibraryStage)
        onProgress(1)

        return LipReadingInstalledFiles(
            directory: directory,
            modelURL: finalModelURL,
            tokensURL: finalTokensURL,
            runtimeLibraryURL: finalRuntimeURL
        )
    }

    private static func isRegularNonSymlinkFile(_ url: URL) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]) else {
            return false
        }
        return values.isRegularFile == true && values.isSymbolicLink != true
    }

    private static func replaceFile(at destination: URL, with source: URL) throws {
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: destination.path) {
            _ = try fileManager.replaceItemAt(destination, withItemAt: source)
        } else {
            try fileManager.moveItem(at: source, to: destination)
        }
    }

    private static func extractMember(_ member: String, fromArchive archiveURL: URL, to destinationURL: URL) throws {
        let fileManager = FileManager.default
        fileManager.createFile(atPath: destinationURL.path, contents: nil)
        let outputHandle = try FileHandle(forWritingTo: destinationURL)
        let errorPipe = Pipe()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        // Stream only the exact expected archive member to avoid extracting symlinks or arbitrary paths.
        process.arguments = ["-xOzf", archiveURL.path, member]
        process.standardOutput = outputHandle
        process.standardError = errorPipe
        do {
            try process.run()
            process.waitUntilExit()
            try outputHandle.close()
        } catch {
            try? outputHandle.close()
            throw LipReadingDownloadError.extractionFailed(error.localizedDescription)
        }
        guard process.terminationStatus == 0 else {
            let errorData = errorPipe.fileHandleForReading.readDataToEndOfFile()
            let message = String(decoding: errorData, as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            throw LipReadingDownloadError.extractionFailed(
                message.isEmpty ? "Failed to extract \(member)." : message
            )
        }
        let size = (try? destinationURL.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard size > 0 else {
            throw LipReadingDownloadError.extractionFailed("Extracted runtime library is empty.")
        }
    }

    private static func downloadAndVerify(
        from sourceURL: URL,
        fallback: URLRequest?,
        to destinationURL: URL,
        expectedSHA256: String,
        fileLabel: String,
        sessionConfiguration: URLSessionConfiguration,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        func attempt(_ request: URLRequest) async throws {
            try Task.checkCancellation()
            try await downloadFile(
                from: request,
                to: destinationURL,
                sessionConfiguration: sessionConfiguration,
                onProgress: onProgress
            )
            try Task.checkCancellation()
            let actual = try sha256Hex(of: destinationURL)
            guard actual.caseInsensitiveCompare(expectedSHA256) == .orderedSame else {
                try? FileManager.default.removeItem(at: destinationURL)
                throw LipReadingDownloadError.checksumMismatch(file: fileLabel)
            }
        }

        do {
            try await attempt(URLRequest(url: sourceURL))
        } catch {
            guard let fallback else { throw error }
            switch error {
            case is URLError, LipReadingDownloadError.httpError, LipReadingDownloadError.checksumMismatch:
                try await attempt(fallback)
            default:
                throw error
            }
        }
    }

    private static func downloadFile(
        from request: URLRequest,
        to destinationURL: URL,
        sessionConfiguration: URLSessionConfiguration,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        let delegate = DownloadDelegate(destinationURL: destinationURL, onProgress: onProgress)
        let session = URLSession(configuration: sessionConfiguration, delegate: delegate, delegateQueue: nil)
        let task = session.downloadTask(with: request)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                delegate.start(continuation: continuation)
                task.resume()
            }
        } onCancel: {
            task.cancel()
            session.invalidateAndCancel()
        }
    }
}

private final class DownloadDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let destinationURL: URL
    private let onProgress: @Sendable (Double) -> Void
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Error>?
    private var finished = false

    init(destinationURL: URL, onProgress: @escaping @Sendable (Double) -> Void) {
        self.destinationURL = destinationURL
        self.onProgress = onProgress
    }

    func start(continuation: CheckedContinuation<Void, Error>) {
        lock.withLock {
            self.continuation = continuation
        }
    }

    func urlSession(
        _: URLSession,
        downloadTask _: URLSessionDownloadTask,
        didWriteData _: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let progress = min(1, max(0, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)))
        onProgress(progress)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        defer { session.finishTasksAndInvalidate() }
        if let httpResponse = downloadTask.response as? HTTPURLResponse,
           !(200...299).contains(httpResponse.statusCode) {
            finish(with: .failure(LipReadingDownloadError.httpError(httpResponse.statusCode)))
            return
        }
        do {
            let fileManager = FileManager.default
            if fileManager.fileExists(atPath: destinationURL.path) {
                try fileManager.removeItem(at: destinationURL)
            }
            try fileManager.moveItem(at: location, to: destinationURL)
            onProgress(1)
            finish(with: .success(()))
        } catch {
            finish(with: .failure(error))
        }
    }

    func urlSession(_ session: URLSession, task _: URLSessionTask, didCompleteWithError error: Error?) {
        defer { session.finishTasksAndInvalidate() }
        guard let error else { return }
        if (error as NSError).code == NSURLErrorCancelled {
            finish(with: .failure(LipReadingDownloadError.cancelled))
        } else {
            finish(with: .failure(error))
        }
    }

    private func finish(with result: Result<Void, Error>) {
        let activeContinuation: CheckedContinuation<Void, Error>? = lock.withLock {
            guard !finished else { return nil }
            finished = true
            let current = continuation
            continuation = nil
            return current
        }
        activeContinuation?.resume(with: result)
    }
}
