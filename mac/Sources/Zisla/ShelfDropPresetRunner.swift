import Darwin
import Foundation
import ZislaCore
import ZislaKit

extension ShelfDropPreset.Destination {
    init(directory: URL) throws {
        let scoped = directory.startAccessingSecurityScopedResource()
        defer { if scoped { directory.stopAccessingSecurityScopedResource() } }
        let bookmark = try Self.makeBookmark(for: directory)
        self.init(bookmark: bookmark, displayPath: directory.path)
    }

    static func makeBookmark(
        for url: URL,
        scopedBookmark: (URL) throws -> Data = {
            try $0.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
        }
    ) throws -> Data {
        do {
            return try scopedBookmark(url)
        } catch {
            // Ad-hoc binaries and headless runners can fail to fetch an app-scope key from scopedbookmarksagent.
            return try url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
        }
    }

    func resolve(
        presetName: String,
        resolveScoped: (Data, inout Bool) throws -> URL = { bookmark, stale in
            try URL(resolvingBookmarkData: bookmark, options: [.withSecurityScope, .withoutUI],
                    relativeTo: nil, bookmarkDataIsStale: &stale)
        }
    ) throws -> URL {
        var stale = false
        let directory: URL?
        if let scopedDirectory = try? resolveScoped(bookmark, &stale) {
            directory = scopedDirectory
        } else {
            directory = try? URL(resolvingBookmarkData: bookmark, options: .withoutUI,
                                 relativeTo: nil, bookmarkDataIsStale: &stale)
        }
        guard let directory, directory.isFileURL, !stale else {
            throw CocoaError(.fileReadNoPermission, userInfo: [
                NSLocalizedDescriptionKey: AppLocalization.text("请重新为“%@”选择目标文件夹", presetName),
            ])
        }
        return directory
    }
}

extension ShelfDropPreset {
    var imageFormat: ImageOutputFormat? {
        guard let imageFormatIdentifier,
              let format = ImageOutputFormat(rawValue: imageFormatIdentifier),
              ImageOutputFormat.conversionFormats.contains(format) else { return nil }
        return format
    }

    var audioFormat: AudioExportFormat? {
        audioFormatIdentifier.flatMap(AudioExportFormat.init(rawValue:))
    }
}

struct ShelfDropPresetRunner: Sendable {
    enum Input: Sendable {
        case file(URL)
        case image(Data)
    }

    struct Report: Sendable {
        var saved = 0
        var failures: [String]
        var cancelled = false
        var changedOriginals: [URL] = []

        func message(presetName: String, changesOriginals: Bool = false) -> String {
            if cancelled {
                return saved == 0 ? AppLocalization.text("已取消操作")
                    : AppLocalization.text(changesOriginals ? "%@：已取消，已处理 %ld 个文件" : "%@：已取消，已保存 %ld 个文件", presetName, saved)
            }
            if let failure = failures.first {
                return AppLocalization.text(changesOriginals ? "%@：已处理 %ld 个文件，%ld 项失败。%@" : "%@：已保存 %ld 个文件，%ld 项失败。%@",
                                            presetName, saved, failures.count, failure)
            }
            return AppLocalization.text(changesOriginals ? "%@：已处理 %ld 个文件" : "%@：已保存 %ld 个文件", presetName, saved)
        }
    }

