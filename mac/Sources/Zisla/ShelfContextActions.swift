import AppKit
import Combine
import Foundation
import ImageIO
import UniformTypeIdentifiers
import ZislaCore
import ZislaKit

enum ShelfContextAction: CaseIterable {
    case compressFiles
    case resizeImages
    case convertImages
    case imagesToPDF
    case recognizeToQuickNote
    case editVideo
    case importToStudioLibrary

    var title: String {
        switch self {
        case .compressFiles: "压缩为 ZIP"
        case .resizeImages: "缩放图片"
        case .convertImages: "转换图片格式"
        case .imagesToPDF: "图片转 PDF"
        case .recognizeToQuickNote: "识图并发送到随记"
        case .editVideo: "在录屏工作室中编辑"
        case .importToStudioLibrary: "导入录屏素材库"
        }
    }

    func supports(_ items: [FileShelfItem]) -> Bool {
        !items.isEmpty && items.allSatisfy { item in
            guard item.text == nil else { return false }
            let type = UTType(filenameExtension: item.url.pathExtension)
            switch self {
            case .compressFiles:
                return true
            case .resizeImages, .convertImages:
                return item.screenshotMetadata != nil || ImageProcessingService.supportedExtensions.contains(item.url.pathExtension.lowercased())
            case .imagesToPDF, .recognizeToQuickNote:
                return item.screenshotMetadata != nil || type?.conforms(to: .image) == true
            case .editVideo:
                return item.screenshotMetadata == nil && (type?.conforms(to: .movie) == true || type?.conforms(to: .video) == true)
            case .importToStudioLibrary:
                return item.screenshotMetadata != nil || type?.conforms(to: .image) == true
                    || type?.conforms(to: .movie) == true || type?.conforms(to: .video) == true || type?.conforms(to: .audio) == true
            }
        }
    }
}

enum ShelfContextActionError: LocalizedError, Equatable {
    case unsupportedSelection
    case unavailableFile(String)
    case quickNoteUnavailable
    case studioUnavailable
    case imageToolsUnavailable
    case conflictingArchiveNames(String)
    case noRecognizedText

    var errorDescription: String? {
        switch self {
        case .unsupportedSelection: AppLocalization.text("所选项目不支持此操作")
        case let .unavailableFile(name): AppLocalization.text("文件已失效或无法读取：%@", name)
        case .quickNoteUnavailable: AppLocalization.text("无法写入随记，请检查备忘录权限后重试")
        case .studioUnavailable: AppLocalization.text("录屏工作室当前不可用，请稍后重试")
        case .imageToolsUnavailable: AppLocalization.text("图片工具当前不可用，请稍后重试")
        case let .conflictingArchiveNames(names): AppLocalization.text("无法压缩同名项目：%@", names)
        case .noRecognizedText: AppLocalization.text("未识别到文字")
        }
    }
}

@MainActor
final class ShelfContextActions: ObservableObject {
    enum PresetSource {
        case drop([FileShelfDropItem])
        case selection([FileShelfItem])
    }

    @Published private(set) var isProcessing = false
    @Published private(set) var isCancellable = false
    @Published private(set) var message: String?
    @Published private(set) var generatedItemID: UUID?
    private(set) var task: Task<Void, Never>?
    private var presetDropSession: FileShelfPromiseSession?
    var removeStagingDirectory: @Sendable (URL) throws -> Void = { try FileManager.default.removeItem(at: $0) }
    private let shelf: FileShelfStore
    private let temporaryDirectory: URL

    init(shelf: FileShelfStore, temporaryDirectory: URL = FileManager.default.temporaryDirectory) {
        self.shelf = shelf
        self.temporaryDirectory = temporaryDirectory
    }

