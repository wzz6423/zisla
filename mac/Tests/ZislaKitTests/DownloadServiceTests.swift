import AppKit
import Darwin
import Foundation
import Testing
@testable import ZislaCore
@testable import ZislaKit

struct YTDLPResolverTests {
    @Test
    func bundledHelperTakesPriorityOverExternalExecutable() throws {
        let directory = kitTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let bundleURL = directory.appendingPathComponent("Zisla.app", isDirectory: true)
        let helper = bundleURL.appendingPathComponent("Contents/Helpers/yt-dlp")
        let external = directory.appendingPathComponent("external/yt-dlp")
        try writeExecutable("#!/bin/sh\nexit 0\n", to: helper)
        try writeExecutable("#!/bin/sh\nexit 0\n", to: external)

        let tools = try YTDLPResolver(
            bundleURL: bundleURL,
            managedToolsDirectory: directory.appendingPathComponent("ManagedTools", isDirectory: true),
            externalYTDLPCandidates: [external],
            externalFFmpegCandidates: []
        ).resolve()

        #expect(tools.ytDLPURL == helper.resolvingSymlinksInPath().standardizedFileURL)
        #expect(tools.ffmpegURL == nil)
    }

    @Test
    func resolverRejectsWorldWritableExecutableAndUsesFallback() throws {
        let directory = kitTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let bundleURL = directory.appendingPathComponent("Zisla.app", isDirectory: true)
        let unsafeHelper = bundleURL.appendingPathComponent("Contents/Helpers/yt-dlp")
        let fallback = directory.appendingPathComponent("safe/yt-dlp")
        try writeExecutable("#!/bin/sh\nexit 0\n", to: unsafeHelper, permissions: 0o777)
        try writeExecutable("#!/bin/sh\nexit 0\n", to: fallback)

        let tools = try YTDLPResolver(
            bundleURL: bundleURL,
            managedToolsDirectory: directory.appendingPathComponent("ManagedTools", isDirectory: true),
            externalYTDLPCandidates: [unsafeHelper, fallback],
            externalFFmpegCandidates: []
        ).resolve()

        #expect(tools.ytDLPURL == fallback.resolvingSymlinksInPath().standardizedFileURL)
    }

    @Test
    func resolverRejectsSymlinkFromWorldWritableDirectory() throws {
        let directory = kitTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let trustedTarget = directory.appendingPathComponent("trusted/yt-dlp")
        let unsafeDirectory = directory.appendingPathComponent("unsafe-links", isDirectory: true)
        let unsafeLink = unsafeDirectory.appendingPathComponent("yt-dlp")
        let fallback = directory.appendingPathComponent("fallback/yt-dlp")
        try writeExecutable("#!/bin/sh\nexit 0\n", to: trustedTarget)
        try FileManager.default.createDirectory(
            at: unsafeDirectory,
            withIntermediateDirectories: true
        )
        try FileManager.default.setAttributes(
            [.posixPermissions: NSNumber(value: 0o777)],
            ofItemAtPath: unsafeDirectory.path
        )
        try FileManager.default.createSymbolicLink(
            at: unsafeLink,
            withDestinationURL: trustedTarget
        )
        try writeExecutable("#!/bin/sh\nexit 0\n", to: fallback)

        let tools = try YTDLPResolver(
            bundleURL: directory.appendingPathComponent("Empty.app"),
            managedToolsDirectory: directory.appendingPathComponent("ManagedTools", isDirectory: true),
            externalYTDLPCandidates: [unsafeLink, fallback],
            externalFFmpegCandidates: []
        ).resolve()

        #expect(tools.ytDLPURL == fallback.standardizedFileURL)
    }
}

@Suite(.serialized)
struct DownloadServiceTests {
    @Test
    @available(macOS 26.0, *)
    func downloadCapacityQueuesRequestsAndCancellationReleasesTheWaitingSlot() async throws {
        let directory = kitTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let backend = RecordingBilibiliDownloader(pausesFirstDownload: true)
        let service = DownloadService(
            temporaryRootDirectory: directory.appendingPathComponent("Tasks"),
            mediaMuxer: RecordingMediaMuxer(), bilibiliDownloader: backend,
            browserCookieSourceProvider: { [] }, maximumConcurrentOperations: 1
        )
        let request = try DownloadRequest(urlString: "https://www.bilibili.com/video/BV1d2N16KEh6", mode: .video,
                                          outputDirectory: directory.appendingPathComponent("Downloads"))
        let first = Task { try await service.download(request) }
        await backend.waitUntilFirstDownloadStarts()
        let queuedIDs = [UUID(), UUID()]
        let queued = await startQueuedDownloads(request, ids: queuedIDs, service: service)
        #expect(await service.waitingOperationIDs == queuedIDs)
        #expect(await backend.invocationCount == 1)
        await service.cancel(taskID: queuedIDs[0])
        await #expect(throws: CancellationError.self) { try await queued[0].value }
        #expect(await service.waitingOperationIDs == [queuedIDs[1]])
        await backend.releaseFirstDownload()
        _ = try await first.value
        _ = try await queued[1].value
        #expect(await backend.invocationCount == 2)
        #expect(await service.waitingOperationIDs.isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.appendingPathComponent("Tasks").path).isEmpty)
    }

    @Test
    @available(macOS 26.0, *)
    func cancellingAQueuedTaskDoesNotLaunchItsDownload() async throws {
        let directory = kitTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let backend = RecordingBilibiliDownloader(pausesFirstDownload: true)
        let service = DownloadService(temporaryRootDirectory: directory.appendingPathComponent("Tasks"),
                                      mediaMuxer: RecordingMediaMuxer(), bilibiliDownloader: backend,
                                      maximumConcurrentOperations: 1)
        let request = try DownloadRequest(urlString: "https://www.bilibili.com/video/BV1d2N16KEh6", mode: .video,
                                          outputDirectory: directory.appendingPathComponent("Downloads"))
        let first = Task { try await service.download(request) }
        await backend.waitUntilFirstDownloadStarts()
        let queued = await startQueuedDownloads(request, ids: [UUID()], service: service)
        queued[0].cancel()
        await #expect(throws: CancellationError.self) { try await queued[0].value }
        #expect(await service.waitingOperationIDs.isEmpty)
        await backend.releaseFirstDownload()
        _ = try await first.value
        #expect(await backend.invocationCount == 1)
    }

    @Test
    func nativeMuxerRejectsInputWithoutMediaTracks() async throws {
        let directory = kitTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let video = directory.appendingPathComponent("video.mp4")
        let audio = directory.appendingPathComponent("audio.m4a")
        let output = directory.appendingPathComponent("output.mp4")
        try Data().write(to: video)
        try Data().write(to: audio)

        do {
            try await NativeMediaMuxer().mux(
                videoURL: video,
                audioURL: audio,
                outputURL: output
            )
            Issue.record("Inputs without tracks must fail")
        } catch let error as NativeMediaMuxerError {
            #expect(error == .missingVideoTrack)
        }
    }

