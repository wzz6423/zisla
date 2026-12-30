import CryptoKit
import Foundation

public enum LipReadingLanguage: String, CaseIterable, Sendable {
    case english = "en"
    case mandarin = "zh"

    public init?(locale: Locale) {
        guard let code = locale.language.languageCode?.identifier else { return nil }
        self.init(rawValue: code)
    }

    fileprivate func directory(in root: URL) -> URL {
        self == .english ? root : root.appendingPathComponent(rawValue, isDirectory: true)
    }

    fileprivate var weightsName: String {
        self == .english ? LipReadingModelManifest.modelFileName : "model_avg_cncvs_2_3_cnvsrc.pth"
    }

    fileprivate var vocabularyName: String {
        self == .english ? LipReadingModelManifest.tokensFileName : "char_units.txt"
    }
}

public struct LipReadingModelManifest: Sendable, Equatable {
    public static let modelFileName = "lipread_ctc.int8.onnx"
    public static let tokensFileName = "tokens.json"
    public static let modelSHA256 = "da02d72ee472eb3d7d50f7dd309bfe81973acb4cac8bb770dd86aa97872f195b"
    public static let tokensSHA256 = "97f0f20cfebadaf51f7cdb9e7a26835fa0fbd6a956701434e899a4f9934d979c"
    public static let defaultModelBaseURL = URL(
        string: "https://huggingface.co/wzz6423/zisla-lip-reading/resolve/0b232a7d002c95214bd40d1b684176e6edb425da/"
    )!
    private static let modelScopeBaseURL = URL(
        string: "https://modelscope.cn/models/wzz6423/zisla-lip-reading/resolve/553c48d28dde5980c9dc16f18d8561296fded12c/?view=false"
    )!

    #if arch(arm64)
        public static let runtimeLibraryFileName = "libonnxruntime.1.32.0.dylib"
        private static let runtimeAssetID = "743056151"
        public static let defaultRuntimeArchiveURL = URL(
            string: "https://github.com/microsoft/onnxruntime/releases/download/v1.32.0/onnxruntime-osx-arm64-1.32.0.tgz"
        )!
        public static let defaultRuntimeArchiveSHA256 =
            "8ddca23f532b9d4fbb279ba9b08dab6c0ac94fdc9aec2eb44a1db7049216c043"
        public static let defaultRuntimeArchiveMember =
            "onnxruntime-osx-arm64-1.32.0/lib/libonnxruntime.1.32.0.dylib"
    #else
        // Upstream stopped publishing macOS x86_64 prebuilt archives after v1.23.2.
        public static let runtimeLibraryFileName = "libonnxruntime.1.23.2.dylib"
        private static let runtimeAssetID = "308474652"
        public static let defaultRuntimeArchiveURL = URL(
            string: "https://github.com/microsoft/onnxruntime/releases/download/v1.23.2/onnxruntime-osx-x86_64-1.23.2.tgz"
        )!
        public static let defaultRuntimeArchiveSHA256 =
            "d10359e16347b57d9959f7e80a225a5b4a66ed7d7e007274a15cae86836485a6"
        public static let defaultRuntimeArchiveMember =
            "onnxruntime-osx-x86_64-1.23.2/lib/libonnxruntime.1.23.2.dylib"
    #endif