    @discardableResult
    func perform(
        _ action: ShelfContextAction,
        items: [FileShelfItem],
        createQuickNote: @escaping @MainActor (String) async -> Bool,
        openStudio: @escaping @MainActor ([URL], Bool) async throws -> Void,
        openImageTools: @escaping @MainActor ([URL], ImageToolOperation) throws -> Void = { _, _ in
            throw ShelfContextActionError.imageToolsUnavailable
        },
        archiveFiles: @escaping @Sendable ([URL], URL) async throws -> Void = { urls, output in
            if let error = await AppModel.zipArchiveError(sources: urls, destination: output) {
                throw CocoaError(.fileWriteUnknown, userInfo: [NSLocalizedDescriptionKey: error])
            }
        },
        convertImages: @escaping @Sendable ([URL], URL) throws -> Void = {
            try PDFProcessingService().convertImagesToPDF($0, to: $1)
        },
        recognizeImage: @escaping @Sendable (CGImage, ScreenshotRecognitionOperation) async throws -> [ScreenshotRecognizedFragment] = {
            try await ScreenshotRecognitionWarmUp.shared.recognize($0, operation: $1)
        }
    ) -> Task<Void, Never>? {
        guard !isProcessing else { return nil }
        guard action.supports(items) else {
            message = ShelfContextActionError.unsupportedSelection.localizedDescription
            return nil
        }
        var seen = Set<UUID>()
        let items = items.filter { seen.insert($0.id).inserted }
        isProcessing = true
        generatedItemID = nil
        isCancellable = true
        message = AppLocalization.text("正在处理…")
        let operation = ScreenshotRecognitionOperation()
        task = Task { [self] in
            defer {
                isProcessing = false
                isCancellable = false
                task = nil
            }
            var staging: URL?
            do {
                try Task.checkCancellation()
                let urls = try Self.fileURLs(items, in: shelf, requiresRegularFile: action != .compressFiles)
                defer { urls.forEach(shelf.endAccessing) }
                switch action {
                case .compressFiles, .imagesToPDF:
                    let directory = temporaryDirectory.appendingPathComponent("zisla-shelf-action-" + UUID().uuidString, isDirectory: true)
                    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false,
                                                            attributes: [.posixPermissions: 0o700])
                    staging = directory
                    let name = action == .imagesToPDF ? "images.pdf"
                        : ScreenRecordingStudioModel.fileName(urls.count == 1 ? urls[0].lastPathComponent : "Archive", extension: "zip")
                    let output = directory.appendingPathComponent(name)
                    let worker = Task.detached(priority: .userInitiated) {
                        try Task.checkCancellation()
                        if action == .compressFiles { try await archiveFiles(urls, output) }
                        else { try convertImages(urls, output) }
                    }
                    try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
                    try Task.checkCancellation()
                    guard shelf.importPromisedFile(at: output, from: directory) == 1 else {
                        throw CocoaError(.fileWriteUnknown, userInfo: [NSLocalizedDescriptionKey: shelf.errorDescription ?? ""])
                    }
                    generatedItemID = shelf.items.last?.id
                    message = AppLocalization.text("已加入 %ld 个项目", 1)
                case .resizeImages, .convertImages:
                    try openImageTools(urls, action == .resizeImages ? .resize : .convert)
                    message = nil
                case .recognizeToQuickNote:
                    let worker = Task.detached(priority: .userInitiated) {
                        var texts: [String] = []
                        for url in urls {
                            try operation.checkCancellation()
                            _ = try RecordingMediaImageStore.dimensions(of: url)
                            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                                  let image = CGImageSourceCreateImageAtIndex(source, 0,
                                                                              [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) else {
                                throw ShelfContextActionError.unavailableFile(url.lastPathComponent)
                            }
                            let fragments = try await recognizeImage(image, operation)
                            try operation.checkCancellation()
                            let text = ScreenshotRecognitionFormatter.plainText(from: fragments)
                                .trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !text.isEmpty else { throw ShelfContextActionError.noRecognizedText }
                            texts.append(text)
                        }
                        return texts.joined(separator: "\n\n")
                    }
                    let text = try await withTaskCancellationHandler { try await worker.value } onCancel: {
                        operation.cancel()
                        worker.cancel()
                    }
                    try Task.checkCancellation()
                    // Notes may commit while an AppleScript request is in flight, so cancellation ends before that boundary.
                    isCancellable = false
                    guard await createQuickNote(text) else { throw ShelfContextActionError.quickNoteUnavailable }
                    message = AppLocalization.text("已创建随记")
                case .editVideo, .importToStudioLibrary:
                    try Task.checkCancellation()
                    try await openStudio(urls, action == .importToStudioLibrary)
                    message = AppLocalization.text(action == .editVideo ? "已发送到录屏工作室" : "素材库导入完成")
                }
            } catch {
                message = error is CancellationError || Task.isCancelled
                    ? AppLocalization.text("已取消操作")
                    : AppLocalization.text("操作失败：%@", error.localizedDescription)
            }
            if let staging {
                try? removeStagingDirectory(staging)
            }
        }
        return task
    }

