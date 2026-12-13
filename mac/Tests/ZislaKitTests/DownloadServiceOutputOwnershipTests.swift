import Foundation
import Testing
@testable import ZislaCore
@testable import ZislaKit

struct DownloadServiceOutputOwnershipTests {
    @Test
    func nativeMuxerRejectsAnExistingOutputWithoutChangingIt() async throws {
        let fixture = try OutputOwnershipFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        try Data("existing".utf8).write(to: fixture.destination)

        await #expect(throws: NativeMediaMuxerError.outputAlreadyExists) {
            try await NativeMediaMuxer().mux(
                videoURL: fixture.directory.appendingPathComponent("missing-video.mp4"),
                audioURL: fixture.directory.appendingPathComponent("missing-audio.m4a"),
                outputURL: fixture.destination
            )
        }

        #expect(try String(contentsOf: fixture.destination, encoding: .utf8) == "existing")
    }

    @Test(arguments: [false, true])
    func successfulMuxPreservesExistingFilesAndInstallsItsResult(existingOutput: Bool) async throws {
        let fixture = try OutputOwnershipFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        if existingOutput {
            try Data("existing".utf8).write(to: fixture.destination)
        }
        let service = fixture.service(muxer: OutputOwnershipMuxer())

        let result = try await service.download(fixture.request)

        let expectedName = existingOutput ? "Ownership (1).mp4" : "Ownership.mp4"
        #expect(result.fileURL.lastPathComponent == expectedName)
        #expect(try String(contentsOf: result.fileURL, encoding: .utf8) == "video|audio")
        if existingOutput {
            #expect(try String(contentsOf: fixture.destination, encoding: .utf8) == "existing")
        }
        try fixture.expectTaskDirectoryIsEmpty()
    }

    @Test(arguments: OutputOwnershipConflict.allCases)
    private func anOutputCreatedDuringMuxIsPreservedAndTheTaskCanRetry(conflict: OutputOwnershipConflict) async throws {
        let fixture = try OutputOwnershipFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let external = fixture.directory.appendingPathComponent("external.txt")
        try Data("external".utf8).write(to: external)
        let muxer = OutputOwnershipMuxer(conflict: (conflict, fixture.destination, external))
        let service = fixture.service(muxer: muxer)
        let taskID = UUID()

        do {
            _ = try await service.download(fixture.request, taskID: taskID)
            Issue.record("A competing output must prevent installation")
        } catch {
            switch error as? DownloadServiceError {
            case .cannotPrepareDirectory:
                break
            default:
                Issue.record("An installation conflict must report a directory error: \(error)")
            }
        }

        switch conflict {
        case .file:
            #expect((try? String(contentsOf: fixture.destination, encoding: .utf8)) == "external")
        case .directory:
            #expect((try? String(contentsOf: fixture.destination.appendingPathComponent("child.txt"), encoding: .utf8)) == "external")
        case .symbolicLink:
            #expect((try? FileManager.default.destinationOfSymbolicLink(atPath: fixture.destination.path)) == external.path)
        }
        #expect(try String(contentsOf: external, encoding: .utf8) == "external")
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.output.path) == ["Ownership.mp4"])
        try fixture.expectTaskDirectoryIsEmpty()

        let result = try await service.download(fixture.request, taskID: taskID)

        #expect(result.fileURL.lastPathComponent == "Ownership (1).mp4")
        #expect(try String(contentsOf: result.fileURL, encoding: .utf8) == "video|audio")
        try fixture.expectTaskDirectoryIsEmpty()
    }

    @Test(arguments: [false, true])
    func retrySkipsDanglingOutputLinks(numbered: Bool) async throws {
        let fixture = try OutputOwnershipFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        if numbered {
            try Data("existing".utf8).write(to: fixture.destination)
        }
        let link = numbered ? fixture.output.appendingPathComponent("Ownership (1).mp4") : fixture.destination
        let missing = fixture.directory.appendingPathComponent("missing.mp4")
        let muxer = OutputOwnershipMuxer(conflict: (.symbolicLink, link, missing))
        let service = fixture.service(muxer: muxer)
        let taskID = UUID()

        do {
            _ = try await service.download(fixture.request, taskID: taskID)
            Issue.record("A dangling link created during muxing must prevent installation")
        } catch DownloadServiceError.cannotPrepareDirectory {
            try fixture.expectTaskDirectoryIsEmpty()
        }

        let result = try await service.download(fixture.request, taskID: taskID)

        #expect(result.fileURL.lastPathComponent == (numbered ? "Ownership (2).mp4" : "Ownership (1).mp4"))
        #expect(try String(contentsOf: result.fileURL, encoding: .utf8) == "video|audio")
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link.path) == missing.path)
        #expect(!FileManager.default.fileExists(atPath: missing.path))
        if numbered {
            #expect(try String(contentsOf: fixture.destination, encoding: .utf8) == "existing")
        }
        try fixture.expectTaskDirectoryIsEmpty()
    }

    @Test(arguments: [false, true], [false, true])
    func failedMuxRemovesPartialOutputAndPreservesCompetingFiles(cancelled: Bool, competingOutput: Bool) async throws {
        let fixture = try OutputOwnershipFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        try Data("existing".utf8).write(to: fixture.destination)
        let competing = fixture.output.appendingPathComponent("Ownership (1).mp4")
        let muxer = OutputOwnershipMuxer(
            conflict: competingOutput ? (.file, competing, fixture.destination) : nil,
            fails: true,
            throwsCancellation: cancelled
        )
        let service = fixture.service(muxer: muxer)

        let result = await Task { try await service.download(fixture.request) }.result

        switch result {
        case .success:
            Issue.record("A failed mux must not return an installed file")
        case let .failure(error):
            if cancelled {
                #expect(error is CancellationError)
            } else {
                guard case .processFailed = error as? DownloadServiceError else {
                    Issue.record("A mux failure must preserve the service error contract: \(error)")
                    return
                }
            }
        }
        let expectedNames = competingOutput ? ["Ownership (1).mp4", "Ownership.mp4"] : ["Ownership.mp4"]
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.output.path).sorted() == expectedNames)
        #expect(try String(contentsOf: fixture.destination, encoding: .utf8) == "existing")
        if competingOutput {
            #expect((try? String(contentsOf: competing, encoding: .utf8)) == "external")
        }
        try fixture.expectTaskDirectoryIsEmpty()
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    func cancellationKeepsPartialMuxOutputOutOfTheUserDirectory(explicitCancellation: Bool) async throws {
        let fixture = try OutputOwnershipFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let muxer = OutputOwnershipMuxer(pauses: true)
        let service = fixture.service(muxer: muxer)
        let taskID = UUID()
        let task = Task { try await service.download(fixture.request, taskID: taskID) }
        await muxer.waitUntilPaused()

        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.output.path).isEmpty,
                "A partial mux must remain private until the download finishes")
        try Data("external".utf8).write(to: fixture.destination)
        if explicitCancellation {
            await service.cancel(taskID: taskID)
        } else {
            task.cancel()
        }
        await muxer.release()
        await #expect(throws: CancellationError.self) { try await task.value }

        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.output.path) == ["Ownership.mp4"])
        #expect((try? String(contentsOf: fixture.destination, encoding: .utf8)) == "external")
        try fixture.expectTaskDirectoryIsEmpty()
    }
}