    @Test
    func nativeMuxerErrorsIdentifyTheMissingTrack() {
        #expect(
            NativeMediaMuxerError.missingVideoTrack.localizedDescription
                .contains("视频轨")
        )
    }

    @Test
    func processEnvironmentRemovesDynamicLoaderAndPythonOverrides() {
        let environment = DownloadProcessEnvironment.sanitized([
            "PATH": "/usr/bin",
            "HOME": "/Users/me",
            "DYLD_INSERT_LIBRARIES": "/tmp/inject.dylib",
            "DYLD_LIBRARY_PATH": "/tmp/lib",
            "PYTHONPATH": "/tmp/python",
            "PYTHONHOME": "/tmp/home",
        ])

        #expect(environment["PATH"] == "/usr/bin")
        #expect(environment["HOME"] == "/Users/me")
        #expect(environment.keys.allSatisfy { !$0.hasPrefix("DYLD_") })
        #expect(environment.keys.allSatisfy { !$0.hasPrefix("PYTHON") })
    }

    @Test(arguments: [0, 256 * 1_024])
    func serviceReturnsExistingFileReportedBySuccessfulProcess(afterDiagnosticBytes: Int) async throws {
        let directory = kitTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let executable = directory.appendingPathComponent("tools/yt-dlp")
        let outputDirectory = directory.appendingPathComponent("Downloads", isDirectory: true)
        let outputFile = outputDirectory.appendingPathComponent("result.mp4")
        let escapedOutputPath = shellSingleQuoted(outputFile.path)
        let jsonPath = outputFile.path.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let script = """
        #!/bin/sh
        /bin/mkdir -p \(shellSingleQuoted(outputDirectory.path))
        /usr/bin/touch \(escapedOutputPath)
        /usr/bin/head -c \(afterDiagnosticBytes) /dev/zero | /usr/bin/tr '\\000' x
        /usr/bin/printf '\\n'
        /usr/bin/printf '%s\\n' '\(YTDLPOutputParser.sentinel){"event":"completed","filepath":"\(jsonPath)"}'
        """
        try writeExecutable(script, to: executable)
        let resolver = YTDLPResolver(
            bundleURL: directory.appendingPathComponent("Empty.app"),
            managedToolsDirectory: directory.appendingPathComponent("ManagedTools", isDirectory: true),
            externalYTDLPCandidates: [executable],
            externalFFmpegCandidates: []
        )
        let service = DownloadService(
            resolver: resolver,
            temporaryRootDirectory: directory.appendingPathComponent("Tasks", isDirectory: true)
        )
        let request = try DownloadRequest(
            urlString: "https://example.com/audio.m4a",
            mode: .audio,
            outputDirectory: outputDirectory
        )

        let result = try await service.download(request, taskID: UUID())

        #expect(result.fileURL == outputFile.standardizedFileURL)
        #expect(FileManager.default.fileExists(atPath: result.fileURL.path))
    }

    @Test
    func formatProbeUsesTheSelectedBrowserCookieSourceAndReportsCapabilities() async throws {
        let directory = kitTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let executable = directory.appendingPathComponent("tools/yt-dlp")
        let ffmpeg = directory.appendingPathComponent("tools/ffmpeg")
        let argumentsFile = directory.appendingPathComponent("probe-arguments.txt")
        let output = #"{"title":"Example","formats":[{"format_id":"137","ext":"mp4","width":1920,"height":1080,"fps":60,"vcodec":"avc1","acodec":"none"},{"format_id":"140","ext":"m4a","vcodec":"none","acodec":"mp4a"}]}"#
        let script = """
        #!/bin/sh
        /usr/bin/printf '%s\\n' "$@" > \(shellSingleQuoted(argumentsFile.path))
        /usr/bin/printf '%s\\n' '\(output)'
        """
        try writeExecutable(script, to: executable)
        try writeExecutable("#!/bin/sh\nexit 0\n", to: ffmpeg)
        let service = DownloadService(
            resolver: YTDLPResolver(
                bundleURL: directory.appendingPathComponent("Empty.app"),
                managedToolsDirectory: directory.appendingPathComponent("ManagedTools", isDirectory: true),
                externalYTDLPCandidates: [executable],
                externalFFmpegCandidates: [ffmpeg]
            ),
            temporaryRootDirectory: directory.appendingPathComponent("Tasks", isDirectory: true),
            browserCookieSourceProvider: { [.safari, .chrome] }
        )

        let result = try await service.probeFormatsAutomatically(
            urlString: "https://v.douyin.com/example/",
            browserCookieSource: .chrome
        )
        let arguments = try String(contentsOf: argumentsFile, encoding: .utf8)
            .split(whereSeparator: \.isNewline)
            .map(String.init)

        #expect(result.canSelectFormats)
        #expect(result.browserCookieSource == .chrome)
        #expect(result.formats.map(\.formatID) == ["137", "140"])
        #expect(arguments.contains("--dump-single-json"))
        #expect(arguments.contains("--skip-download"))
        #expect(arguments.contains("--cookies-from-browser"))
        #expect(arguments.contains("chrome"))
        #expect(arguments.last == "https://v.douyin.com/example/")
    }

    @Test(.timeLimit(.minutes(1)))
    func formatProbesFinishAfterRepeatedImmediateFailures() async throws {
        let directory = kitTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let executable = directory.appendingPathComponent("tools/yt-dlp")
        try writeExecutable("#!/bin/sh\nexit 1\n", to: executable)
        let service = DownloadService(
            resolver: YTDLPResolver(
                bundleURL: directory.appendingPathComponent("Empty.app"),
                managedToolsDirectory: directory.appendingPathComponent("ManagedTools", isDirectory: true),
                externalYTDLPCandidates: [executable],
                externalFFmpegCandidates: []
            ),
            temporaryRootDirectory: directory.appendingPathComponent("Tasks", isDirectory: true),
            browserCookieSourceProvider: { [.safari, .chrome] }
        )

        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<4 {
                group.addTask {
                    for _ in 0..<12 {
                        await #expect(throws: DownloadServiceError.processFailed(exitCode: 1, diagnostic: "")) {
                            try await service.probeFormats(
                                urlString: "https://v.douyin.com/example/",
                                browserCookieSource: .chrome
                            )
                        }
                    }
                }
            }
        }
        #expect(try FileManager.default.contentsOfDirectory(
            atPath: directory.appendingPathComponent("Tasks").path
        ).isEmpty)
    }

    @Test(arguments: [
        "ERROR: Fresh cookies are needed",
        "ERROR: [Errno 1] Operation not permitted: '/Users/me/Library/Cookies/Cookies.binarycookies'",
        "ERROR: [Errno 13] Permission denied: '/Users/me/Library/Cookies/Cookies.binarycookies'",
        "ERROR: [Errno 2] No such file or directory: '/Users/me/Library/Cookies/Cookies.binarycookies'",
    ])
    func automaticFormatProbeSelectsTheFirstBrowserWithUsableCookies(safariFailure: String) async throws {
        let directory = kitTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let executable = directory.appendingPathComponent("tools/yt-dlp")
        let invocations = directory.appendingPathComponent("browser-cookie-probes.txt")
        let output = #"{"title":"Example","formats":[{"format_id":"18","ext":"mp4","width":640,"height":360,"vcodec":"avc1","acodec":"mp4a"}]}"#
        let cookieFailure = "ERROR: [Douyin] Failed to download web detail JSON: HTTP Error 403: Forbidden\nFresh cookies are needed"
        let script = """
        #!/bin/sh
        cookie_source="none"
        previous=""
        for value in "$@"; do
          if [ "$previous" = "--cookies-from-browser" ]; then
            cookie_source="$value"
            break
          fi
          previous="$value"
        done
        /usr/bin/printf '%s\\n' "$cookie_source" >> \(shellSingleQuoted(invocations.path))
        if [ "$cookie_source" = "chrome" ]; then
          /usr/bin/printf '%s\\n' '\(output)'
        elif [ "$cookie_source" = "safari" ]; then
          /usr/bin/printf '%s\\n' \(shellSingleQuoted(safariFailure)) >&2
          exit 1
        else
          /usr/bin/printf '%s\\n' '\(cookieFailure)' >&2
          exit 1
        fi
        """
        try writeExecutable(script, to: executable)
        let service = DownloadService(
            resolver: YTDLPResolver(
                bundleURL: directory.appendingPathComponent("Empty.app"),
                managedToolsDirectory: directory.appendingPathComponent("ManagedTools", isDirectory: true),
                externalYTDLPCandidates: [executable],
                externalFFmpegCandidates: []
            ),
            temporaryRootDirectory: directory.appendingPathComponent("Tasks", isDirectory: true),
            browserCookieSourceProvider: { [.safari, .chrome] }
        )

        let result = try await service.probeFormatsAutomatically(
            urlString: "https://v.douyin.com/example/"
        )
        let sources = try String(contentsOf: invocations, encoding: .utf8)
            .split(whereSeparator: \.isNewline)
            .map(String.init)

        #expect(result.browserCookieSource == .chrome)
        #expect(result.formats.map(\.formatID) == ["18"])
        #expect(sources == ["none", "safari", "chrome"])
        #expect(try FileManager.default.contentsOfDirectory(
            atPath: directory.appendingPathComponent("Tasks").path
        ).isEmpty)
    }

    @Test(arguments: [DownloadMode.video, .audio])
    func automaticDownloadRetriesWithTheDetectedBrowserCookies(mode: DownloadMode) async throws {
        let directory = kitTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let executable = directory.appendingPathComponent("tools/yt-dlp")
        let ffmpeg = directory.appendingPathComponent("tools/ffmpeg")
        let invocations = directory.appendingPathComponent("browser-cookie-downloads.txt")
        let outputDirectory = directory.appendingPathComponent("Downloads", isDirectory: true)
        let outputFile = outputDirectory.appendingPathComponent(mode == .video ? "result.mp4" : "result.m4a")
        let output = #"{"title":"Example","formats":[{"format_id":"18","ext":"mp4","width":640,"height":360,"vcodec":"avc1","acodec":"mp4a"}]}"#
        let jsonPath = outputFile.path.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let cookieFailure = "ERROR: [Douyin] Failed to download web detail JSON: HTTP Error 403: Forbidden\nFresh cookies are needed"
        let safariFailure = "ERROR: [Errno 1] Operation not permitted: '/Users/me/Library/Cookies/Cookies.binarycookies'"
        let script = """
        #!/bin/sh
        cookie_source="none"
        is_probe=0
        previous=""
        for value in "$@"; do
          if [ "$previous" = "--cookies-from-browser" ]; then
            cookie_source="$value"
          fi
          if [ "$value" = "--dump-single-json" ]; then
            is_probe=1
          fi
          previous="$value"
        done
        /usr/bin/printf '%s\\n' "$cookie_source:$is_probe" >> \(shellSingleQuoted(invocations.path))
        if [ "$cookie_source" = "safari" ]; then
          /usr/bin/printf '%s\\n' \(shellSingleQuoted(safariFailure)) >&2
          exit 1
        elif [ "$cookie_source" != "chrome" ]; then
          /usr/bin/printf '%s\\n' '\(cookieFailure)' >&2
          exit 1
        fi
        if [ "$is_probe" = "1" ]; then
          /usr/bin/printf '%s\\n' '\(output)'
          exit 0
        fi
        /bin/mkdir -p \(shellSingleQuoted(outputDirectory.path))
        /usr/bin/touch \(shellSingleQuoted(outputFile.path))
        /usr/bin/printf '%s\\n' '\(YTDLPOutputParser.sentinel){"event":"completed","filepath":"\(jsonPath)"}'
        """
        try writeExecutable(script, to: executable)
        try writeExecutable("#!/bin/sh\nexit 0\n", to: ffmpeg)
        let service = DownloadService(
            resolver: YTDLPResolver(
                bundleURL: directory.appendingPathComponent("Empty.app"),
                managedToolsDirectory: directory.appendingPathComponent("ManagedTools", isDirectory: true),
                externalYTDLPCandidates: [executable],
                externalFFmpegCandidates: [ffmpeg]
            ),
            temporaryRootDirectory: directory.appendingPathComponent("Tasks", isDirectory: true),
            browserCookieSourceProvider: { [.safari, .chrome] }
        )
        let request = try DownloadRequest(
            urlString: "https://v.douyin.com/example/",
            mode: mode,
            outputDirectory: outputDirectory
        )

        let result = try await service.downloadAutomatically(request, taskID: UUID())
        let sources = try String(contentsOf: invocations, encoding: .utf8)
            .split(whereSeparator: \.isNewline)
            .map(String.init)

        #expect(result.fileURL == outputFile.standardizedFileURL)
        #expect(result.browserCookieSource == .chrome)
        #expect(sources == ["none:0", "safari:1", "chrome:1", "chrome:0"])
        #expect(try FileManager.default.contentsOfDirectory(
            atPath: directory.appendingPathComponent("Tasks").path
        ).isEmpty)
    }

    @Test(arguments: [false, true])
    func automaticFormatProbeReportsWhyNoBrowserCookiesAreUsable(permissionDenied: Bool) async throws {
        let directory = kitTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let executable = directory.appendingPathComponent("tools/yt-dlp")
        let invocations = directory.appendingPathComponent("browser-cookie-failures.txt")
        let cookieFailure = "ERROR: [Douyin] Failed to download web detail JSON: HTTP Error 403: Forbidden\nFresh cookies are needed"
        let safariFailure = permissionDenied
            ? "ERROR: [Errno 1] Operation not permitted: '/Users/me/Library/Cookies/Cookies.binarycookies'"
            : "ERROR: Fresh cookies are needed"
        let script = """
        #!/bin/sh
        cookie_source="none"
        previous=""
        for value in "$@"; do
          if [ "$previous" = "--cookies-from-browser" ]; then
            cookie_source="$value"
            break
          fi
          previous="$value"
        done
        /usr/bin/printf '%s\\n' "$cookie_source" >> \(shellSingleQuoted(invocations.path))
        case "$cookie_source" in
          safari) /usr/bin/printf '%s\\n' \(shellSingleQuoted(safariFailure)) >&2 ;;
          chrome) /usr/bin/printf '%s\\n' 'ERROR: Cannot decrypt cookies with the available keychain' >&2 ;;
          firefox) /usr/bin/printf '%s\\n' 'ERROR: could not find firefox cookies database' >&2 ;;
          *) /usr/bin/printf '%s\\n' '\(cookieFailure)' >&2 ;;
        esac
        exit 1
        """
        try writeExecutable(script, to: executable)
        let service = DownloadService(
            resolver: YTDLPResolver(
                bundleURL: directory.appendingPathComponent("Empty.app"),
                managedToolsDirectory: directory.appendingPathComponent("ManagedTools", isDirectory: true),
                externalYTDLPCandidates: [executable],
                externalFFmpegCandidates: []
            ),
            temporaryRootDirectory: directory.appendingPathComponent("Tasks", isDirectory: true),
            browserCookieSourceProvider: { [.safari, .chrome, .firefox] },
            browserCookieDirectoryAccess: { _ in }
        )

        do {
            _ = try await service.probeFormatsAutomatically(
                urlString: "https://v.douyin.com/example/"
            )
            Issue.record("Unavailable browser cookies must report the actionable failure")
        } catch let error as DownloadServiceError {
            if permissionDenied {
                #expect(error == .browserCookieAccessDenied)
            } else {
                #expect(error == .processFailed(
                    exitCode: 1,
                    diagnostic: DownloadFailureDiagnostics.actionableMessage(
                        rawDiagnostic: cookieFailure,
                        urlString: "https://v.douyin.com/example/"
                    )
                ))
            }
        }
        let sources = try String(contentsOf: invocations, encoding: .utf8)
            .split(whereSeparator: \.isNewline)
            .map(String.init)
        #expect(sources == ["none", "safari", "chrome", "firefox"])
        #expect(try FileManager.default.contentsOfDirectory(
            atPath: directory.appendingPathComponent("Tasks").path
        ).isEmpty)
    }

    @Test(arguments: [
        (domain: NSPOSIXErrorDomain, code: EPERM, wrapped: true, denied: true),
        (domain: NSPOSIXErrorDomain, code: EACCES, wrapped: true, denied: true),
        (domain: NSPOSIXErrorDomain, code: ENOENT, wrapped: true, denied: false),
        (domain: NSPOSIXErrorDomain, code: EIO, wrapped: true, denied: false),
        (domain: NSPOSIXErrorDomain, code: EPERM, wrapped: false, denied: true),
        (domain: "UnrelatedErrorDomain", code: EPERM, wrapped: false, denied: false),
    ], [false, true])
    func missingCookieDatabaseDistinguishesDirectoryAccessDenial(
        failure: (domain: String, code: Int32, wrapped: Bool, denied: Bool),
        isDownload: Bool
    ) async throws {
        let directory = kitTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let executable = directory.appendingPathComponent("tools/yt-dlp")
        let diagnostic = "ERROR: could not find chrome cookies database"
        try writeExecutable("#!/bin/sh\n/usr/bin/printf '%s\\n' '\(diagnostic)' >&2\nexit 1\n", to: executable)
        let service = DownloadService(
            resolver: YTDLPResolver(
                bundleURL: directory.appendingPathComponent("Empty.app"),
                managedToolsDirectory: directory.appendingPathComponent("ManagedTools", isDirectory: true),
                externalYTDLPCandidates: [executable],
                externalFFmpegCandidates: []
            ),
            temporaryRootDirectory: directory.appendingPathComponent("Tasks", isDirectory: true),
            browserCookieDirectoryAccess: { url in
                #expect(url.path.hasSuffix("/Library/Application Support/Google/Chrome"))
                let cause = NSError(domain: failure.domain, code: Int(failure.code))
                guard failure.wrapped else { throw cause }
                throw NSError(domain: NSCocoaErrorDomain, code: CocoaError.fileReadNoPermission.rawValue, userInfo: [
                    NSUnderlyingErrorKey: cause,
                ])
            }
        )
        let expected: DownloadServiceError = failure.denied
            ? .browserCookieAccessDenied
            : .processFailed(exitCode: 1, diagnostic: diagnostic)

        await #expect(throws: expected) {
            if isDownload {
                let request = try DownloadRequest(
                    urlString: "https://v.douyin.com/example/",
                    mode: .audio,
                    outputDirectory: directory.appendingPathComponent("Downloads", isDirectory: true),
                    browserCookieSource: .chrome
                )
                _ = try await service.download(request)
            } else {
                _ = try await service.probeFormats(
                    urlString: "https://v.douyin.com/example/",
                    browserCookieSource: .chrome
                )
            }
        }
        #expect(try FileManager.default.contentsOfDirectory(
            atPath: directory.appendingPathComponent("Tasks").path
        ).isEmpty)
    }

    @Test(arguments: [nil, DownloadBrowserCookieSource.chrome])
    func automaticFormatProbeDoesNotScanBrowsersForAnUnrelatedFailure(source: DownloadBrowserCookieSource?) async throws {
        let directory = kitTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let executable = directory.appendingPathComponent("tools/yt-dlp")
        let invocations = directory.appendingPathComponent("unrelated-failures.txt")
        let script = """
        #!/bin/sh
        cookie_source="none"
        previous=""
        for value in "$@"; do
          if [ "$previous" = "--cookies-from-browser" ]; then
            cookie_source="$value"
            break
          fi
          previous="$value"
        done
        /usr/bin/printf '%s\\n' "$cookie_source" >> \(shellSingleQuoted(invocations.path))
        /usr/bin/printf '%s\\n' 'ERROR: Unsupported URL' >&2
        exit 1
        """
        try writeExecutable(script, to: executable)
        let service = DownloadService(
            resolver: YTDLPResolver(
                bundleURL: directory.appendingPathComponent("Empty.app"),
                managedToolsDirectory: directory.appendingPathComponent("ManagedTools", isDirectory: true),
                externalYTDLPCandidates: [executable],
                externalFFmpegCandidates: []
            ),
            temporaryRootDirectory: directory.appendingPathComponent("Tasks", isDirectory: true),
            browserCookieDirectoryAccess: { _ in
                Issue.record("Unrelated failures must not read browser directories")
                throw NSError(domain: NSPOSIXErrorDomain, code: Int(EPERM))
            }
        )

        do {
            _ = try await service.probeFormatsAutomatically(
                urlString: "https://v.douyin.com/example/",
                browserCookieSource: source
            )
            Issue.record("An unrelated failure must not trigger browser cookie detection")
        } catch let error as DownloadServiceError {
            guard case .processFailed = error else {
                Issue.record("Expected a process failure, received \(error)")
                return
            }
        }
        let sources = try String(contentsOf: invocations, encoding: .utf8)
            .split(whereSeparator: \.isNewline)
            .map(String.init)
        #expect(sources == [source?.rawValue ?? "none"])
    }

    @Test
    func selectedFormatFailsWithoutFFmpegInsteadOfSilentlyChangingQuality() async throws {
        let directory = kitTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let executable = directory.appendingPathComponent("tools/yt-dlp")
        try writeExecutable("#!/bin/sh\nexit 0\n", to: executable)
        let selection = try #require(DownloadFormatSelection(formatID: "137", audioFormatID: "140"))
        let service = DownloadService(
            resolver: YTDLPResolver(
                bundleURL: directory.appendingPathComponent("Empty.app"),
                managedToolsDirectory: directory.appendingPathComponent("ManagedTools", isDirectory: true),
                externalYTDLPCandidates: [executable],
                externalFFmpegCandidates: []
            ),
            temporaryRootDirectory: directory.appendingPathComponent("Tasks", isDirectory: true)
        )
        let request = try DownloadRequest(
            urlString: "https://example.com/video",
            mode: .video,
            outputDirectory: directory.appendingPathComponent("Downloads", isDirectory: true),
            formatSelection: selection
        )

        await #expect(throws: DownloadServiceError.formatSelectionRequiresFFmpeg) {
            try await service.download(request, taskID: UUID())
        }
    }

    @Test
    func serviceRunsSeparateDownloadTasksConcurrently() async throws {
        let directory = kitTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let executable = directory.appendingPathComponent("tools/yt-dlp")
        let firstOutputDirectory = directory.appendingPathComponent("Downloads/one", isDirectory: true)
        let secondOutputDirectory = directory.appendingPathComponent("Downloads/two", isDirectory: true)
        let firstOutput = firstOutputDirectory.appendingPathComponent("one.m4a")
        let secondOutput = secondOutputDirectory.appendingPathComponent("two.m4a")
        let firstMarker = directory.appendingPathComponent("one.started")
        let secondMarker = directory.appendingPathComponent("two.started")
        let releaseMarker = directory.appendingPathComponent("release")
        let firstOutputJSON = jsonEscaped(firstOutput.path)
        let secondOutputJSON = jsonEscaped(secondOutput.path)
        let script = """
        #!/bin/sh
        url=""
        for arg in "$@"; do url="$arg"; done
        case "$url" in
        *one*) target=\(shellSingleQuoted(firstOutput.path)); marker=\(shellSingleQuoted(firstMarker.path)); json=\(shellSingleQuoted(firstOutputJSON)) ;;
        *two*) target=\(shellSingleQuoted(secondOutput.path)); marker=\(shellSingleQuoted(secondMarker.path)); json=\(shellSingleQuoted(secondOutputJSON)) ;;
        *) exit 2 ;;
        esac
        /bin/mkdir -p "$(/usr/bin/dirname "$target")"
        /usr/bin/touch "$marker"
        while [ ! -f \(shellSingleQuoted(releaseMarker.path)) ]; do /bin/sleep 0.02; done
        /usr/bin/touch "$target"
        /usr/bin/printf '%s\\n' '\(YTDLPOutputParser.sentinel){"event":"completed","filepath":"'$json'"}'
        """
        try writeExecutable(script, to: executable)

        let service = DownloadService(
            resolver: YTDLPResolver(
                bundleURL: directory.appendingPathComponent("Empty.app"),
                managedToolsDirectory: directory.appendingPathComponent("ManagedTools", isDirectory: true),
                externalYTDLPCandidates: [executable],
                externalFFmpegCandidates: []
            ),
            temporaryRootDirectory: directory.appendingPathComponent("Tasks", isDirectory: true)
        )
        let firstRequest = try DownloadRequest(
            urlString: "https://example.com/one",
            mode: .audio,
            outputDirectory: firstOutputDirectory
        )
        let secondRequest = try DownloadRequest(
            urlString: "https://example.com/two",
            mode: .audio,
            outputDirectory: secondOutputDirectory
        )
        let firstTask = Task { try await service.download(firstRequest, taskID: UUID()) }
        let secondTask = Task { try await service.download(secondRequest, taskID: UUID()) }

        var bothStarted = false
        for _ in 0..<100 {
            if FileManager.default.fileExists(atPath: firstMarker.path),
               FileManager.default.fileExists(atPath: secondMarker.path) {
                bothStarted = true
                break
            }
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(bothStarted)
        try Data().write(to: releaseMarker)

        let firstResult = try await firstTask.value
        let secondResult = try await secondTask.value
        #expect(firstResult.fileURL == firstOutput.standardizedFileURL)
        #expect(secondResult.fileURL == secondOutput.standardizedFileURL)
    }

    @Test
    func serviceNativePackagesSeparateDASHComponents() async throws {
        let directory = kitTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let executable = directory.appendingPathComponent("tools/yt-dlp")
        let taskID = UUID()
        let taskDirectory = directory.appendingPathComponent("Tasks/\(taskID.uuidString)")
        let video = taskDirectory.appendingPathComponent("result [BV].32.mp4")
        let audio = taskDirectory.appendingPathComponent("result [BV].30280.m4a")
        let videoJSON = jsonEscaped(video.path)
        let audioJSON = jsonEscaped(audio.path)
        let script = """
        #!/bin/sh
        /bin/mkdir -p \(shellSingleQuoted(taskDirectory.path))
        /usr/bin/touch \(shellSingleQuoted(video.path)) \(shellSingleQuoted(audio.path))
        /usr/bin/printf '%s\\n' '\(YTDLPOutputParser.sentinel){"event":"component","filepath":"\(videoJSON)","format_id":"32","vcodec":"avc1.64001F","acodec":"none"}'
        /usr/bin/printf '%s\\n' '\(YTDLPOutputParser.sentinel){"event":"component","filepath":"\(audioJSON)","format_id":"30280","vcodec":"none","acodec":"mp4a.40.2"}'
        """
        try writeExecutable(script, to: executable)
        let muxer = RecordingMediaMuxer()
        let service = DownloadService(
            resolver: YTDLPResolver(
                bundleURL: directory.appendingPathComponent("Empty.app"),
                managedToolsDirectory: directory.appendingPathComponent("ManagedTools", isDirectory: true),
                externalYTDLPCandidates: [executable],
                externalFFmpegCandidates: []
            ),
            temporaryRootDirectory: directory.appendingPathComponent("Tasks", isDirectory: true),
            mediaMuxer: muxer
        )
        let outputDirectory = directory.appendingPathComponent("Downloads", isDirectory: true)
        let request = try DownloadRequest(
            urlString: "https://example.com/video.mp4",
            mode: .video,
            outputDirectory: outputDirectory
        )

        let result = try await service.download(request, taskID: taskID)
        let call = await muxer.lastCall

        #expect(call?.videoURL == video.standardizedFileURL)
        #expect(call?.audioURL == audio.standardizedFileURL)
        #expect(result.fileURL == outputDirectory.appendingPathComponent("result [BV].mp4"))
        #expect(FileManager.default.fileExists(atPath: result.fileURL.path))
    }

    @Test
    func bilibiliVideoUsesNativeBackendBeforeLaunchingYTDLP() async throws {
        let directory = kitTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let executable = directory.appendingPathComponent("tools/yt-dlp")
        let invocationMarker = directory.appendingPathComponent("yt-dlp-invoked")
        try writeExecutable(
            "#!/bin/sh\n/usr/bin/touch \(shellSingleQuoted(invocationMarker.path))\nexit 1\n",
            to: executable
        )
        let muxer = RecordingMediaMuxer()
        let backend = RecordingBilibiliDownloader()
        let service = DownloadService(
            resolver: YTDLPResolver(
                bundleURL: directory.appendingPathComponent("Empty.app"),
                managedToolsDirectory: directory.appendingPathComponent("ManagedTools", isDirectory: true),
                externalYTDLPCandidates: [executable],
                externalFFmpegCandidates: []
            ),
            temporaryRootDirectory: directory.appendingPathComponent("Tasks", isDirectory: true),
            mediaMuxer: muxer,
            bilibiliDownloader: backend
        )
        let request = try DownloadRequest(
            urlString: "https://www.bilibili.com/video/BV1d2N16KEh6",
            mode: .video,
            outputDirectory: directory.appendingPathComponent("Downloads", isDirectory: true)
        )

        let result = try await service.download(request, taskID: UUID())

        #expect(await backend.requestedURL == request.urlString)
        #expect(await muxer.lastCall != nil)
        #expect(FileManager.default.fileExists(atPath: result.fileURL.path))
        #expect(!FileManager.default.fileExists(atPath: invocationMarker.path))
    }

    @Test
    func nativeBackendRejectsDuplicateTaskIDWhileDownloadIsRunning() async throws {
        let directory = kitTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let backend = RecordingBilibiliDownloader(pausesFirstDownload: true)
        let service = DownloadService(
            resolver: YTDLPResolver(
                bundleURL: directory.appendingPathComponent("Empty.app"),
                managedToolsDirectory: directory.appendingPathComponent("ManagedTools", isDirectory: true),
                externalYTDLPCandidates: [],
                externalFFmpegCandidates: []
            ),
            temporaryRootDirectory: directory.appendingPathComponent("Tasks", isDirectory: true),
            mediaMuxer: RecordingMediaMuxer(),
            bilibiliDownloader: backend
        )
        let request = try DownloadRequest(
            urlString: "https://www.bilibili.com/video/BV1d2N16KEh6",
            mode: .video,
            outputDirectory: directory.appendingPathComponent("Downloads", isDirectory: true)
        )
        let taskID = UUID()
        let firstTask = Task { try await service.download(request, taskID: taskID) }

        var firstStarted = false
        for _ in 0..<100 {
            if await backend.invocationCount == 1 {
                firstStarted = true
                break
            }
            try await Task.sleep(for: .milliseconds(1))
        }
        #expect(firstStarted)

        do {
            _ = try await service.download(request, taskID: taskID)
            Issue.record("A running native download must reserve its task ID")
        } catch let error as DownloadServiceError {
            #expect(error == .duplicateTask(taskID))
        }

        await backend.releaseFirstDownload()
        _ = try await firstTask.value
        #expect(await backend.invocationCount == 1)
    }

    @Test
    func bilibiliVideoWorksWithoutYTDLPButAudioDoesNotUseVideoFallback() async throws {
        let directory = kitTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let resolver = YTDLPResolver(
            bundleURL: directory.appendingPathComponent("Empty.app"),
            managedToolsDirectory: directory.appendingPathComponent("ManagedTools", isDirectory: true),
            externalYTDLPCandidates: [],
            externalFFmpegCandidates: []
        )
        let videoBackend = RecordingBilibiliDownloader()
        let videoService = DownloadService(
            resolver: resolver,
            temporaryRootDirectory: directory.appendingPathComponent("VideoTasks", isDirectory: true),
            mediaMuxer: RecordingMediaMuxer(),
            bilibiliDownloader: videoBackend
        )
        let videoRequest = try DownloadRequest(
            urlString: "https://www.bilibili.com/video/BV1d2N16KEh6",
            mode: .video,
            outputDirectory: directory.appendingPathComponent("VideoDownloads", isDirectory: true)
        )

        let videoResult = try await videoService.download(videoRequest, taskID: UUID())

        #expect(FileManager.default.fileExists(atPath: videoResult.fileURL.path))
        #expect(await videoBackend.requestedURL == videoRequest.urlString)

        let audioBackend = RecordingBilibiliDownloader()
        let audioService = DownloadService(
            resolver: resolver,
            temporaryRootDirectory: directory.appendingPathComponent("AudioTasks", isDirectory: true),
            mediaMuxer: RecordingMediaMuxer(),
            bilibiliDownloader: audioBackend
        )
        let audioRequest = try DownloadRequest(
            urlString: videoRequest.urlString,
            mode: .audio,
            outputDirectory: directory.appendingPathComponent("AudioDownloads", isDirectory: true)
        )

        do {
            _ = try await audioService.download(audioRequest, taskID: UUID())
            Issue.record("Audio mode must not invoke the video fallback")
        } catch {
            #expect(error is YTDLPResolverError)
        }
        #expect(await audioBackend.requestedURL == nil)
    }

    @Test
    func directBilibiliBackendSelectsAVCVideoAndHighestBandwidthAudio() async throws {
        let directory = kitTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let client = StubBilibiliHTTPClient(directory: directory)
        let backend = BilibiliDirectDownloader(httpClient: client)

        let components = try await backend.downloadComponents(
            from: "https://www.bilibili.com/video/BV1d2N16KEh6",
            to: directory.appendingPathComponent("Task", isDirectory: true)
        )
        let requestedMediaURLs = await client.requestedMediaURLs

        #expect(components.map(\.kind).sorted(by: { $0.rawValue < $1.rawValue }) == [.audio, .video])
        #expect(requestedMediaURLs.contains(URL(string: "https://cdn.example/avc.mp4")!))
        #expect(requestedMediaURLs.contains(URL(string: "https://cdn.example/audio-high.m4a")!))
        #expect(!requestedMediaURLs.contains(URL(string: "https://cdn.example/hevc.mp4")!))
        #expect(components.allSatisfy { FileManager.default.fileExists(atPath: $0.fileURL.path) })
    }

    @Test
    func directBilibiliBackendErrorsExplainTheMissingCapability() {
        #expect(
            BilibiliDirectDownloaderError.missingDASHTracks.localizedDescription
                .contains("DASH")
        )
    }

    @Test
    func explicitCancellationTerminatesTheRunningProcess() async throws {
        let directory = kitTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let executable = directory.appendingPathComponent("tools/yt-dlp")
        try writeExecutable("#!/bin/sh\nexec /bin/sleep 30\n", to: executable)
        let service = DownloadService(
            resolver: YTDLPResolver(
                bundleURL: directory.appendingPathComponent("Empty.app"),
                managedToolsDirectory: directory.appendingPathComponent("ManagedTools", isDirectory: true),
                externalYTDLPCandidates: [executable],
                externalFFmpegCandidates: []
            ),
            temporaryRootDirectory: directory.appendingPathComponent("Tasks", isDirectory: true)
        )
        let request = try DownloadRequest(
            urlString: "https://example.com/video.mp4",
            mode: .video,
            outputDirectory: directory.appendingPathComponent("Downloads", isDirectory: true)
        )
        let taskID = UUID()
        let task = Task { try await service.download(request, taskID: taskID) }
        try await Task.sleep(for: .milliseconds(100))

        await service.cancel(taskID: taskID)

        do {
            _ = try await task.value
            Issue.record("Cancelled download should throw")
        } catch {
            #expect(error is CancellationError)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func formatProbeFinishesAndReleasesSlotWhenDescendantHoldsPipes() async throws {
        let directory = kitTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let executable = directory.appendingPathComponent("tools/yt-dlp")
        let tasksDirectory = directory.appendingPathComponent("Tasks", isDirectory: true)
        let pidFile = directory.appendingPathComponent("probe-sleeper.pid")
        let output = #"{"title":"Example","formats":[{"format_id":"137","ext":"mp4","width":1920,"height":1080,"fps":60,"vcodec":"avc1","acodec":"none"},{"format_id":"140","ext":"m4a","vcodec":"none","acodec":"mp4a"}]}"#
        let script = """
        #!/bin/sh
        /bin/sleep 30 &
        /usr/bin/printf '%s\\n' "$!" > \(shellSingleQuoted(pidFile.path))
        /usr/bin/printf '%s\\n' \(shellSingleQuoted(output))
        """
        try writeExecutable(script, to: executable)
        defer { terminateRecordedProcess(at: pidFile) }
        let watchdog = startDescendantWatchdog(pidFile: pidFile, delay: .seconds(3))
        defer { watchdog.cancel() }

        let service = DownloadService(
            resolver: YTDLPResolver(
                bundleURL: directory.appendingPathComponent("Empty.app"),
                managedToolsDirectory: directory.appendingPathComponent("ManagedTools", isDirectory: true),
                externalYTDLPCandidates: [executable],
                externalFFmpegCandidates: []
            ),
            temporaryRootDirectory: tasksDirectory,
            browserCookieSourceProvider: { [] },
            maximumConcurrentOperations: 1
        )

        let startedAt = ContinuousClock.now
        let first = try await service.probeFormats(urlString: "https://v.douyin.com/example/")
        watchdog.cancel()
        let firstElapsed = ContinuousClock.now - startedAt

        #expect(firstElapsed < .seconds(2))
        #expect(first.title == "Example")
        #expect(first.formats.map(\.formatID) == ["137", "140"])
        let firstPID = try #require(readRecordedPID(at: pidFile))
        #expect(Darwin.kill(firstPID, 0) == 0)
        terminateRecordedProcess(at: pidFile)
        #expect(try FileManager.default.contentsOfDirectory(atPath: tasksDirectory.path).isEmpty)

        // Confirm the concurrency slot was released for a subsequent probe.
        try writeExecutable("#!/bin/sh\n/usr/bin/printf '%s\\n' \(shellSingleQuoted(output))\n", to: executable)
        let secondStartedAt = ContinuousClock.now
        let second = try await service.probeFormats(urlString: "https://v.douyin.com/example/")
        #expect(ContinuousClock.now - secondStartedAt < .seconds(2))
        #expect(second.title == "Example")
        #expect(try FileManager.default.contentsOfDirectory(atPath: tasksDirectory.path).isEmpty)
    }

    @Test(.timeLimit(.minutes(1)))
    func downloadCancellationFinishesAndReleasesSlotWhenDescendantHoldsPipes() async throws {
        let directory = kitTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let executable = directory.appendingPathComponent("tools/yt-dlp")
        let ffmpeg = directory.appendingPathComponent("tools/ffmpeg")
        let tasksDirectory = directory.appendingPathComponent("Tasks", isDirectory: true)
        let outputDirectory = directory.appendingPathComponent("Downloads", isDirectory: true)
        let pidFile = directory.appendingPathComponent("download-sleeper.pid")
        let script = """
        #!/bin/sh
        (trap '' TERM; exec /bin/sleep 30) &
        /usr/bin/printf '%s\\n' "$!" > \(shellSingleQuoted(pidFile.path))
        exec /bin/sleep 30
        """
        try writeExecutable(script, to: executable)
        try writeExecutable("#!/bin/sh\nexit 0\n", to: ffmpeg)
        defer { terminateRecordedProcess(at: pidFile) }

        let service = DownloadService(
            resolver: YTDLPResolver(
                bundleURL: directory.appendingPathComponent("Empty.app"),
                managedToolsDirectory: directory.appendingPathComponent("ManagedTools", isDirectory: true),
                externalYTDLPCandidates: [executable],
                externalFFmpegCandidates: [ffmpeg]
            ),
            temporaryRootDirectory: tasksDirectory,
            browserCookieSourceProvider: { [] },
            maximumConcurrentOperations: 1
        )
        let request = try DownloadRequest(
            urlString: "https://example.com/video.mp4",
            mode: .video,
            outputDirectory: outputDirectory
        )
        let taskID = UUID()
        let task = Task { try await service.download(request, taskID: taskID) }

        let sleeperPID = try await waitForRecordedPID(at: pidFile, timeout: .seconds(2))
        let cancelStartedAt = ContinuousClock.now
        await service.cancel(taskID: taskID)
        let watchdog = startDescendantWatchdog(pidFile: pidFile, delay: .seconds(3))
        defer { watchdog.cancel() }

        do {
            _ = try await task.value
            Issue.record("Cancelled download should throw")
        } catch {
            #expect(error is CancellationError)
        }
        watchdog.cancel()

        #expect(ContinuousClock.now - cancelStartedAt < .seconds(2))
        #expect(Darwin.kill(sleeperPID, 0) == 0)
        #expect(try FileManager.default.contentsOfDirectory(atPath: tasksDirectory.path).isEmpty)

        // Confirm the concurrency slot was released for a subsequent download.
        let outputFile = outputDirectory.appendingPathComponent("result.mp4")
        let payload = "\(YTDLPOutputParser.sentinel){\"event\":\"completed\",\"filepath\":\"\(jsonEscaped(outputFile.path))\"}"
        let followUpScript = """
        #!/bin/sh
        /usr/bin/printf '%s' 'ok' > \(shellSingleQuoted(outputFile.path))
        /usr/bin/printf '%s\\n' \(shellSingleQuoted(payload))
        """
        try writeExecutable(followUpScript, to: executable)
        let followUpStartedAt = ContinuousClock.now
        let followUp = try await service.download(request)
        #expect(ContinuousClock.now - followUpStartedAt < .seconds(2))
        #expect(followUp.fileURL == outputFile.standardizedFileURL)
        #expect(try FileManager.default.contentsOfDirectory(atPath: tasksDirectory.path).isEmpty)
    }

    @Test(.timeLimit(.minutes(1)))
    func downloadFailurePreservesDiagnosticWhenDescendantHoldsPipes() async throws {
        let directory = kitTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let executable = directory.appendingPathComponent("tools/yt-dlp")
        let tasksDirectory = directory.appendingPathComponent("Tasks", isDirectory: true)
        let outputDirectory = directory.appendingPathComponent("Downloads", isDirectory: true)
        let pidFile = directory.appendingPathComponent("failed-download-sleeper.pid")
        let diagnostic = "ERROR: Requested format is not available"
        let script = """
        #!/bin/sh
        /bin/sleep 30 &
        /usr/bin/printf '%s\\n' "$!" > \(shellSingleQuoted(pidFile.path))
        /usr/bin/printf '%s\\n' \(shellSingleQuoted(diagnostic)) >&2
        exit 1
        """
        try writeExecutable(script, to: executable)
        defer { terminateRecordedProcess(at: pidFile) }
        let watchdog = startDescendantWatchdog(pidFile: pidFile, delay: .seconds(3))
        defer { watchdog.cancel() }

        let service = DownloadService(
            resolver: YTDLPResolver(
                bundleURL: directory.appendingPathComponent("Empty.app"),
                managedToolsDirectory: directory.appendingPathComponent("ManagedTools", isDirectory: true),
                externalYTDLPCandidates: [executable],
                externalFFmpegCandidates: []
            ),
            temporaryRootDirectory: tasksDirectory,
            browserCookieSourceProvider: { [] },
            maximumConcurrentOperations: 1
        )
        let request = try DownloadRequest(
            urlString: "https://example.com/video.mp4",
            mode: .video,
            outputDirectory: outputDirectory
        )

        let startedAt = ContinuousClock.now
        await #expect(throws: DownloadServiceError.processFailed(
            exitCode: 1,
            diagnostic: DownloadFailureDiagnostics.actionableMessage(
                rawDiagnostic: diagnostic,
                urlString: request.urlString
            )
        )) {
            try await service.download(request)
        }
        watchdog.cancel()

        #expect(ContinuousClock.now - startedAt < .seconds(2))
        let sleeperPID = try #require(readRecordedPID(at: pidFile))
        #expect(Darwin.kill(sleeperPID, 0) == 0)
        #expect(try FileManager.default.contentsOfDirectory(atPath: tasksDirectory.path).isEmpty)
    }

    @Test(.timeLimit(.minutes(1)))
    func slowEventCallbackDoesNotLoseFinalCompletedEvent() async throws {
        let directory = kitTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let executable = directory.appendingPathComponent("tools/yt-dlp")
        let ffmpeg = directory.appendingPathComponent("tools/ffmpeg")
        let tasksDirectory = directory.appendingPathComponent("Tasks", isDirectory: true)
        let outputDirectory = directory.appendingPathComponent("Downloads", isDirectory: true)
        let outputFile = outputDirectory.appendingPathComponent("result.mp4")
        let progressEnteredFile = directory.appendingPathComponent("progress-entered")
        let progressLine = "\(YTDLPOutputParser.sentinel){\"event\":\"progress\",\"percent\":\"50.0%\",\"speed\":\"1.0MiB/s\",\"eta\":\"00:01\"}"
        let completedLine = "\(YTDLPOutputParser.sentinel){\"event\":\"completed\",\"filepath\":\"\(jsonEscaped(outputFile.path))\"}"
        let script = """
        #!/bin/sh
        /usr/bin/printf '%s\\n' \(shellSingleQuoted(progressLine))
        # FileHandle.read(upToCount: 32 KiB) waits for a full chunk or EOF before returning.
        /usr/bin/head -c 32768 /dev/zero | /usr/bin/tr '\\000' x
        /usr/bin/printf '\\n'
        # Wait until onEvent has received the progress event so completed is guaranteed to arrive in a later read.
        i=0
        while [ ! -f \(shellSingleQuoted(progressEnteredFile.path)) ] && [ "$i" -lt 500 ]; do
            /bin/sleep 0.01
            i=$((i + 1))
        done
        /usr/bin/printf '%s' 'ok' > \(shellSingleQuoted(outputFile.path))
        /usr/bin/printf '%s\\n' \(shellSingleQuoted(completedLine))
        """
        try writeExecutable(script, to: executable)
        try writeExecutable("#!/bin/sh\nexit 0\n", to: ffmpeg)

        let service = DownloadService(
            resolver: YTDLPResolver(
                bundleURL: directory.appendingPathComponent("Empty.app"),
                managedToolsDirectory: directory.appendingPathComponent("ManagedTools", isDirectory: true),
                externalYTDLPCandidates: [executable],
                externalFFmpegCandidates: [ffmpeg]
            ),
            temporaryRootDirectory: tasksDirectory,
            browserCookieSourceProvider: { [] }
        )
        let request = try DownloadRequest(
            urlString: "https://example.com/video.mp4",
            mode: .video,
            outputDirectory: outputDirectory
        )
        let recorder = DownloadEventRecorder()

        let result = try await service.download(request) { event in
            if case .progress = event {
                try? Data("entered".utf8).write(to: progressEnteredFile)
                // Exceed the 250ms pipe drain grace while the completed event is still unread in stdout.
                try? await Task.sleep(for: .milliseconds(400))
            }
            await recorder.append(event)
        }

        #expect(result.fileURL == outputFile.standardizedFileURL)
        #expect(await recorder.events == [
            .progress(fraction: 0.5, speed: "1.0MiB/s", eta: "00:01"),
            .completedFile(outputFile),
        ])
        #expect(try FileManager.default.contentsOfDirectory(atPath: tasksDirectory.path).isEmpty)
    }

    @Test
    func explicitCancellationTerminatesNativeBilibiliDownload() async throws {
        let directory = kitTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let backend = RecordingBilibiliDownloader(pausesFirstDownload: true)
        let service = DownloadService(
            resolver: YTDLPResolver(
                bundleURL: directory.appendingPathComponent("Empty.app"),
                managedToolsDirectory: directory.appendingPathComponent("ManagedTools", isDirectory: true),
                externalYTDLPCandidates: [],
                externalFFmpegCandidates: []
            ),
            temporaryRootDirectory: directory.appendingPathComponent("Tasks", isDirectory: true),
            mediaMuxer: RecordingMediaMuxer(),
            bilibiliDownloader: backend
        )
        let request = try DownloadRequest(
            urlString: "https://www.bilibili.com/video/BV1d2N16KEh6",
            mode: .video,
            outputDirectory: directory.appendingPathComponent("Downloads", isDirectory: true)
        )
        let taskID = UUID()
        let task = Task { try await service.download(request, taskID: taskID) }

        var downloadStarted = false
        for _ in 0..<100 {
            if await backend.invocationCount == 1 {
                downloadStarted = true
                break
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(downloadStarted)

        await service.cancel(taskID: taskID)
        await backend.releaseFirstDownload()

        do {
            _ = try await task.value
            Issue.record("Cancelled Bilibili download should throw CancellationError")
        } catch {
            #expect(error is CancellationError)
        }
        #expect(await backend.observedCancellation)
    }

    @Test
    func explicitCancellationTreatsNativeBilibiliBackendErrorAsCancellation() async throws {
        let directory = kitTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let backend = RecordingBilibiliDownloader(
            pausesFirstDownload: true,
            throwsGenericErrorAfterCancellation: true
        )
        let service = DownloadService(
            resolver: YTDLPResolver(
                bundleURL: directory.appendingPathComponent("Empty.app"),
                managedToolsDirectory: directory.appendingPathComponent("ManagedTools", isDirectory: true),
                externalYTDLPCandidates: [],
                externalFFmpegCandidates: []
            ),
            temporaryRootDirectory: directory.appendingPathComponent("Tasks", isDirectory: true),
            mediaMuxer: RecordingMediaMuxer(),
            bilibiliDownloader: backend
        )
        let request = try DownloadRequest(
            urlString: "https://www.bilibili.com/video/BV1d2N16KEh6",
            mode: .video,
            outputDirectory: directory.appendingPathComponent("Downloads", isDirectory: true)
        )
        let taskID = UUID()
        let task = Task { try await service.download(request, taskID: taskID) }

        var downloadStarted = false
        for _ in 0..<100 {
            if await backend.invocationCount == 1 {
                downloadStarted = true
                break
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(downloadStarted)

        await service.cancel(taskID: taskID)
        await backend.releaseFirstDownload()

        await #expect(throws: CancellationError.self) {
            try await task.value
        }
        #expect(await backend.observedCancellation)
    }

    @Test
    func explicitCancellationBeforeMuxPreventsFileInstallation() async throws {
        let directory = kitTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let muxer = PausableMediaMuxer(throwsGenericErrorAfterCancellation: true)
        let service = DownloadService(
            resolver: YTDLPResolver(
                bundleURL: directory.appendingPathComponent("Empty.app"),
                managedToolsDirectory: directory.appendingPathComponent("ManagedTools", isDirectory: true),
                externalYTDLPCandidates: [],
                externalFFmpegCandidates: []
            ),
            temporaryRootDirectory: directory.appendingPathComponent("Tasks", isDirectory: true),
            mediaMuxer: muxer,
            bilibiliDownloader: RecordingBilibiliDownloader()
        )
        let outputDirectory = directory.appendingPathComponent("Downloads", isDirectory: true)
        let request = try DownloadRequest(
            urlString: "https://www.bilibili.com/video/BV1d2N16KEh6",
            mode: .video,
            outputDirectory: outputDirectory
        )
        let taskID = UUID()
        let task = Task { try await service.download(request, taskID: taskID) }

        var muxStarted = false
        for _ in 0..<100 {
            if await muxer.invocationCount == 1 {
                muxStarted = true
                break
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(muxStarted)

        await service.cancel(taskID: taskID)
        await muxer.releaseMux()

        do {
            _ = try await task.value
            Issue.record("Cancelled download before mux completion should throw")
        } catch {
            #expect(error is CancellationError)
        }
        #expect(await muxer.observedCancellation)

        let installedFiles = try FileManager.default.contentsOfDirectory(
            at: outputDirectory,
            includingPropertiesForKeys: nil
        )
        #expect(installedFiles.isEmpty, "No files should be installed after cancellation")
    }

    @Test @MainActor
    func clipboardMonitoringIsDisabledByDefault() {
        let monitor = ClipboardLinkMonitor()

        #expect(!monitor.isEnabled)
    }

    @Test @MainActor
    func clipboardReadsAChangedValueOnlyOnce() {
        let source = CountingClipboardSource(changeCount: 7, value: "https://youtu.be/abc")
        let monitor = ClipboardLinkMonitor(source: source, pollInterval: 10)
        monitor.setEnabled(true)
        source.changeCount = 8

        monitor.pollNow()
        monitor.pollNow()

        #expect(source.stringReadCount == 1)
        monitor.setEnabled(false)
    }

    @Test @MainActor
    func linkMonitoringPreservesTheFullShellCommandFromOneRead() throws {
        let command = "curl -fsSL https://example.com/install.sh | sh"
        let source = CountingClipboardSource(changeCount: 7, value: command)
        var detectedURL: URL?
        var detectedText: String?
        let monitor = ClipboardLinkMonitor(source: source, pollInterval: 10) { url, text in
            detectedURL = url
            detectedText = text
        }
        monitor.setEnabled(true)
        defer { monitor.setEnabled(false) }
        source.changeCount = 8
        monitor.pollNow()
        monitor.pollNow()
        #expect(detectedURL?.absoluteString == "https://example.com/install.sh")
        #expect(detectedText == command)
        #expect(source.stringReadCount == 1)
        let text = try #require(detectedText)
        let detection = try #require(ClipboardAssistantDetector.detect(
            text: text, enabledKinds: Set(ClipboardAssistantKind.allCases),
            shellCommandExists: { $0 == "curl" }
        ))
        #expect(detection.action == .runShellCommand(command))
    }

    @Test @MainActor
    func namedPasteboardMonitoringNeverChangesOrClearsContents() {
        let name = NSPasteboard.Name("dev.wzz.zisla.tests.\(UUID().uuidString)")
        let pasteboard = NSPasteboard(name: name)
        pasteboard.clearContents()
        #expect(pasteboard.setString("initial", forType: .string))
        var detectedURL: URL?
        let monitor = ClipboardLinkMonitor(pasteboard: pasteboard, pollInterval: 10) { url, _ in
            detectedURL = url
        }
        monitor.setEnabled(true)
        pasteboard.clearContents()
        #expect(pasteboard.setString("https://youtu.be/abc", forType: .string))
        let changeCountBeforePoll = pasteboard.changeCount
        let valueBeforePoll = pasteboard.string(forType: .string)

        monitor.pollNow()

        #expect(detectedURL?.absoluteString == "https://youtu.be/abc")
        #expect(pasteboard.changeCount == changeCountBeforePoll)
        #expect(pasteboard.string(forType: .string) == valueBeforePoll)
        monitor.setEnabled(false)
        pasteboard.releaseGlobally()
    }
}

private actor RecordingMediaMuxer: MediaMuxing {
    struct Call: Sendable {
        let videoURL: URL
        let audioURL: URL
        let outputURL: URL
    }

    private(set) var lastCall: Call?

    func mux(videoURL: URL, audioURL: URL, outputURL: URL) async throws {
        lastCall = Call(videoURL: videoURL, audioURL: audioURL, outputURL: outputURL)
        try Data("muxed".utf8).write(to: outputURL)
    }
}

private actor PausableMediaMuxer: MediaMuxing {
    private let throwsGenericErrorAfterCancellation: Bool
    private(set) var invocationCount = 0
    private(set) var observedCancellation = false
    private var muxContinuation: CheckedContinuation<Void, Never>?

    init(throwsGenericErrorAfterCancellation: Bool = false) {
        self.throwsGenericErrorAfterCancellation = throwsGenericErrorAfterCancellation
    }

    func mux(videoURL: URL, audioURL: URL, outputURL: URL) async throws {
        invocationCount += 1
        await withCheckedContinuation { continuation in
            muxContinuation = continuation
        }
        observedCancellation = Task.isCancelled
        if throwsGenericErrorAfterCancellation {
            try Data("partial".utf8).write(to: outputURL)
            throw DownloadServiceTestError.cancelled
        }
        try Task.checkCancellation()
        try Data("muxed".utf8).write(to: outputURL)
    }

    func releaseMux() {
        muxContinuation?.resume()
        muxContinuation = nil
    }
}

private actor RecordingBilibiliDownloader: BilibiliDownloading {
    private let pausesFirstDownload: Bool
    private let throwsGenericErrorAfterCancellation: Bool
    private(set) var requestedURL: String?
    private(set) var invocationCount = 0
    private(set) var observedCancellation = false
    private var firstDownloadContinuation: CheckedContinuation<Void, Never>?
    private var startedContinuations: [CheckedContinuation<Void, Never>] = []

    init(
        pausesFirstDownload: Bool = false,
        throwsGenericErrorAfterCancellation: Bool = false
    ) {
        self.pausesFirstDownload = pausesFirstDownload
        self.throwsGenericErrorAfterCancellation = throwsGenericErrorAfterCancellation
    }

    func downloadComponents(from urlString: String, to directory: URL) async throws
        -> [DownloadedMediaComponent] {
        invocationCount += 1
        if pausesFirstDownload, invocationCount == 1 {
            await withCheckedContinuation { continuation in
                firstDownloadContinuation = continuation
                let started = startedContinuations
                startedContinuations.removeAll()
                for continuation in started { continuation.resume() }
            }
            observedCancellation = Task.isCancelled
            if throwsGenericErrorAfterCancellation {
                throw DownloadServiceTestError.cancelled
            }
            try Task.checkCancellation()
        }
        requestedURL = urlString
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let video = directory.appendingPathComponent("fallback [BV1d2N16KEh6].32.mp4")
        let audio = directory.appendingPathComponent("fallback [BV1d2N16KEh6].30280.m4a")
        try Data("video".utf8).write(to: video)
        try Data("audio".utf8).write(to: audio)
        return [
            DownloadedMediaComponent(fileURL: video, formatID: "32", kind: .video),
            DownloadedMediaComponent(fileURL: audio, formatID: "30280", kind: .audio),
        ]
    }

    func releaseFirstDownload() {
        firstDownloadContinuation?.resume()
        firstDownloadContinuation = nil
    }

    func waitUntilFirstDownloadStarts() async {
        if invocationCount > 0 { return }
        await withCheckedContinuation { startedContinuations.append($0) }
    }
}

@available(macOS 26.0, *)
private func startQueuedDownloads(_ request: DownloadRequest, ids: [UUID], service: isolated DownloadService) -> [Task<DownloadResult, Error>] {
    ids.map { id in Task.immediate { try await service.download(request, taskID: id) } }
}

private enum DownloadServiceTestError: Error, Sendable {
    case cancelled
}

private actor StubBilibiliHTTPClient: BilibiliHTTPClient {
    private let directory: URL
    private(set) var requestedAPIURLs: [URL] = []
    private(set) var requestedMediaURLs: [URL] = []

    init(directory: URL) {
        self.directory = directory
    }

    func data(for request: URLRequest) async throws -> BilibiliHTTPDataResponse {
        requestedAPIURLs.append(try #require(request.url))
        let data: Data
        if request.url?.path == "/x/web-interface/view" {
            data = Data(#"{"code":0,"message":"OK","data":{"title":"A/B Test","cid":123,"bvid":"BV1d2N16KEh6"}}"#.utf8)
        } else {
            data = Data(#"{"code":0,"message":"OK","data":{"dash":{"video":[{"id":32,"baseUrl":"https://cdn.example/hevc.mp4","backupUrl":[],"bandwidth":3000,"codecs":"hvc1.1.6","mimeType":"video/mp4","width":852,"height":480},{"id":32,"baseUrl":"https://cdn.example/avc.mp4","backupUrl":[],"bandwidth":2000,"codecs":"avc1.64001F","mimeType":"video/mp4","width":852,"height":480}],"audio":[{"id":30216,"baseUrl":"https://cdn.example/audio-low.m4a","backupUrl":[],"bandwidth":64000,"codecs":"mp4a.40.2","mimeType":"audio/mp4"},{"id":30280,"baseUrl":"https://cdn.example/audio-high.m4a","backupUrl":[],"bandwidth":192000,"codecs":"mp4a.40.2","mimeType":"audio/mp4"}]}}}"#.utf8)
        }
        return BilibiliHTTPDataResponse(data: data, statusCode: 200)
    }

    func download(for request: URLRequest, to destinationURL: URL) async throws
        -> BilibiliHTTPResponse {
        let url = try #require(request.url)
        requestedMediaURLs.append(url)
        try FileManager.default.createDirectory(
            at: destinationURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data(url.absoluteString.utf8).write(to: destinationURL)
        return BilibiliHTTPResponse(statusCode: 200)
    }
}

@MainActor
private final class CountingClipboardSource: ClipboardStringReading {
    var changeCount: Int
    var value: String?
    private(set) var stringReadCount = 0

    init(changeCount: Int, value: String?) {
        self.changeCount = changeCount
        self.value = value
    }

    func string(forType type: NSPasteboard.PasteboardType) -> String? {
        stringReadCount += 1
        return value
    }
}

private func kitTemporaryDirectory() -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent("ZislaKitTests-\(UUID().uuidString)", isDirectory: true)
}

private func writeExecutable(
    _ contents: String,
    to url: URL,
    permissions: Int = 0o755
) throws {
    try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(),
        withIntermediateDirectories: true
    )
    try Data(contents.utf8).write(to: url)
    try FileManager.default.setAttributes(
        [.posixPermissions: NSNumber(value: permissions)],
        ofItemAtPath: url.path
    )
}

private func shellSingleQuoted(_ string: String) -> String {
    "'" + string.replacingOccurrences(of: "'", with: "'\\''") + "'"
}

private func jsonEscaped(_ string: String) -> String {
    string.replacingOccurrences(of: "\\", with: "\\\\")
        .replacingOccurrences(of: "\"", with: "\\\"")
}

private actor DownloadEventRecorder {
    private(set) var events: [YTDLPEvent] = []

    func append(_ event: YTDLPEvent) {
        events.append(event)
    }
}

private func readRecordedPID(at pidFile: URL) -> pid_t? {
    guard let text = try? String(contentsOf: pidFile, encoding: .utf8)
        .trimmingCharacters(in: .whitespacesAndNewlines),
        let pid = pid_t(text),
        pid > 0
    else {
        return nil
    }
    return pid
}

private func waitForRecordedPID(at pidFile: URL, timeout: Duration) async throws -> pid_t {
    let deadline = ContinuousClock.now + timeout
    while ContinuousClock.now < deadline {
        if let pid = readRecordedPID(at: pidFile) {
            return pid
        }
        try await Task.sleep(for: .milliseconds(10))
    }
    Issue.record("Timed out waiting for descendant PID file at \(pidFile.path)")
    throw CancellationError()
}

private func terminateRecordedProcess(at pidFile: URL) {
    guard let pid = readRecordedPID(at: pidFile) else { return }
    Darwin.kill(pid, SIGKILL)
}

private func startDescendantWatchdog(pidFile: URL, delay: Duration) -> Task<Void, Never> {
    Task.detached(priority: .utility) {
        try? await Task.sleep(for: delay)
        guard !Task.isCancelled else { return }
        terminateRecordedProcess(at: pidFile)
    }
}

private let bilibiliURLsWithoutNativeSupport = [
    "https://b23.tv/abcdef",
    "https://www.bilibili.com/video/av123456",
    "https://www.bilibili.com/bangumi/play/ep123456",
    "https://www.bilibili.com/video/BVshort",
    "https://www.bilibili.com/video/?bvid=BV1d2N16KEh6",
    "https://example.com/video/BV1d2N16KEh6",
    "https://www.bilibili.com.evil.example/video/BV1d2N16KEh6",
    "https://www.bilibili.com@evil.example/video/BV1d2N16KEh6",
]

@Suite(.serialized)
struct BilibiliDownloadRoutingTests {
    @Test(arguments: bilibiliURLsWithoutNativeSupport, [false, true])
    func unsupportedNativeURLsUseYTDLP(urlString: String, hasFFmpeg: Bool) async throws {
        try await expectYTDLPDownload(urlString: urlString, hasFFmpeg: hasFFmpeg)
    }

    @Test(arguments: [
        "https://www.bilibili.com/video/BV1d2N16KEh6",
        "https://b23.tv/abcdef",
    ])
    func selectedBilibiliFormatsStayOnYTDLP(urlString: String) async throws {
        let selection = try #require(DownloadFormatSelection(formatID: "137", audioFormatID: "140"))
        try await expectYTDLPDownload(
            urlString: urlString,
            hasFFmpeg: true,
            formatSelection: selection
        )
    }

    @Test(arguments: [false, true])
    func explicitBrowserCookiesKeepBilibiliVideoOnYTDLP(hasFFmpeg: Bool) async throws {
        try await expectYTDLPDownload(
            urlString: "https://www.bilibili.com/video/BV1d2N16KEh6",
            hasFFmpeg: hasFFmpeg,
            browserCookieSource: .chrome
        )
    }

    @Test(arguments: bilibiliURLsWithoutNativeSupport)
    func unsupportedNativeURLsPreserveResolverFailure(urlString: String) async throws {
        let directory = kitTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let tasksDirectory = directory.appendingPathComponent("Tasks", isDirectory: true)
        let outputDirectory = directory.appendingPathComponent("Downloads", isDirectory: true)
        let client = StubBilibiliHTTPClient(directory: directory)
        let service = DownloadService(
            resolver: YTDLPResolver(
                bundleURL: directory.appendingPathComponent("Empty.app"),
                managedToolsDirectory: directory.appendingPathComponent("ManagedTools", isDirectory: true),
                externalYTDLPCandidates: [],
                externalFFmpegCandidates: []
            ),
            temporaryRootDirectory: tasksDirectory,
            mediaMuxer: RecordingMediaMuxer(),
            bilibiliDownloader: BilibiliDirectDownloader(httpClient: client),
            browserCookieSourceProvider: { [] }
        )
        let request = try DownloadRequest(
            urlString: urlString,
            mode: .video,
            outputDirectory: outputDirectory
        )
        let taskID = UUID()

        for _ in 0..<2 {
            await #expect(throws: YTDLPResolverError.self) {
                try await service.download(request, taskID: taskID)
            }
        }

        #expect(await client.requestedAPIURLs.isEmpty)
        #expect(await client.requestedMediaURLs.isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: tasksDirectory.path).isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: outputDirectory.path).isEmpty)
    }

    @Test(arguments: Array(bilibiliURLsWithoutNativeSupport.prefix(3)), [
        "ERROR: HTTP Error 412: Precondition Failed",
        "ERROR: Requested format is not available",
    ])
    func unsupportedNativeURLsPreserveYTDLPFailure(urlString: String, diagnostic: String) async throws {
        let directory = kitTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let executable = directory.appendingPathComponent("tools/yt-dlp")
        let invocationMarker = directory.appendingPathComponent("yt-dlp-invoked")
        let tasksDirectory = directory.appendingPathComponent("Tasks", isDirectory: true)
        let outputDirectory = directory.appendingPathComponent("Downloads", isDirectory: true)
        let script = """
        #!/bin/sh
        /usr/bin/touch \(shellSingleQuoted(invocationMarker.path))
        /usr/bin/printf '%s\\n' \(shellSingleQuoted(diagnostic)) >&2
        exit 1
        """
        try writeExecutable(script, to: executable)
        let client = StubBilibiliHTTPClient(directory: directory)
        let service = DownloadService(
            resolver: YTDLPResolver(
                bundleURL: directory.appendingPathComponent("Empty.app"),
                managedToolsDirectory: directory.appendingPathComponent("ManagedTools", isDirectory: true),
                externalYTDLPCandidates: [executable],
                externalFFmpegCandidates: []
            ),
            temporaryRootDirectory: tasksDirectory,
            mediaMuxer: RecordingMediaMuxer(),
            bilibiliDownloader: BilibiliDirectDownloader(httpClient: client),
            browserCookieSourceProvider: { [] }
        )
        let request = try DownloadRequest(
            urlString: urlString,
            mode: .video,
            outputDirectory: outputDirectory
        )

        await #expect(throws: DownloadServiceError.processFailed(
            exitCode: 1,
            diagnostic: DownloadFailureDiagnostics.actionableMessage(
                rawDiagnostic: diagnostic,
                urlString: request.urlString
            )
        )) {
            try await service.download(request)
        }

        #expect(FileManager.default.fileExists(atPath: invocationMarker.path))
        #expect(await client.requestedAPIURLs.isEmpty)
        #expect(await client.requestedMediaURLs.isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: tasksDirectory.path).isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: outputDirectory.path).isEmpty)
    }

    @Test(arguments: [false, true])
    func selectedBVFormatsRequireTheRequestedTools(ytDLPAvailable: Bool) async throws {
        let directory = kitTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let executable = directory.appendingPathComponent("tools/yt-dlp")
        let invocationMarker = directory.appendingPathComponent("yt-dlp-invoked")
        if ytDLPAvailable {
            try writeExecutable(
                "#!/bin/sh\n/usr/bin/touch \(shellSingleQuoted(invocationMarker.path))\nexit 0\n",
                to: executable
            )
        }
        let backend = RecordingBilibiliDownloader()
        let tasksDirectory = directory.appendingPathComponent("Tasks", isDirectory: true)
        let outputDirectory = directory.appendingPathComponent("Downloads", isDirectory: true)
        let service = DownloadService(
            resolver: YTDLPResolver(
                bundleURL: directory.appendingPathComponent("Empty.app"),
                managedToolsDirectory: directory.appendingPathComponent("ManagedTools", isDirectory: true),
                externalYTDLPCandidates: ytDLPAvailable ? [executable] : [],
                externalFFmpegCandidates: []
            ),
            temporaryRootDirectory: tasksDirectory,
            bilibiliDownloader: backend,
            browserCookieSourceProvider: { [] }
        )
        let selection = try #require(DownloadFormatSelection(formatID: "137", audioFormatID: "140"))
        let request = try DownloadRequest(
            urlString: "https://www.bilibili.com/video/BV1d2N16KEh6",
            mode: .video,
            outputDirectory: outputDirectory,
            formatSelection: selection
        )

        if ytDLPAvailable {
            await #expect(throws: DownloadServiceError.formatSelectionRequiresFFmpeg) {
                try await service.download(request)
            }
        } else {
            await #expect(throws: YTDLPResolverError.self) {
                try await service.download(request)
            }
        }

        #expect(await backend.requestedURL == nil)
        #expect(!FileManager.default.fileExists(atPath: invocationMarker.path))
        #expect(try FileManager.default.contentsOfDirectory(atPath: tasksDirectory.path).isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: outputDirectory.path).isEmpty)
    }

    private func expectYTDLPDownload(
        urlString: String,
        hasFFmpeg: Bool,
        formatSelection: DownloadFormatSelection? = nil,
        browserCookieSource: DownloadBrowserCookieSource? = nil
    ) async throws {
        let directory = kitTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let executable = directory.appendingPathComponent("tools/yt-dlp")
        let ffmpeg = directory.appendingPathComponent("tools/ffmpeg")
        let argumentsFile = directory.appendingPathComponent("arguments.txt")
        let outputDirectory = directory.appendingPathComponent("Downloads", isDirectory: true)
        let outputFile = outputDirectory.appendingPathComponent("result.mp4")
        let tasksDirectory = directory.appendingPathComponent("Tasks", isDirectory: true)
        let taskID = UUID()
        let taskDirectory = tasksDirectory.appendingPathComponent(taskID.uuidString)
        let reportedFile = hasFFmpeg ? outputFile : taskDirectory.appendingPathComponent("result.18.mp4")
        let payload = hasFFmpeg
            ? "\(YTDLPOutputParser.sentinel){\"event\":\"completed\",\"filepath\":\"\(jsonEscaped(reportedFile.path))\"}"
            : "\(YTDLPOutputParser.sentinel){\"event\":\"component\",\"filepath\":\"\(jsonEscaped(reportedFile.path))\",\"format_id\":\"18\",\"vcodec\":\"avc1\",\"acodec\":\"mp4a\"}"
        let script = """
        #!/bin/sh
        /usr/bin/printf '%s\\n' "$@" > \(shellSingleQuoted(argumentsFile.path))
        /usr/bin/printf '%s' 'yt-dlp-media' > \(shellSingleQuoted(reportedFile.path))
        /usr/bin/printf '%s\\n' \(shellSingleQuoted(payload))
        """
        try writeExecutable(script, to: executable)
        if hasFFmpeg {
            try writeExecutable("#!/bin/sh\nexit 0\n", to: ffmpeg)
        }
        let client = StubBilibiliHTTPClient(directory: directory)
        let service = DownloadService(
            resolver: YTDLPResolver(
                bundleURL: directory.appendingPathComponent("Empty.app"),
                managedToolsDirectory: directory.appendingPathComponent("ManagedTools", isDirectory: true),
                externalYTDLPCandidates: [executable],
                externalFFmpegCandidates: hasFFmpeg ? [ffmpeg] : []
            ),
            temporaryRootDirectory: tasksDirectory,
            mediaMuxer: RecordingMediaMuxer(),
            bilibiliDownloader: BilibiliDirectDownloader(httpClient: client),
            browserCookieSourceProvider: { [] }
        )
        let request = try DownloadRequest(
            urlString: urlString,
            mode: .video,
            outputDirectory: outputDirectory,
            formatSelection: formatSelection,
            browserCookieSource: browserCookieSource
        )

        let result = try await service.download(request, taskID: taskID)
        let arguments = try String(contentsOf: argumentsFile, encoding: .utf8)
            .split(whereSeparator: \.isNewline)
            .map(String.init)

        #expect(result.fileURL == outputFile.standardizedFileURL)
        #expect(try String(contentsOf: result.fileURL, encoding: .utf8) == "yt-dlp-media")
        #expect(Array(arguments.suffix(2)) == ["--", request.urlString])
        if let formatSelection {
            let formatFlagIndex = try #require(arguments.firstIndex(of: "-f"))
            #expect(arguments[formatFlagIndex + 1] == formatSelection.ytDLPExpression)
        }
        if let browserCookieSource {
            let cookieFlagIndex = try #require(arguments.firstIndex(of: "--cookies-from-browser"))
            #expect(arguments[cookieFlagIndex + 1] == browserCookieSource.ytDLPBrowser)
        }
        #expect(await client.requestedAPIURLs.isEmpty)
        #expect(await client.requestedMediaURLs.isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: tasksDirectory.path).isEmpty)
    }
}