    let imageService: ImageProcessingService
    private let audioService = AudioProcessingService()
    var trash: @Sendable (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }
    var archive: @Sendable ([URL], URL) async throws -> Void = { urls, output in
        if let error = await AppModel.zipArchiveError(sources: urls, destination: output) {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSLocalizedDescriptionKey: error])
        }
    }

    func run(_ preset: ShelfDropPreset, inputs: [Input], failures: [String]) async throws -> Report {
        var report = Report(failures: failures)
        guard !inputs.isEmpty else {
            if report.failures.isEmpty { throw ShelfContextActionError.unsupportedSelection }
            return report
        }
        let directory: URL
        if preset.action.requiresDestination {
            guard let destination = preset.destination else { throw ShelfContextActionError.unsupportedSelection }
            directory = try destination.resolve(presetName: preset.name)
        } else {
            directory = FileManager.default.temporaryDirectory
        }
        let scoped = directory.startAccessingSecurityScopedResource()
        defer { if scoped { directory.stopAccessingSecurityScopedResource() } }
        let manager = FileManager.default
        guard try directory.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true,
              manager.isWritableFile(atPath: directory.path) else {
            throw CocoaError(.fileWriteNoPermission, userInfo: [NSFilePathErrorKey: directory.path])
        }
        try Task.checkCancellation()
        let staging = directory.appendingPathComponent(".zisla-shelf-\(UUID().uuidString)", isDirectory: true)
        try manager.createDirectory(at: staging, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? manager.removeItem(at: staging) }
        var accessed: [URL] = []
        defer { accessed.forEach { $0.stopAccessingSecurityScopedResource() } }
        var seen = Set<URL>()
        var sources: [URL] = []
        do {
            for (index, item) in inputs.enumerated() {
                try Task.checkCancellation()
                do {
                    switch item {
                    case let .file(url):
                        guard url.isFileURL else { throw ShelfContextActionError.unavailableFile(url.lastPathComponent) }
                        guard seen.insert(url.standardizedFileURL).inserted else { continue }
                        if url.startAccessingSecurityScopedResource() { accessed.append(url) }
                        let kind = try url.resourceValues(forKeys: [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey])
                        guard kind.isSymbolicLink != true, url.lastPathComponent != "/",
                              kind.isRegularFile == true || kind.isDirectory == true
                              && [.copy, .move, .trash, .zip].contains(preset.action),
                              manager.isReadableFile(atPath: url.path) else {
                            throw ShelfContextActionError.unavailableFile(url.lastPathComponent)
                        }
                        if kind.isDirectory == true, preset.action.requiresDestination {
                            var relationship = FileManager.URLRelationship.other
                            try manager.getRelationship(&relationship, ofDirectoryAt: url, toItemAt: directory)
                            guard relationship == .other else {
                                throw CocoaError(.fileWriteInvalidFileName, userInfo: [NSFilePathErrorKey: url.path])
                            }
                        }
                        sources.append(url)
                    case let .image(data):
                        guard !preset.action.changesOriginals else { throw ShelfContextActionError.originalFilesRequired }
                        let ext = try FileShelfStore.imageFormat(for: data)
                        let url = staging.appendingPathComponent("image-\(index + 1).\(ext)")
                        try data.write(to: url)
                        sources.append(url)
                    }
                } catch {
                    report.failures.append(error.localizedDescription)
                }
            }
            guard !sources.isEmpty else { return report }
            switch preset.action {
            case .copy, .move, .trash:
                for source in sources {
                    try Task.checkCancellation()
                    do {
                        let original = source.resolvingSymlinksInPath()
                        switch preset.action {
                        case .move:
                            guard source.deletingLastPathComponent().resolvingSymlinksInPath() != directory.resolvingSymlinksInPath() else {
                                throw CocoaError(.fileWriteInvalidFileName, userInfo: [NSFilePathErrorKey: source.path])
                            }
                            try publish(source, named: source.lastPathComponent, into: directory, moving: true)
                            report.changedOriginals.append(original)
                        case .trash:
                            try trash(source)
                            report.changedOriginals.append(original)
                        default:
                            try copy(source, named: source.lastPathComponent, staging: staging, destination: directory)
                        }
                        report.saved += 1
                    } catch is CancellationError { throw CancellationError() } catch {
                        report.failures.append(error.localizedDescription)
                    }
                }
            case .zip:
                let output = staging.appendingPathComponent("archive.zip")
                try await archive(sources, output)
                let base = sources.count == 1 ? sources[0].lastPathComponent : "Archive"
                let name = await ScreenRecordingStudioModel.fileName(base, extension: "zip")
                try publish(output, named: name, into: directory)
                report.saved = 1
            case .convert, .resize:
                let options: ImageProcessingOptions
                if preset.action == .resize {
                    guard let dimension = preset.imageMaximumDimension, (1...150_000).contains(dimension) else {
                        throw ImageProcessingError.invalidOptions
                    }
                    options = ImageProcessingOptions(formats: [.png], resize: .init(method: .fit, width: dimension, height: dimension))
                } else {
                    guard let format = preset.imageFormat else { throw ImageProcessingError.invalidOptions }
                    options = ImageProcessingOptions(formats: [format])
                }
                let batch = try await imageService.process(sources, options: options)
                defer { try? manager.removeItem(at: batch.directoryURL) }
                report.failures += batch.failures.map { "\($0.inputURL.lastPathComponent): \($0.message)" }
                for item in batch.items {
                    for output in item.outputs {
                        try Task.checkCancellation()
                        do {
                            let name = await ScreenRecordingStudioModel.fileName(item.inputURL.deletingPathExtension().lastPathComponent,
                                                                                 extension: output.format.fileExtension)
                            try copy(output.url, named: name, staging: staging, destination: directory)
                            report.saved += 1
                        } catch is CancellationError { throw CancellationError() } catch {
                            report.failures.append("\(item.inputURL.lastPathComponent): \(error.localizedDescription)")
                        }
                    }
                }
            case .audioConvert:
                guard let format = preset.audioFormat else { throw AudioProcessingError.invalidParameter("选择格式") }
                var options = AudioProcessingOptions()
                options.format = format
                for source in sources {
                    try Task.checkCancellation()
                    do {
                        let output = staging.appendingPathComponent(UUID().uuidString).appendingPathExtension(format.fileExtension)
                        _ = try await audioService.process(.init(operation: .convert, inputURLs: [source], options: options), outputURL: output)
                        let name = await ScreenRecordingStudioModel.fileName(source.deletingPathExtension().lastPathComponent,
                                                                             extension: format.fileExtension)
                        try publish(output, named: name, into: directory)
                        report.saved += 1
                    } catch is CancellationError { throw CancellationError() } catch {
                        report.failures.append("\(source.lastPathComponent): \(error.localizedDescription)")
                    }
                }
            case .lanTransfer:
                throw ShelfContextActionError.unsupportedSelection
            }
        } catch where Task.isCancelled || error is CancellationError {
            report.cancelled = true
        }
        return report
    }

    private func copy(_ source: URL, named name: String, staging: URL, destination: URL) throws {
        let snapshot = staging.appendingPathComponent(UUID().uuidString)
        try FileManager.default.copyItem(at: source, to: snapshot)
        try publish(snapshot, named: name, into: destination)
    }

    private func publish(_ staged: URL, named name: String, into directory: URL, moving: Bool = false) throws {
        let original = name as NSString
        for index in 1...10_000 {
            try Task.checkCancellation()
            let candidate: String
            if index == 1 {
                candidate = name
            } else {
                let suffix = "-\(index)"
                let ext = original.pathExtension
                let ending = ext.isEmpty ? suffix : suffix + "." + ext
                if ending.utf8.count >= 255 {
                    var truncated = name
                    while !truncated.isEmpty, truncated.utf8.count + suffix.utf8.count > 255 {
                        truncated.removeLast()
                    }
                    candidate = truncated + suffix
                } else {
                    var stem = original.deletingPathExtension
                    while !stem.isEmpty, stem.utf8.count + ending.utf8.count > 255 { stem.removeLast() }
                    candidate = stem + ending
                }
            }
            let output = directory.appendingPathComponent(candidate)
            if moving {
                do {
                    try FileManager.default.moveItem(at: staged, to: output)
                    return
                } catch let error as CocoaError where error.code == .fileWriteFileExists {
                    continue
                }
            }
            // Rename on the destination volume so another writer cannot win a check-then-replace race.
            if Darwin.renamex_np(staged.path, output.path, UInt32(RENAME_EXCL)) == 0 { return }
            if errno != EEXIST { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno), userInfo: [NSFilePathErrorKey: output.path]) }
        }
        throw CocoaError(.fileWriteFileExists)
    }
}