private struct OutputOwnershipFixture {
    let directory: URL
    let output: URL
    let tasks: URL
    let destination: URL
    let request: DownloadRequest

    init() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("DownloadOutputOwnershipTests-\(UUID().uuidString)", isDirectory: true)
        output = directory.appendingPathComponent("Output", isDirectory: true)
        tasks = directory.appendingPathComponent("Tasks", isDirectory: true)
        destination = output.appendingPathComponent("Ownership.mp4")
        request = try DownloadRequest(
            urlString: "https://www.bilibili.com/video/BV1d2N16KEh6",
            mode: .video,
            outputDirectory: output
        )
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    }

    func service(muxer: OutputOwnershipMuxer) -> DownloadService {
        DownloadService(
            temporaryRootDirectory: tasks,
            mediaMuxer: muxer,
            bilibiliDownloader: OutputOwnershipDownloader(),
            browserCookieSourceProvider: { [] }
        )
    }

    func expectTaskDirectoryIsEmpty() throws {
        #expect(try FileManager.default.contentsOfDirectory(atPath: tasks.path).isEmpty,
                "The service must remove all component and partial mux files for its completed task")
    }
}

private enum OutputOwnershipConflict: CaseIterable, Sendable {
    case file
    case directory
    case symbolicLink
}

private enum OutputOwnershipTestError: Error {
    case muxFailed
}

private struct OutputOwnershipDownloader: BilibiliDownloading {
    func downloadComponents(from urlString: String, to directory: URL) async throws -> [DownloadedMediaComponent] {
        try [DownloadedMediaKind.video, .audio].map { kind in
            let filename = kind == .video ? "Ownership.mp4" : "Ownership.audio.mp4"
            let fileURL = directory.appendingPathComponent(filename)
            try Data(kind.rawValue.utf8).write(to: fileURL)
            return DownloadedMediaComponent(fileURL: fileURL, formatID: kind.rawValue, kind: kind)
        }
    }
}

private actor OutputOwnershipMuxer: MediaMuxing {
    private var conflict: (OutputOwnershipConflict, URL, URL)?
    private let fails: Bool
    private let throwsCancellation: Bool
    private let pauses: Bool
    private var paused: CheckedContinuation<Void, Never>?
    private var observers: [CheckedContinuation<Void, Never>] = []

    init(
        conflict: (OutputOwnershipConflict, URL, URL)? = nil,
        fails: Bool = false,
        throwsCancellation: Bool = false,
        pauses: Bool = false
    ) {
        self.conflict = conflict
        self.fails = fails
        self.throwsCancellation = throwsCancellation
        self.pauses = pauses
    }

    func mux(videoURL: URL, audioURL: URL, outputURL: URL) async throws {
        if let (kind, destination, external) = conflict {
            conflict = nil
            switch kind {
            case .file:
                try Data("external".utf8).write(to: destination)
            case .directory:
                try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: false)
                try Data("external".utf8).write(to: destination.appendingPathComponent("child.txt"))
            case .symbolicLink:
                try FileManager.default.createSymbolicLink(at: destination, withDestinationURL: external)
            }
        }
        guard !FileManager.default.fileExists(atPath: outputURL.path) else {
            throw NativeMediaMuxerError.outputAlreadyExists
        }
        try Data("partial".utf8).write(to: outputURL)
        if pauses {
            await withCheckedContinuation { continuation in
                paused = continuation
                observers.forEach { $0.resume() }
                observers.removeAll()
            }
        }
        if throwsCancellation { throw CancellationError() }
        if fails { throw OutputOwnershipTestError.muxFailed }
        try Task.checkCancellation()
        let video = try String(contentsOf: videoURL, encoding: .utf8)
        let audio = try String(contentsOf: audioURL, encoding: .utf8)
        try Data("\(video)|\(audio)".utf8).write(to: outputURL)
    }

    func waitUntilPaused() async {
        guard paused == nil else { return }
        await withCheckedContinuation { observers.append($0) }
    }

    func release() {
        paused?.resume()
        paused = nil
    }
}