    public let language: LipReadingLanguage
    public let modelURL: URL
    public let modelSHA256: String
    public let tokensURL: URL
    public let tokensSHA256: String
    public let fallbackModelBaseURL: URL?
    private static let mandarinVocabularyPath = "liu12366262626/CNVSRC2025/e5c4454016ba4eef9e586e77dd58e8981bb5c3e1/VSR/datamodule/char_units.txt"
    fileprivate var fallbackVocabularyRequest: URLRequest? {
        guard let fallbackModelBaseURL else { return nil }
        if language == .mandarin {
            let path = Self.mandarinVocabularyPath.replacingOccurrences(of: "CNVSRC2025/", with: "CNVSRC2025@")
            return URLRequest(url: URL(string: "https://cdn.jsdelivr.net/gh/\(path)")!)
        }
        return URLRequest(url: fallbackModelBaseURL.appendingPathComponent(Self.tokensFileName))
    }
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
        language: LipReadingLanguage = .english,
        modelURL: URL,
        modelSHA256: String = LipReadingModelManifest.modelSHA256,
        tokensURL: URL,
        tokensSHA256: String = LipReadingModelManifest.tokensSHA256,
        fallbackModelBaseURL: URL? = nil,
        runtimeArchiveURL: URL = LipReadingModelManifest.defaultRuntimeArchiveURL,
        runtimeArchiveSHA256: String = LipReadingModelManifest.defaultRuntimeArchiveSHA256,
        runtimeArchiveMember: String = LipReadingModelManifest.defaultRuntimeArchiveMember
    ) {
        self.language = language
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
        language: LipReadingLanguage = .english,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        regionCode: String? = Locale.current.region?.identifier
    ) -> Self {
        let preferModelScope = regionCode == "CN"
        if language == .mandarin {
            let hf = URL(string: "https://huggingface.co/ReflectionL/CNVSRC2025Baseline/resolve/b16f238d0df860da7e3b9834f959780b1d388f44/")!
            let ms = URL(string: "https://modelscope.cn/models/PaintedVeil/CNVSRC2025Baseline/resolve/89d927c6453bde23e1ec5f56b90b05adbd95d2f2/?view=false")!
            return Self(
                language: language,
                modelURL: (preferModelScope ? ms : hf).appendingPathComponent(language.weightsName),
                modelSHA256: "577cd9558eea111683a406bc25d69c7161cdb79534c2273fc0d0f044c356231c",
                tokensURL: URL(string: "https://raw.githubusercontent.com/\(mandarinVocabularyPath)")!,
                tokensSHA256: "635e12ebb5f7dcd60637a4f3c329cd543f1e0e34aa4a6d62ba87185c3666aae0",
                fallbackModelBaseURL: preferModelScope ? hf : ms
            )
        }
        if let raw = environment["ZISLA_LIP_READING_MODEL_BASE_URL"],
           let candidate = URL(string: raw),
           candidate.scheme?.lowercased() == "https",
           candidate.host?.isEmpty == false {
            return Self(
                modelURL: candidate.appendingPathComponent(modelFileName),
                tokensURL: candidate.appendingPathComponent(tokensFileName)
            )
        }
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
    private static let mandarinGraph = "cnvsrc2025.onnx"

    public static func installedFiles(in root: URL, language: LipReadingLanguage = .english) -> LipReadingInstalledFiles? {
        let directory = language.directory(in: root)
        guard isModelDirectory(directory) else { return nil }
        let weightsURL = directory.appendingPathComponent(language.weightsName)
        let modelURL = language == .mandarin ? directory.appendingPathComponent(mandarinGraph) : weightsURL
        let tokensURL = directory.appendingPathComponent(language.vocabularyName, isDirectory: false)
        let runtimeLibraryURL = directory.appendingPathComponent(
            LipReadingModelManifest.runtimeLibraryFileName,
            isDirectory: false
        )
        guard isRegularNonSymlinkFile(weightsURL),
              language != .mandarin || isRegularNonSymlinkFile(modelURL),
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

    public static func removeInstalledFiles(in root: URL, language: LipReadingLanguage = .english) throws {
        let directory = language.directory(in: root)
        guard isModelDirectory(directory) else { return }
        let fileManager = FileManager.default
        var names = [language.weightsName, language.vocabularyName, LipReadingModelManifest.runtimeLibraryFileName]
        if language == .mandarin { names.append(mandarinGraph) }
        for name in names {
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

    static func sha256HexAsync(of fileURL: URL) async throws -> String {
        let flag = CancellationFlag()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    do {
                        let handle = try FileHandle(forReadingFrom: fileURL)
                        defer { try? handle.close() }
                        var hasher = SHA256()
                        while true {
                            if flag.isCancelled {
                                continuation.resume(throwing: CancellationError())
                                return
                            }
                            let chunk = try handle.read(upToCount: 1_048_576) ?? Data()
                            if chunk.isEmpty { break }
                            hasher.update(data: chunk)
                        }
                        let digest = hasher.finalize().map { String(format: "%02x", $0) }.joined()
                        continuation.resume(returning: digest)
                    } catch {
                        continuation.resume(throwing: error)
                    }
                }
            }
        } onCancel: {
            flag.cancel()
        }
    }

    public static func install(
        into root: URL,
        manifest: LipReadingModelManifest = .resolved(),
        sessionConfiguration: URLSessionConfiguration = .ephemeral,
        allowUpdatedModelChecksum: Bool = false,
        onProgress: @escaping @Sendable (Double) -> Void = { _ in }
    ) async throws -> LipReadingInstalledFiles {
        try Task.checkCancellation()
        let fileManager = FileManager.default
        let language = manifest.language
        let directory = language.directory(in: root)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        guard isModelDirectory(directory) else { throw CocoaError(.fileWriteNoPermission) }
        let stagingDirectory = directory.appendingPathComponent(".staging-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: stagingDirectory, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: stagingDirectory) }

        let tokensStage = stagingDirectory.appendingPathComponent(language.vocabularyName)
        let modelStage = stagingDirectory.appendingPathComponent(language.weightsName)
        let graphStage = stagingDirectory.appendingPathComponent(mandarinGraph)
        if language == .mandarin {
            #if SWIFT_PACKAGE && !SWIFT_MODULE_RESOURCE_BUNDLE_UNAVAILABLE
                let bundle = Bundle.module
            #else
                let bundle = Bundle.main
            #endif
            guard let graph = bundle.url(forResource: mandarinGraph, withExtension: nil) else {
                throw CocoaError(.fileNoSuchFile)
            }
            try fileManager.copyItem(at: graph, to: graphStage)
        }
        let runtimeArchiveStage = stagingDirectory.appendingPathComponent("onnxruntime.tgz")
        let runtimeLibraryStage = stagingDirectory.appendingPathComponent(
            LipReadingModelManifest.runtimeLibraryFileName
        )

        onProgress(0)
        try await downloadAndVerify(
            from: manifest.tokensURL,
            fallback: manifest.fallbackVocabularyRequest,
            to: tokensStage,
            expectedSHA256: allowUpdatedModelChecksum ? nil : manifest.tokensSHA256,
            fileLabel: language.vocabularyName,
            ignoreCache: allowUpdatedModelChecksum,
            validator: allowUpdatedModelChecksum ? { url in
                try validateVocabularyFile(url, language: language)
            } : nil,
            sessionConfiguration: sessionConfiguration
        ) { fraction in
            onProgress(fraction * 0.02)
        }

        try await downloadAndVerify(
            from: manifest.modelURL,
            fallback: manifest.fallbackModelBaseURL.map { URLRequest(url: $0.appendingPathComponent(modelStage.lastPathComponent)) },
            to: modelStage,
            expectedSHA256: allowUpdatedModelChecksum ? nil : manifest.modelSHA256,
            fileLabel: language.weightsName,
            ignoreCache: allowUpdatedModelChecksum,
            validator: allowUpdatedModelChecksum ? { url in
                try validateNonEmptyFile(url, fileLabel: language.weightsName)
            } : nil,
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
            ignoreCache: allowUpdatedModelChecksum,
            validator: nil,
            sessionConfiguration: sessionConfiguration
        ) { fraction in
            onProgress(0.88 + fraction * 0.10)
        }

        try Task.checkCancellation()
        try await extractMemberAsync(
            manifest.runtimeArchiveMember,
            fromArchive: runtimeArchiveStage,
            to: runtimeLibraryStage
        )
        onProgress(0.99)
        try Task.checkCancellation()

        let finalModelURL = directory.appendingPathComponent(language.weightsName)
        let finalTokensURL = directory.appendingPathComponent(language.vocabularyName)
        let finalGraphURL = directory.appendingPathComponent(mandarinGraph)
        let finalRuntimeURL = directory.appendingPathComponent(LipReadingModelManifest.runtimeLibraryFileName)

        try replaceFile(at: finalTokensURL, with: tokensStage)
        try replaceFile(at: finalModelURL, with: modelStage)
        if language == .mandarin { try replaceFile(at: finalGraphURL, with: graphStage) }
        try replaceFile(at: finalRuntimeURL, with: runtimeLibraryStage)
        onProgress(1)

        return LipReadingInstalledFiles(
            directory: directory,
            modelURL: language == .mandarin ? finalGraphURL : finalModelURL,
            tokensURL: finalTokensURL,
            runtimeLibraryURL: finalRuntimeURL
        )
    }

    private static func isModelDirectory(_ url: URL) -> Bool {
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        return values?.isDirectory == true && values?.isSymbolicLink != true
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

    private static func extractMemberAsync(
        _ member: String,
        fromArchive archiveURL: URL,
        to destinationURL: URL
    ) async throws {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try extractMember(member, fromArchive: archiveURL, to: destinationURL)
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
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
        let errorData: Data
        do {
            try process.run()
            // Drain stderr before waiting so large error output cannot fill the pipe and deadlock tar.
            errorData = errorPipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            try outputHandle.close()
        } catch {
            try? outputHandle.close()
            throw LipReadingDownloadError.extractionFailed(error.localizedDescription)
        }
        guard process.terminationStatus == 0 else {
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

    private static func validateNonEmptyFile(_ url: URL, fileLabel: String) throws {
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard size > 0 else {
            throw LipReadingDownloadError.checksumMismatch(file: fileLabel)
        }
    }

    private static func validateVocabularyFile(_ url: URL, language: LipReadingLanguage) throws {
        try validateNonEmptyFile(url, fileLabel: language.vocabularyName)
        let data = try Data(contentsOf: url)
        if language == .english {
            guard (try? JSONSerialization.jsonObject(with: data)) != nil else {
                throw LipReadingDownloadError.checksumMismatch(file: language.vocabularyName)
            }
        } else {
            guard let text = String(data: data, encoding: .utf8),
                  !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw LipReadingDownloadError.checksumMismatch(file: language.vocabularyName)
            }
        }
    }

    private static func downloadAndVerify(
        from sourceURL: URL,
        fallback: URLRequest?,
        to destinationURL: URL,
        expectedSHA256: String?,
        fileLabel: String,
        ignoreCache: Bool,
        validator: ((URL) throws -> Void)?,
        sessionConfiguration: URLSessionConfiguration,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        func attempt(_ rawRequest: URLRequest) async throws {
            var request = rawRequest
            if ignoreCache {
                request.cachePolicy = .reloadIgnoringLocalCacheData
            }
            try Task.checkCancellation()
            try await downloadFile(
                from: request,
                to: destinationURL,
                sessionConfiguration: sessionConfiguration,
                onProgress: onProgress
            )
            try Task.checkCancellation()
            if let expectedSHA256 {
                let actual = try await sha256HexAsync(of: destinationURL)
                guard actual.caseInsensitiveCompare(expectedSHA256) == .orderedSame else {
                    try? FileManager.default.removeItem(at: destinationURL)
                    throw LipReadingDownloadError.checksumMismatch(file: fileLabel)
                }
            } else if let validator {
                do {
                    try validator(destinationURL)
                } catch {
                    try? FileManager.default.removeItem(at: destinationURL)
                    throw error
                }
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

    static func downloadFile(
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
                delegate.start(continuation: continuation, task: task, session: session)
            }
        } onCancel: {
            delegate.cancel()
        }
    }
}

private final class CancellationFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false

    var isCancelled: Bool {
        lock.withLock { cancelled }
    }

    func cancel() {
        lock.withLock { cancelled = true }
    }
}

private final class DownloadDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let destinationURL: URL
    private let onProgress: @Sendable (Double) -> Void
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Error>?
    private var task: URLSessionDownloadTask?
    private var session: URLSession?
    private var pendingResult: Result<Void, Error>?
    private var finished = false
    private var lastReportedProgress: Double = -1

    init(destinationURL: URL, onProgress: @escaping @Sendable (Double) -> Void) {
        self.destinationURL = destinationURL
        self.onProgress = onProgress
    }

    func start(
        continuation: CheckedContinuation<Void, Error>,
        task: URLSessionDownloadTask,
        session: URLSession
    ) {
        let immediateResult: Result<Void, Error>? = lock.withLock {
            if let pendingResult {
                finished = true
                return pendingResult
            }
            if Task.isCancelled {
                finished = true
                return .failure(LipReadingDownloadError.cancelled)
            }
            self.continuation = continuation
            self.task = task
            self.session = session
            return nil
        }
        if let immediateResult {
            session.invalidateAndCancel()
            continuation.resume(with: immediateResult)
            return
        }
        task.resume()
    }

    func cancel() {
        let state: (CheckedContinuation<Void, Error>?, URLSessionDownloadTask?, URLSession?) = lock.withLock {
            guard !finished else { return (nil, nil, nil) }
            if pendingResult == nil {
                pendingResult = .failure(LipReadingDownloadError.cancelled)
            }
            guard let activeContinuation = continuation else {
                return (nil, nil, nil)
            }
            finished = true
            continuation = nil
            let activeTask = task
            task = nil
            let activeSession = session
            session = nil
            return (activeContinuation, activeTask, activeSession)
        }
        state.1?.cancel()
        state.2?.invalidateAndCancel()
        state.0?.resume(with: .failure(LipReadingDownloadError.cancelled))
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
        reportProgress(progress)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        defer { session.finishTasksAndInvalidate() }
        let httpResponse = downloadTask.response as? HTTPURLResponse
        if let httpResponse, !(200...299).contains(httpResponse.statusCode) {
            finish(with: .failure(LipReadingDownloadError.httpError(httpResponse.statusCode)))
            return
        }
        do {
            let fileManager = FileManager.default
            let writtenSize = (try? location.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            let expectedLength = downloadTask.response?.expectedContentLength ?? -1
            let contentEncoding = httpResponse?.value(forHTTPHeaderField: "Content-Encoding")?
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            let enforcesContentLength = contentEncoding == nil || contentEncoding == "" || contentEncoding == "identity"
            guard writtenSize > 0, !enforcesContentLength || expectedLength <= 0 || Int64(writtenSize) == expectedLength else {
                finish(with: .failure(LipReadingDownloadError.checksumMismatch(file: destinationURL.lastPathComponent)))
                return
            }
            if fileManager.fileExists(atPath: destinationURL.path) {
                try fileManager.removeItem(at: destinationURL)
            }
            try fileManager.moveItem(at: location, to: destinationURL)
            reportProgress(1)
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

    private func reportProgress(_ progress: Double) {
        let shouldReport: Bool = lock.withLock {
            guard progress == 1 || progress - lastReportedProgress >= 0.005 else {
                return false
            }
            lastReportedProgress = progress
            return true
        }
        if shouldReport {
            onProgress(progress)
        }
    }

    private func finish(with result: Result<Void, Error>) {
        let activeContinuation: CheckedContinuation<Void, Error>? = lock.withLock {
            guard !finished else { return nil }
            guard let current = continuation else {
                if pendingResult == nil {
                    pendingResult = result
                }
                return nil
            }
            finished = true
            continuation = nil
            task = nil
            session = nil
            return current
        }
        activeContinuation?.resume(with: result)
    }
}