    @discardableResult
    func performPreset(_ id: ShelfDropPreset.ID, settings: FeatureSettings, from source: PresetSource,
                       runner: ShelfDropPresetRunner, completion: @escaping (String) -> Void) -> Bool {
        guard !isProcessing, let preset = settings.activeShelfDropPresets.first(where: { $0.id == id }) else { return false }
        switch source {
        case let .selection(items):
            guard !items.isEmpty else { return false }
            beginPreset()
            var seen = Set<UUID>()
            var sources: [URL] = []
            var failures: [String] = []
            for item in items where seen.insert(item.id).inserted {
                do {
                    guard item.text == nil else { throw ShelfContextActionError.unsupportedSelection }
                    sources += try Self.fileURLs([item], in: shelf, requiresRegularFile: false)
                } catch {
                    failures.append(error.localizedDescription)
                }
            }
            runPreset(preset, runner: runner, inputs: sources.map(ShelfDropPresetRunner.Input.file), failures: failures,
                      releasing: sources, completion: completion)
        case let .drop(items):
            guard items.contains(where: {
                if case .content(.text) = $0 { return false }
                return true
            }) else { return false }
            do {
                let session = try FileShelfPromiseSession(items: items, temporaryDirectory: temporaryDirectory) { [weak self] result in
                    guard let self else {
                        try? FileManager.default.removeItem(at: result.snapshotDirectory)
                        return
                    }
                    presetDropSession = nil
                    if result.isCancelled {
                        try? removeStagingDirectory(result.snapshotDirectory)
                        finishPreset(AppLocalization.text("已取消操作"), completion: completion)
                        return
                    }
                    var failures = result.failures
                    let inputs = result.items.compactMap { item -> ShelfDropPresetRunner.Input? in
                        switch item {
                        case let .content(.file(url)), let .promisedFile(url):
                            return .file(url)
                        case let .image(data):
                            return .image(data)
                        case .content(.text):
                            failures.append(ShelfContextActionError.unsupportedSelection.localizedDescription)
                            return nil
                        }
                    }
                    runPreset(preset, runner: runner, inputs: inputs, failures: failures,
                              snapshotDirectory: result.snapshotDirectory, completion: completion)
                }
                beginPreset()
                presetDropSession = session
                session.start()
            } catch {
                completion(AppLocalization.text("操作失败：%@", error.localizedDescription))
                return false
            }
        }
        return true
    }

    private func beginPreset() {
        isProcessing = true
        isCancellable = true
        generatedItemID = nil
        message = AppLocalization.text("正在处理…")
    }

    private func runPreset(_ preset: ShelfDropPreset, runner: ShelfDropPresetRunner, inputs: [ShelfDropPresetRunner.Input],
                           failures: [String], releasing urls: [URL] = [], snapshotDirectory: URL? = nil,
                           completion: @escaping (String) -> Void) {
        task = Task { [self] in
            var result: String
            do {
                try Task.checkCancellation()
                let worker = Task.detached(priority: .userInitiated) {
                    try await runner.run(preset, inputs: inputs, failures: failures)
                }
                let report = try await withTaskCancellationHandler { try await worker.value } onCancel: { worker.cancel() }
                result = report.message(presetName: preset.name)
            } catch {
                result = error is CancellationError || Task.isCancelled
                    ? AppLocalization.text("已取消操作") : AppLocalization.text("操作失败：%@", error.localizedDescription)
            }
            urls.forEach(shelf.endAccessing)
            if let snapshotDirectory {
                do { try removeStagingDirectory(snapshotDirectory) } catch {
                    result += " · " + error.localizedDescription
                }
            }
            finishPreset(result, completion: completion)
        }
    }

    private func finishPreset(_ result: String, completion: (String) -> Void) {
        message = result
        isProcessing = false
        isCancellable = false
        task = nil
        completion(result)
    }

    func cancel() {
        guard isCancellable else { return }
        if let presetDropSession { presetDropSession.cancel() }
        else { task?.cancel() }
    }

    static func fileURLs(_ items: [FileShelfItem], in shelf: FileShelfStore, requiresRegularFile: Bool = true) throws -> [URL] {
        var urls: [URL] = []
        do {
            for item in items {
                let url: URL
                if item.screenshotMetadata != nil {
                    url = try shelf.screenshotFileURL(id: item.id)
                    _ = url.startAccessingSecurityScopedResource()
                } else { url = shelf.beginAccessing(item) }
                urls.append(url)
                guard url.isFileURL,
                      FileManager.default.fileExists(atPath: url.path),
                      (!requiresRegularFile || (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true),
                      FileManager.default.isReadableFile(atPath: url.path) else {
                    throw ShelfContextActionError.unavailableFile(item.displayName)
                }
            }
            return urls
        } catch {
            urls.forEach(shelf.endAccessing)
            throw error
        }
    }
}
