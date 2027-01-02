import Combine
import Darwin
import Foundation
import Testing
import XCTest
import os

@testable import ZislaCore
@testable import ZislaKit

struct BrowserDownloadAgentResolverTests {
    @Test
    func quarantineAgentNameMatchesDisplayNameShortNameAndBundleID() {
        #expect(BrowserDownloadAgentResolver.agent(forQuarantineAgentName: "AirDrop") == .airDrop)
        #expect(
            BrowserDownloadAgentResolver.agent(forQuarantineAgentName: "com.apple.sharingd")
                == .airDrop
        )
        #expect(BrowserDownloadAgentResolver.agent(forQuarantineAgentName: "Chrome") == .chrome)
        #expect(
            BrowserDownloadAgentResolver.agent(forQuarantineAgentName: "Google Chrome") == .chrome
        )
        #expect(
            BrowserDownloadAgentResolver.agent(forQuarantineAgentName: "com.google.Chrome")
                == .chrome
        )
        #expect(BrowserDownloadAgentResolver.agent(forQuarantineAgentName: "Safari") == .safari)
        #expect(
            BrowserDownloadAgentResolver.agent(forQuarantineAgentName: "Microsoft Edge") == .edge
        )
        #expect(BrowserDownloadAgentResolver.agent(forQuarantineAgentName: "Arc") == .arc)
    }

    /// Short names like `arc` would false-match `search` via substring; require whole-word matching.
    @Test
    func unrelatedAgentNameDoesNotMatchShortBrowserName() {
        #expect(BrowserDownloadAgentResolver.agent(forQuarantineAgentName: "Search Helper") == nil)
        #expect(BrowserDownloadAgentResolver.agent(forQuarantineAgentName: "") == nil)
        #expect(BrowserDownloadAgentResolver.agent(forQuarantineAgentName: "curl") == nil)
    }

    @Test
    func singleCandidateTempExtensionResolvesWithoutRunningApps() {
        #expect(
            BrowserDownloadAgentResolver.agent(
                forTempExtension: .download,
                runningBundleIdentifiers: []
            ) == .safari
        )
        #expect(
            BrowserDownloadAgentResolver.agent(
                forTempExtension: .part,
                runningBundleIdentifiers: []
            ) == nil
        )
    }

    /// `.part` is also curl's temp suffix. An empty writer set is a non-browser tool,
    /// even when Firefox itself is running. An unreadable writer list still requires Firefox.
    @Test
    func partSuffixIsFirefoxOnlyWithABrowserWriterOrARunningFirefox() {
        let firefox = Set(["org.mozilla.firefox"])
        let curl = BrowserDownloadFileWriters.inspected(browserBundleIdentifiers: [], hasOtherProcess: true)
        let idle = BrowserDownloadFileWriters.inspected(browserBundleIdentifiers: [], hasOtherProcess: false)
        #expect(
            BrowserDownloadAgentResolver.agent(
                forTempExtension: .part,
                runningBundleIdentifiers: firefox,
                writers: curl
            ) == nil
        )
        #expect(
            BrowserDownloadAgentResolver.agent(
                forTempExtension: .part,
                runningBundleIdentifiers: firefox,
                writers: idle
            ) == nil
        )
        #expect(
            BrowserDownloadAgentResolver.agent(
                forTempExtension: .part,
                runningBundleIdentifiers: firefox,
                writers: .unknown
            ) == .firefox
        )
        #expect(
            BrowserDownloadAgentResolver.agent(
                forTempExtension: .part,
                runningBundleIdentifiers: [],
                writers: .inspected(browserBundleIdentifiers: firefox, hasOtherProcess: false)
            ) == .firefox
        )
        #expect(
            BrowserDownloadAgentResolver.agent(
                forTempExtension: .download,
                runningBundleIdentifiers: [],
                writers: curl
            ) == .safari
        )
    }

    /// `.crdownload` is shared across Chromium browsers; disambiguate via running browsers.
    @Test
    func chromiumTempExtensionPrefersRunningBrowser() {
        #expect(
            BrowserDownloadAgentResolver.agent(
                forTempExtension: .crdownload,
                runningBundleIdentifiers: ["com.microsoft.edgemac"]
            ) == .edge
        )
        #expect(
            BrowserDownloadAgentResolver.agent(
                forTempExtension: .crdownload,
                runningBundleIdentifiers: ["com.apple.Safari"]
            ) == .chrome
        )
    }

    @Test
    func missingTempExtensionResolvesOnlyWhenSingleBrowserRuns() {
        #expect(
            BrowserDownloadAgentResolver.agent(
                forTempExtension: nil,
                runningBundleIdentifiers: ["com.brave.Browser"]
            ) == .brave
        )
        #expect(
            BrowserDownloadAgentResolver.agent(
                forTempExtension: nil,
                runningBundleIdentifiers: ["com.brave.Browser", "com.apple.Safari"]
            ) == nil
        )
        #expect(
            BrowserDownloadAgentResolver.agent(
                forTempExtension: nil,
                runningBundleIdentifiers: []
            ) == nil
        )
        #expect(
            BrowserDownloadAgentResolver.agent(
                forTempExtension: nil,
                runningBundleIdentifiers: ["com.apple.sharingd"]
            ) == nil
        )
    }

    @Test
    func airDropUsesDedicatedSymbol() {
        #expect(BrowserDownloadAgent.airDrop.displayName == "AirDrop")
        #expect(BrowserDownloadAgent.airDrop.symbolName == "dot.radiowaves.left.and.right")
        #expect(BrowserDownloadAgent.chrome.symbolName == "arrow.down.circle.fill")
    }

    @Test
    func receivingFileProgressResolvesToAirDrop() {
        #expect(
            BrowserDownloadAgentResolver.agent(forFileOperationKind: .receiving) == .airDrop
        )
        #expect(BrowserDownloadAgentResolver.agent(forFileOperationKind: .downloading) == nil)
        #expect(BrowserDownloadAgentResolver.agent(forFileOperationKind: nil) == nil)
    }

    @Test
    func displayFileNameStripsIntermediateExtension() {
        let base = URL(fileURLWithPath: "/Users/x/Downloads/report.pdf")
        #expect(
            BrowserDownloadAgentResolver.displayFileName(
                for: base.appendingPathExtension("crdownload")
            ) == "report.pdf"
        )
        #expect(BrowserDownloadAgentResolver.displayFileName(for: base) == "report.pdf")
    }
}

struct AirDropBatchParserTests {
    @Test
    func parsesObservedModernReceiveTransferWithoutPerFileSizes() throws {
        let identifier = UUID()
        // The shape comes from a real macOS receive-transfer event; sender details are omitted.
        let payload: [String: Any] = [
            "receiveTransfers": [
                ["id": "request-key"],
                [
                    "receiveID": identifier.uuidString,
                    "startDate": 100.0,
                    "askRequest": ["items": [
                        ["fileName": "first.HEIC", "fileBomPath": "./NSIRD_sharingd_a/first.HEIC"],
                        ["fileName": "second.MOV", "fileBomPath": "./NSIRD_sharingd_b/second.MOV"],
                    ]],
                    "state": ["transferring": ["progress": ["transferring": [
                        "bytesCopied": 6_700, "totalBytes": 10_000, "filesCopied": 1,
                    ]]]],
                ],
            ],
            "sendTransfers": [],
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)
        let batches = try #require(AirDropBatchParser.batches(from: data))

        #expect(batches.count == 1)
        #expect(batches[0].id == identifier)
        #expect(batches[0].fileNames == ["first.HEIC", "second.MOV"])
        #expect(batches[0].snapshot.fileName == "2 项下载")
        #expect(batches[0].snapshot.progressText == "67%")
    }

    @Test
    func emptyAndUnsupportedEventsAreDifferent() {
        #expect(AirDropBatchParser.batches(from: Data(#"{"receiveTransfers":[],"sendTransfers":[]}"#.utf8))?.isEmpty == true)
        #expect(AirDropBatchParser.batches(from: Data(#"{"sendTransfers":[]}"#.utf8)) == nil)
        #expect(AirDropBatchParser.batches(from: Data("invalid".utf8)) == nil)
    }

    @Test
    func ignoresRequestsThatHaveNotStartedReceiving() throws {
        let payload: [String: Any] = [
            "receiveTransfers": [[
                "receiveID": UUID().uuidString,
                "askRequest": ["items": [["fileName": "item.bin"]]],
                "state": ["awaitingAcceptance": [:]],
            ]]
        ]
        #expect(
            AirDropBatchParser.batches(from: try JSONSerialization.data(withJSONObject: payload))?.isEmpty == true
        )
    }
}

struct BrowserDownloadMonitorLifecycleTests {
    @Test
    @MainActor
    func systemTemporaryFilesDoNotBecomeBrowserDownloads() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let scratch = root.appendingPathComponent("Temporary", isDirectory: true)
        let chosen = root.appendingPathComponent("Temporary Downloads", isDirectory: true)
        for directory in [scratch, chosen] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        defer { try? FileManager.default.removeItem(at: root) }

        let monitor = BrowserDownloadMonitor(
            directories: [scratch], eventPaths: [root], excludedEventPaths: [scratch], fileNameResolver: { _ in [:] }
        )
        let completed = XCTestExpectation(description: "Observed a download in the chosen folder")
        var transfers: [BrowserCompletedTransfer] = []
        var displayedNames = Set<String>()
        let observation = monitor.$snapshots.sink { displayedNames.formUnion($0.map(\.fileName)) }
        monitor.onCompletedTransfer = { transfer in
            transfers.append(transfer)
            if transfer.fileName == "report.pdf" { completed.fulfill() }
        }
        monitor.start()
        defer {
            monitor.stop()
            observation.cancel()
        }

        let unrelated = scratch.appendingPathComponent("Unconfirmed 999.crdownload")
        try Data("fixture".utf8).write(to: unrelated)
        let temporary = chosen.appendingPathComponent("report.pdf.crdownload")
        try Data("download".utf8).write(to: temporary)
        try FileManager.default.moveItem(at: temporary, to: temporary.deletingPathExtension())
        #expect(await XCTWaiter.fulfillment(of: [completed], timeout: 3) == .completed)
        #expect(!displayedNames.contains("Unconfirmed 999"))
        #expect(transfers.map(\.fileName) == ["report.pdf"])
        #expect(try Data(contentsOf: unrelated) == Data("fixture".utf8))

        let progress = Progress(totalUnitCount: 100)
        progress.kind = .file
        progress.fileOperationKind = .downloading
        progress.fileURL = unrelated
        progress.completedUnitCount = 40
        let published = XCTestExpectation(description: "Public progress is independent of excluded file events")
        let publication = monitor.$snapshots.filter { $0.first?.fraction == 0.4 }.prefix(1).sink { _ in published.fulfill() }
        progress.publish()
        defer { progress.unpublish() }
        #expect(await XCTWaiter.fulfillment(of: [published], timeout: 3) == .completed)
        #expect(monitor.snapshot?.fileName == "Unconfirmed 999")
        withExtendedLifetime(publication) {}
    }

    @Test
    @MainActor
    func metadataChangesDoNotReviveAnAbandonedDownload() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let abandoned = root.appendingPathComponent("Unconfirmed 999.crdownload")
        try Data("old".utf8).write(to: abandoned)
        let monitor = BrowserDownloadMonitor(directories: [root], eventPaths: [root], fileNameResolver: { _ in [:] })
        var displayedNames = Set<String>()
        let observation = monitor.$snapshots.sink { displayedNames.formUnion($0.map(\.fileName)) }
        let completed = XCTestExpectation(description: "The monitor processed a later file event")
        monitor.onCompletedTransfer = { _ in completed.fulfill() }
        monitor.start()
        defer {
            monitor.stop()
            observation.cancel()
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: abandoned.path)
        let temporary = root.appendingPathComponent("current.pdf.crdownload")
        try Data("new".utf8).write(to: temporary)
        try FileManager.default.moveItem(at: temporary, to: temporary.deletingPathExtension())
        #expect(await XCTWaiter.fulfillment(of: [completed], timeout: 3) == .completed)
        #expect(!displayedNames.contains("Unconfirmed 999"))
        let resumed = XCTestExpectation(description: "Writing more data resumes the same download")
        let resumedObservation = monitor.$snapshots.filter {
            $0.contains { $0.fileName == "Unconfirmed 999" && !$0.isFinished }
        }.prefix(1).sink { _ in resumed.fulfill() }
        try Data("resumed".utf8).write(to: abandoned)
        #expect(await XCTWaiter.fulfillment(of: [resumed], timeout: 3) == .completed)
        withExtendedLifetime(resumedObservation) {}
    }

    @Test(arguments: [false, true])
    @MainActor
    func replacingATemporaryPathRetiresTheOriginalDownload(originalCompleted: Bool) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let monitor = BrowserDownloadMonitor(directories: [root], eventPaths: [], fileNameResolver: { _ in [:] })
        var transfers: [BrowserCompletedTransfer] = []
        monitor.onCompletedTransfer = { transfers.append($0) }
        monitor.start()
        defer { monitor.stop() }

        let temporary = root.appendingPathComponent("Unconfirmed 999.crdownload")
        let replacement = root.appendingPathComponent("replacement")
        try Data("original".utf8).write(to: temporary)
        try Data("replacement".utf8).write(to: replacement)
        let identity = try #require(BrowserDownloadFileIdentity(url: temporary))
        monitor.handleFileEvent(at: temporary, fileID: identity.inode, renamed: false)
        #expect(monitor.snapshot?.fileName == "Unconfirmed 999")

        let final = root.appendingPathComponent("report.pdf")
        if originalCompleted {
            try FileManager.default.moveItem(at: temporary, to: final)
        } else {
            try FileManager.default.removeItem(at: temporary)
        }
        try FileManager.default.moveItem(at: replacement, to: temporary)
        let firstPoll = Date()
        monitor.poll(at: firstPoll)
        monitor.poll(at: firstPoll.addingTimeInterval(1))
        #expect(originalCompleted ? monitor.snapshot?.isFinished == true : monitor.snapshot == nil)
        #expect(transfers.map(\.fileName) == (originalCompleted ? ["report.pdf"] : []))
        #expect(try Data(contentsOf: temporary) == Data("replacement".utf8))
    }

    @Test
    @MainActor
    func renamedChromeDownloadOutsideDefaultFolderOffersItsActualFolderOnce() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let downloads = root.appendingPathComponent("Downloads", isDirectory: true)
        let chosen = root.appendingPathComponent("Chosen", isDirectory: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: chosen, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let monitor = BrowserDownloadMonitor(directories: [downloads], eventPaths: [root], fileNameResolver: { _ in [:] })
        var transfers: [BrowserCompletedTransfer] = []
        monitor.onCompletedTransfer = { transfers.append($0) }
        monitor.start()
        defer { monitor.stop() }

        let temporary = chosen.appendingPathComponent("Unconfirmed 123.crdownload")
        let namedTemporary = chosen.appendingPathComponent("report.pdf.crdownload")
        let completed = chosen.appendingPathComponent("report.pdf")
        try Data("download".utf8).write(to: temporary)
        let identity = try #require(BrowserDownloadFileIdentity(url: temporary))
        monitor.handleFileEvent(
            at: temporary, fileID: identity.inode, renamed: false,
            runningBundleIdentifiers: ["com.google.Chrome"]
        )
        #expect(monitor.snapshot?.agent == .chrome)
        #expect(monitor.snapshot?.isFinished == false)
        try FileManager.default.moveItem(at: temporary, to: namedTemporary)
        monitor.handleFileEvent(
            at: namedTemporary, fileID: identity.inode, renamed: true,
            runningBundleIdentifiers: ["com.google.Chrome"]
        )
        monitor.handleFileEvent(at: temporary, fileID: identity.inode, renamed: false, removed: true)
        #expect(monitor.snapshot?.fileName == "report.pdf")
        try FileManager.default.moveItem(at: namedTemporary, to: completed)
        monitor.handleFileEvent(
            at: completed, fileID: identity.inode, renamed: true,
            runningBundleIdentifiers: ["com.google.Chrome"]
        )
        monitor.handleFileEvent(
            at: completed, fileID: identity.inode, renamed: true,
            runningBundleIdentifiers: ["com.google.Chrome"]
        )

        #expect(transfers.count == 1)
        #expect(transfers.first?.fileName == "report.pdf")
        #expect(transfers.first?.directoryURL.resolvingSymlinksInPath() == chosen.resolvingSymlinksInPath())
    }

    @Test
    @MainActor
    func fileEventsDetectChromeDownloadInChosenFolder() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let downloads = root.appendingPathComponent("Downloads", isDirectory: true)
        let chosen = root.appendingPathComponent("Chosen", isDirectory: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: chosen, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let monitor = BrowserDownloadMonitor(directories: [downloads], eventPaths: [root], fileNameResolver: { _ in [:] })
        var transfers: [BrowserCompletedTransfer] = []
        monitor.onCompletedTransfer = { transfers.append($0) }
        monitor.start()
        defer { monitor.stop() }

        let temporary = chosen.appendingPathComponent("Unconfirmed 456.crdownload")
        let completed = chosen.appendingPathComponent("archive.zip")
        try Data("download".utf8).write(to: temporary)
        let startedDeadline = ContinuousClock.now + .seconds(3)
        while monitor.snapshot == nil && ContinuousClock.now < startedDeadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(monitor.snapshot?.agent == .chrome)

        try FileManager.default.moveItem(at: temporary, to: completed)
        let finishedDeadline = ContinuousClock.now + .seconds(3)
        while transfers.isEmpty && ContinuousClock.now < finishedDeadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(transfers.count == 1)
        #expect(transfers.first?.fileName == "archive.zip")
        #expect(transfers.first?.directoryURL.resolvingSymlinksInPath() == chosen.resolvingSymlinksInPath())
    }

    @Test(arguments: [false, true])
    @MainActor
    func chosenFolderReceivesPublishedDownloadPercentage(destinationExists: Bool) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let downloads = root.appendingPathComponent("Downloads", isDirectory: true)
        let chosen = root.appendingPathComponent("Chosen", isDirectory: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: chosen, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let monitor = BrowserDownloadMonitor(directories: [downloads], eventPaths: [], fileNameResolver: { _ in [:] })
        var transfers: [BrowserCompletedTransfer] = []
        monitor.onCompletedTransfer = { transfers.append($0) }
        monitor.start()
        defer { monitor.stop() }

        let completed = chosen.appendingPathComponent("report.pdf")
        if destinationExists { try Data().write(to: completed) }
        let temporary = completed.appendingPathExtension("crdownload")
        try Data("partial".utf8).write(to: temporary)
        let identity = try #require(BrowserDownloadFileIdentity(url: temporary))
        monitor.handleFileEvent(
            at: temporary, fileID: identity.inode, renamed: false,
            runningBundleIdentifiers: ["com.google.Chrome"]
        )

        let progress = Progress(totalUnitCount: 100)
        progress.kind = .file
        progress.fileOperationKind = .downloading
        progress.fileURL = completed
        progress.completedUnitCount = 40
        progress.publish()
        var isPublished = true
        defer { if isPublished { progress.unpublish() } }

        let deadline = ContinuousClock.now + .seconds(3)
        while monitor.snapshot?.fraction == nil && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(monitor.snapshot?.agent == .chrome)
        #expect(abs((monitor.snapshot?.fraction ?? 0) - 0.4) < 0.001)
        #expect(monitor.snapshots.count == 1)
        #expect(monitor.snapshots.map(\.progressText) == ["40%"])

        if destinationExists { try FileManager.default.removeItem(at: completed) }
        try FileManager.default.moveItem(at: temporary, to: completed)
        progress.completedUnitCount = 100
        progress.unpublish()
        isPublished = false
        let completionDeadline = ContinuousClock.now + .seconds(3)
        while transfers.isEmpty && ContinuousClock.now < completionDeadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        monitor.handleFileEvent(at: completed, fileID: identity.inode, renamed: true)
        #expect(transfers.count == 1)
    }

    @Test
    @MainActor
    func removedOrStoppedTemporaryDownloadDoesNotOfferFolder() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let downloads = root.appendingPathComponent("Downloads", isDirectory: true)
        let chosen = root.appendingPathComponent("Chosen", isDirectory: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: chosen, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let monitor = BrowserDownloadMonitor(directories: [downloads], eventPaths: [root], fileNameResolver: { _ in [:] })
        var transfers: [BrowserCompletedTransfer] = []
        monitor.onCompletedTransfer = { transfers.append($0) }
        monitor.start()

        let temporary = chosen.appendingPathComponent("Unconfirmed 789.crdownload")
        try Data("partial".utf8).write(to: temporary)
        let identity = try #require(BrowserDownloadFileIdentity(url: temporary))
        monitor.handleFileEvent(
            at: temporary, fileID: identity.inode, renamed: false,
            runningBundleIdentifiers: ["com.google.Chrome"]
        )
        try FileManager.default.removeItem(at: temporary)
        monitor.handleFileEvent(at: temporary, fileID: identity.inode, renamed: false, removed: true)
        #expect(monitor.snapshot == nil)
        #expect(transfers.isEmpty)

        monitor.stop()
        monitor.handleFileEvent(
            at: temporary, fileID: identity.inode, renamed: false,
            runningBundleIdentifiers: ["com.google.Chrome"]
        )
        #expect(monitor.snapshot == nil)
        #expect(transfers.isEmpty)
    }

    @Test(arguments: ["report.pdf.crdownload", "Unconfirmed 123.crdownload"])
    @MainActor
    func defaultDownloadsFolderWithoutPublishedProgressOffersCompletedFile(_ temporaryName: String) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let downloads = root.appendingPathComponent("Downloads", isDirectory: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let monitor = BrowserDownloadMonitor(directories: [downloads], eventPaths: [root], fileNameResolver: { _ in [:] })
        var transfers: [BrowserCompletedTransfer] = []
        monitor.onCompletedTransfer = { transfers.append($0) }
        monitor.start()
        defer { monitor.stop() }

        let temporary = downloads.appendingPathComponent(temporaryName)
        let completed = downloads.appendingPathComponent("report.pdf")
        try Data("download".utf8).write(to: temporary)
        let identity = try #require(BrowserDownloadFileIdentity(url: temporary))
        monitor.handleFileEvent(
            at: temporary, fileID: identity.inode, renamed: false,
            runningBundleIdentifiers: ["com.google.Chrome"]
        )
        #expect(monitor.snapshot?.agent == .chrome)
        #expect(monitor.snapshot?.isFinished == false)
        try FileManager.default.moveItem(at: temporary, to: completed)
        monitor.handleFileEvent(at: completed, fileID: identity.inode, renamed: true)

        #expect(monitor.snapshot?.agent == .chrome)
        #expect(monitor.snapshot?.isFinished == true)
        #expect(transfers.count == 1)
        #expect(transfers.first?.fileName == "report.pdf")
        #expect(transfers.first?.directoryURL == downloads)
    }

    @Test
    @MainActor
    func quickDefaultFolderDownloadCompletesThroughFileEvents() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let downloads = root.appendingPathComponent("Downloads", isDirectory: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let monitor = BrowserDownloadMonitor(directories: [downloads], eventPaths: [root], fileNameResolver: { _ in [:] })
        var transfers: [BrowserCompletedTransfer] = []
        monitor.onCompletedTransfer = { transfers.append($0) }
        monitor.start()
        defer { monitor.stop() }

        let temporary = downloads.appendingPathComponent("Unconfirmed 123.crdownload")
        let completed = downloads.appendingPathComponent("image.jpeg")
        try Data(repeating: 0x42, count: 25_000).write(to: temporary)
        try FileManager.default.moveItem(at: temporary, to: completed)

        let deadline = ContinuousClock.now + .seconds(3)
        while transfers.isEmpty && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(transfers.count == 1)
        #expect(transfers.first?.fileName == "image.jpeg")
        #expect(transfers.first?.directoryURL == downloads)
    }

    @Test(arguments: [false, true])
    @MainActor
    func defaultDownloadsFolderMergesPublishedProgressBeforeFileEvent(destinationExists: Bool) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let downloads = root.appendingPathComponent("Downloads", isDirectory: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let monitor = BrowserDownloadMonitor(directories: [downloads], eventPaths: [], fileNameResolver: { _ in [:] })
        var transfers: [BrowserCompletedTransfer] = []
        monitor.onCompletedTransfer = { transfers.append($0) }
        monitor.start()
        defer { monitor.stop() }

        let completed = downloads.appendingPathComponent("report.pdf")
        if destinationExists { try Data().write(to: completed) }
        let temporary = completed.appendingPathExtension("crdownload")
        let progress = Progress(totalUnitCount: 100)
        progress.kind = .file
        progress.fileOperationKind = .downloading
        progress.fileURL = completed
        progress.completedUnitCount = 40
        progress.publish()
        var isPublished = true
        defer { if isPublished { progress.unpublish() } }

        let deadline = ContinuousClock.now + .seconds(3)
        while monitor.snapshot?.fraction == nil && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(monitor.snapshot?.fraction == 0.4)
        try Data("partial".utf8).write(to: temporary)
        let identity = try #require(BrowserDownloadFileIdentity(url: temporary))
        monitor.handleFileEvent(
            at: temporary, fileID: identity.inode, renamed: false,
            runningBundleIdentifiers: ["com.google.Chrome"]
        )
        #expect(monitor.snapshots.count == 1)
        #expect(monitor.snapshot?.fraction == 0.4)
        #expect(monitor.snapshots.map(\.progressText) == ["40%"])

        if destinationExists { try FileManager.default.removeItem(at: completed) }
        try FileManager.default.moveItem(at: temporary, to: completed)
        monitor.handleFileEvent(at: completed, fileID: identity.inode, renamed: true)
        progress.completedUnitCount = 100
        progress.unpublish()
        isPublished = false
        let finishedDeadline = ContinuousClock.now + .seconds(3)
        while transfers.isEmpty && ContinuousClock.now < finishedDeadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(transfers.count == 1)
        #expect(transfers.first?.fileName == "report.pdf")
    }

    @Test(arguments: [false, true], [false, true])
    @MainActor
    func concurrentDownloadsKeepSeparateProgress(fileEventsFirst: Bool, secondProgressUnknown: Bool) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let monitor = BrowserDownloadMonitor(directories: [root], eventPaths: [], fileNameResolver: { _ in [:] })
        var transfers: [BrowserCompletedTransfer] = []
        monitor.onCompletedTransfer = { transfers.append($0) }
        monitor.start()
        defer { monitor.stop() }

        let completed = ["first.pdf", "second.pdf"].map { root.appendingPathComponent($0) }
        let temporary = completed.map { $0.appendingPathExtension("crdownload") }
        for url in completed { try Data().write(to: url) }
        for url in temporary { try Data("partial".utf8).write(to: url) }
        let identities = try temporary.map { try #require(BrowserDownloadFileIdentity(url: $0)) }
        let progresses = completed.enumerated().map { index, url in
            let progress = Progress(totalUnitCount: index == 1 && secondProgressUnknown ? 0 : 100)
            progress.kind = .file
            progress.fileOperationKind = .downloading
            progress.fileURL = url
            progress.completedUnitCount = index == 0 ? 40 : (secondProgressUnknown ? 0 : 75)
            return progress
        }

        func observeFiles() {
            for (url, identity) in zip(temporary, identities) {
                monitor.handleFileEvent(
                    at: url, fileID: identity.inode, renamed: false,
                    runningBundleIdentifiers: ["com.google.Chrome"]
                )
            }
        }

        if fileEventsFirst { observeFiles() }
        for progress in progresses { progress.publish() }
        defer { for progress in progresses { progress.unpublish() } }
        let deadline = ContinuousClock.now + .seconds(3)
        while (monitor.snapshots.count != 2 || !monitor.snapshots.contains(where: { $0.fraction == 0.4 }))
            && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        if !fileEventsFirst { observeFiles() }

        #expect(monitor.snapshots.count == 2)
        #expect(monitor.snapshots.filter { $0.fileName == "first.pdf" }.map(\.progressText) == ["40%"])
        #expect(monitor.snapshots.filter { $0.fileName == "second.pdf" }.map(\.progressText)
            == [secondProgressUnknown ? "…" : "75%"])
        #expect(transfers.isEmpty)

        monitor.stop()
        #expect(monitor.snapshots.isEmpty)
        #expect(monitor.snapshot == nil)
        #expect(transfers.isEmpty)
    }

    @Test(arguments: [false, true])
    @MainActor
    func staleFileIdentityAtSamePathDoesNotDuplicateDownload(staleEventFirst: Bool) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let temporary = root.appendingPathComponent("未确认 119006.crdownload")
        let old = root.appendingPathComponent("old")
        try Data("old".utf8).write(to: temporary)
        let staleIdentity = try #require(BrowserDownloadFileIdentity(url: temporary))
        try FileManager.default.moveItem(at: temporary, to: old)
        try Data("current".utf8).write(to: temporary)
        let identity = try #require(BrowserDownloadFileIdentity(url: temporary))
        #expect(identity != staleIdentity)
        let monitor = BrowserDownloadMonitor(directories: [root], eventPaths: [], fileNameResolver: { _ in [:] })
        monitor.start()
        defer { monitor.stop() }
        let progress = Progress(totalUnitCount: 100)
        progress.kind = .file
        progress.fileOperationKind = .downloading
        progress.fileURL = temporary
        progress.completedUnitCount = 20
        progress.publish()
        defer { progress.unpublish() }
        let deadline = ContinuousClock.now + .seconds(3)
        while monitor.snapshots.first?.progressText != "20%" && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        let identities = staleEventFirst ? [staleIdentity, identity] : [identity, staleIdentity]
        for eventIdentity in identities {
            monitor.handleFileEvent(at: temporary, fileID: eventIdentity.inode, renamed: true,
                                    runningBundleIdentifiers: ["com.google.Chrome"])
        }
        #expect(monitor.snapshots.map(\.progressText) == ["20%"])
        #expect(monitor.snapshots.map(\.fileName) == ["未确认 119006"])
        monitor.stop()
        #expect(monitor.snapshots.isEmpty)
    }

    @Test(arguments: [false, true], [false, true])
    @MainActor
    func lateProgressURLMergesTemporaryDownload(hasOtherDownload: Bool, initiallyLinked: Bool) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let monitor = BrowserDownloadMonitor(directories: [root], eventPaths: [], pollInterval: 0.01, fileNameResolver: { _ in [:] })
        var transfers: [BrowserCompletedTransfer] = []
        monitor.onCompletedTransfer = { transfers.append($0) }
        monitor.start()
        defer { monitor.stop() }

        let temporary = root.appendingPathComponent("未确认 737931.crdownload")
        let initial = initiallyLinked ? temporary.deletingPathExtension() : root.appendingPathComponent("initial.pdf")
        try Data().write(to: initial)
        let progress = Progress(totalUnitCount: 100)
        progress.kind = .file
        progress.fileOperationKind = .downloading
        progress.fileURL = initial
        progress.completedUnitCount = 11
        progress.publish()
        var isPublished = true
        defer { if isPublished { progress.unpublish() } }
        let publicationDeadline = ContinuousClock.now + .seconds(3)
        while !monitor.snapshots.contains(where: { $0.progressText == "11%" })
            && ContinuousClock.now < publicationDeadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(monitor.snapshots.map(\.progressText) == ["11%"])

        let files = hasOtherDownload ? [temporary, root.appendingPathComponent("other.crdownload")] : [temporary]
        for url in files {
            try Data("partial".utf8).write(to: url)
            let identity = try #require(BrowserDownloadFileIdentity(url: url))
            monitor.handleFileEvent(at: url, fileID: identity.inode, renamed: false,
                                    runningBundleIdentifiers: ["com.google.Chrome"])
        }
        progress.fileURL = temporary
        progress.completedUnitCount = 27
        let updateDeadline = ContinuousClock.now + .seconds(3)
        while !monitor.snapshots.contains(where: { $0.fileName == "未确认 737931" && $0.progressText == "27%" })
            && ContinuousClock.now < updateDeadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(monitor.snapshots.filter { $0.fileName == "未确认 737931" }.map(\.progressText) == ["27%"])
        #expect(monitor.snapshots.count == (hasOtherDownload ? 2 : 1))
        if hasOtherDownload {
            #expect(monitor.snapshots.filter { $0.fileName == "other" }.map(\.progressText) == ["…"])
        }
        let completed = root.appendingPathComponent("report.pdf")
        let identity = try #require(BrowserDownloadFileIdentity(url: temporary))
        try FileManager.default.moveItem(at: temporary, to: completed)
        if hasOtherDownload {
            monitor.handleFileEvent(at: completed, fileID: identity.inode, renamed: true)
            #expect(monitor.snapshots.map(\.fileName) == ["other"])
        }
        progress.completedUnitCount = 100
        progress.unpublish()
        isPublished = false
        let completionDeadline = ContinuousClock.now + .seconds(3)
        while transfers.isEmpty && ContinuousClock.now < completionDeadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(transfers.map(\.fileName) == ["report.pdf"])
        monitor.stop()
        #expect(monitor.snapshots.isEmpty)
    }

    @Test
    @MainActor
    func defaultFolderResolvesRenamedFileWhenFinalEventIsMissing() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let downloads = root.appendingPathComponent("Downloads", isDirectory: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let monitor = BrowserDownloadMonitor(directories: [downloads], eventPaths: [], fileNameResolver: { _ in [:] })
        var transfers: [BrowserCompletedTransfer] = []
        monitor.onCompletedTransfer = { transfers.append($0) }
        monitor.start()
        defer { monitor.stop() }

        let temporary = downloads.appendingPathComponent("Unconfirmed 456.crdownload")
        let completed = downloads.appendingPathComponent("image.jpeg")
        let progress = Progress(totalUnitCount: 100)
        progress.kind = .file
        progress.fileOperationKind = .downloading
        progress.fileURL = temporary
        progress.completedUnitCount = 40
        progress.publish()
        var isPublished = true
        defer { if isPublished { progress.unpublish() } }

        let deadline = ContinuousClock.now + .seconds(3)
        while monitor.snapshot == nil && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(monitor.snapshot != nil)
        try Data("partial".utf8).write(to: temporary)
        let identity = try #require(BrowserDownloadFileIdentity(url: temporary))
        monitor.handleFileEvent(
            at: temporary, fileID: identity.inode, renamed: false,
            runningBundleIdentifiers: ["com.google.Chrome"]
        )
        #expect(monitor.snapshots.count == 1)

        try FileManager.default.moveItem(at: temporary, to: completed)
        progress.completedUnitCount = 100
        progress.unpublish()
        isPublished = false
        let finishedDeadline = ContinuousClock.now + .seconds(3)
        while transfers.isEmpty && ContinuousClock.now < finishedDeadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(transfers.count == 1)
        #expect(transfers.first?.fileName == "image.jpeg")
    }

    @Test
    @MainActor
    func unknownProgressFinishesWhenFinalRenameEventIsMissing() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let downloads = root.appendingPathComponent("Downloads", isDirectory: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let monitor = BrowserDownloadMonitor(directories: [downloads], eventPaths: [], fileNameResolver: { _ in [:] })
        var transfers: [BrowserCompletedTransfer] = []
        monitor.onCompletedTransfer = { transfers.append($0) }
        monitor.start()
        defer { monitor.stop() }

        let temporary = downloads.appendingPathComponent("Unconfirmed 123.crdownload")
        let completed = downloads.appendingPathComponent("image.jpeg")
        try Data(repeating: 0x42, count: 25_000).write(to: temporary)
        let identity = try #require(BrowserDownloadFileIdentity(url: temporary))
        monitor.handleFileEvent(
            at: temporary, fileID: identity.inode, renamed: false,
            runningBundleIdentifiers: ["com.google.Chrome"]
        )
        #expect(monitor.snapshot?.progressText == "…")
        try FileManager.default.moveItem(at: temporary, to: completed)

        monitor.poll(at: Date())
        #expect(transfers.count == 1)
        #expect(transfers.first?.fileName == "image.jpeg")
        #expect(monitor.snapshot?.isFinished == true)
    }

    @Test(arguments: [false, true])
    @MainActor
    func missingTemporaryFileHidesStaleProgressAndKeepsLateCompletion(_ movedToChosenFolder: Bool) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let downloads = root.appendingPathComponent("Downloads", isDirectory: true)
        let chosen = root.appendingPathComponent("Chosen", isDirectory: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: chosen, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let monitor = BrowserDownloadMonitor(directories: [downloads], eventPaths: [], fileNameResolver: { _ in [:] })
        var transfers: [BrowserCompletedTransfer] = []
        monitor.onCompletedTransfer = { transfers.append($0) }
        monitor.start()
        defer { monitor.stop() }

        let temporary = downloads.appendingPathComponent("Unconfirmed 456.crdownload")
        let completed = chosen.appendingPathComponent("image.jpeg")
        try Data("partial".utf8).write(to: temporary)
        let identity = try #require(BrowserDownloadFileIdentity(url: temporary))
        monitor.handleFileEvent(
            at: temporary, fileID: identity.inode, renamed: false,
            runningBundleIdentifiers: ["com.google.Chrome"]
        )
        if movedToChosenFolder {
            try FileManager.default.moveItem(at: temporary, to: completed)
        } else {
            try FileManager.default.removeItem(at: temporary)
        }

        let firstPoll = Date()
        monitor.poll(at: firstPoll)
        #expect(monitor.snapshot?.isFinished == false)
        monitor.poll(at: firstPoll.addingTimeInterval(1))
        #expect(monitor.snapshot == nil)
        #expect(transfers.isEmpty)

        if movedToChosenFolder {
            monitor.handleFileEvent(at: completed, fileID: identity.inode, renamed: true)
            #expect(transfers.count == 1)
            #expect(transfers.first?.directoryURL == chosen)
        }
    }

    @Test
    @MainActor
    func curlPartFilesDoNotAppearAsFirefoxDownloads() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let folder = root.appendingPathComponent("X", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let monitor = BrowserDownloadMonitor(directories: [folder], eventPaths: [], fileNameResolver: { _ in [:] })
        var transfers: [BrowserCompletedTransfer] = []
        monitor.onCompletedTransfer = { transfers.append($0) }
        monitor.start()
        defer { monitor.stop() }

        let names = [
            "NbILohcrqU50300_2127352238595244516_1.mp4",
            "1A7jTZbsQH6xYqR_2127083133363253705_1.mp4",
        ]
        for name in names {
            let temporary = folder.appendingPathComponent(name).appendingPathExtension("part")
            try Data("partial".utf8).write(to: temporary)
            let identity = try #require(BrowserDownloadFileIdentity(url: temporary))
            monitor.handleFileEvent(
                at: temporary, fileID: identity.inode, renamed: false,
                runningBundleIdentifiers: ["org.mozilla.firefox"],
                writers: .inspected(browserBundleIdentifiers: [], hasOtherProcess: true)
            )
            let completed = temporary.deletingPathExtension()
            try FileManager.default.moveItem(at: temporary, to: completed)
            monitor.handleFileEvent(
                at: temporary, fileID: identity.inode, renamed: true,
                runningBundleIdentifiers: ["org.mozilla.firefox"],
                writers: .inspected(browserBundleIdentifiers: [], hasOtherProcess: true)
            )
            monitor.handleFileEvent(
                at: completed, fileID: identity.inode, renamed: true,
                runningBundleIdentifiers: ["org.mozilla.firefox"],
                writers: .inspected(browserBundleIdentifiers: [], hasOtherProcess: true)
            )
        }
        monitor.poll(at: Date())
        #expect(monitor.snapshots.isEmpty)
        #expect(transfers.isEmpty)
    }

    @Test
    @MainActor
    func partFileWithoutABrowserWriterIsDroppedWhenTheOpenerBecomesKnown() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let monitor = BrowserDownloadMonitor(directories: [root], eventPaths: [], fileNameResolver: { _ in [:] })
        monitor.start()
        defer { monitor.stop() }

        let temporary = root.appendingPathComponent("video.mp4.part")
        try Data("partial".utf8).write(to: temporary)
        let identity = try #require(BrowserDownloadFileIdentity(url: temporary))
        monitor.handleFileEvent(
            at: temporary, fileID: identity.inode, renamed: false,
            runningBundleIdentifiers: ["org.mozilla.firefox"],
            writers: .unknown
        )
        #expect(monitor.snapshot?.agent == .firefox)
        #expect(monitor.snapshot?.isFinished == false)

        monitor.handleFileEvent(
            at: temporary, fileID: identity.inode, renamed: false,
            runningBundleIdentifiers: ["org.mozilla.firefox"],
            writers: .inspected(browserBundleIdentifiers: [], hasOtherProcess: true)
        )
        #expect(monitor.snapshots.isEmpty)

        monitor.handleFileEvent(
            at: temporary, fileID: identity.inode, renamed: false,
            runningBundleIdentifiers: ["org.mozilla.firefox"],
            writers: .unknown
        )
        #expect(monitor.snapshot?.agent == .firefox)
        monitor.handleFileEvent(
            at: temporary, fileID: identity.inode, renamed: false,
            runningBundleIdentifiers: ["org.mozilla.firefox"],
            writers: .inspected(browserBundleIdentifiers: [], hasOtherProcess: false)
        )
        #expect(monitor.snapshot?.agent == .firefox)
        #expect(monitor.snapshot?.isFinished == false)
    }

    @Test
    @MainActor
    func missingPartFileDoesNotStartADownloadWhenTheWriterIsUnknown() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let monitor = BrowserDownloadMonitor(directories: [root], eventPaths: [], fileNameResolver: { _ in [:] })
        monitor.start()
        defer { monitor.stop() }

        let temporary = root.appendingPathComponent("video.mp4.part")
        try Data("partial".utf8).write(to: temporary)
        let identity = try #require(BrowserDownloadFileIdentity(url: temporary))
        try FileManager.default.removeItem(at: temporary)
        monitor.handleFileEvent(
            at: temporary, fileID: identity.inode, renamed: true,
            runningBundleIdentifiers: ["org.mozilla.firefox"],
            writers: .unknown
        )
        monitor.poll(at: Date().addingTimeInterval(1))
        #expect(monitor.snapshots.isEmpty)
    }

    @Test
    @MainActor
    func renamedPartFileFinishesFromTheOldPathEvent() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let monitor = BrowserDownloadMonitor(directories: [root], eventPaths: [], fileNameResolver: { _ in [:] })
        var transfers: [BrowserCompletedTransfer] = []
        monitor.onCompletedTransfer = { transfers.append($0) }
        monitor.start()
        defer { monitor.stop() }

        let temporary = root.appendingPathComponent("video.mp4.part")
        let completed = temporary.deletingPathExtension()
        try Data("partial".utf8).write(to: temporary)
        let identity = try #require(BrowserDownloadFileIdentity(url: temporary))
        monitor.handleFileEvent(
            at: temporary, fileID: identity.inode, renamed: false,
            runningBundleIdentifiers: ["org.mozilla.firefox"],
            writers: .inspected(browserBundleIdentifiers: ["org.mozilla.firefox"], hasOtherProcess: false)
        )
        #expect(monitor.snapshot?.agent == .firefox)
        #expect(monitor.snapshot?.isFinished == false)

        try FileManager.default.moveItem(at: temporary, to: completed)
        monitor.handleFileEvent(
            at: temporary, fileID: identity.inode, renamed: true,
            runningBundleIdentifiers: ["org.mozilla.firefox"],
            writers: .inspected(browserBundleIdentifiers: ["org.mozilla.firefox"], hasOtherProcess: false)
        )
        #expect(monitor.snapshot?.isFinished == true)
        #expect(monitor.snapshot?.fileName == "video.mp4")
        #expect(transfers.map(\.fileName) == ["video.mp4"])
    }

    @Test
    @MainActor
    func publishedProgressDoesNotKeepACardAfterTheTemporaryFileIsGone() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let downloads = root.appendingPathComponent("Downloads", isDirectory: true)
        let elsewhere = root.appendingPathComponent("Elsewhere", isDirectory: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: elsewhere, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let monitor = BrowserDownloadMonitor(directories: [downloads], eventPaths: [], fileNameResolver: { _ in [:] })
        monitor.start()
        defer { monitor.stop() }

        let completed = downloads.appendingPathComponent("report.pdf")
        let temporary = completed.appendingPathExtension("crdownload")
        try Data("done".utf8).write(to: completed)
        try Data("partial".utf8).write(to: temporary)
        let identity = try #require(BrowserDownloadFileIdentity(url: temporary))
        monitor.handleFileEvent(
            at: temporary, fileID: identity.inode, renamed: false,
            runningBundleIdentifiers: ["com.google.Chrome"]
        )
        let progress = Progress(totalUnitCount: 100)
        progress.kind = .file
        progress.fileOperationKind = .downloading
        progress.fileURL = completed
        progress.completedUnitCount = 40
        progress.publish()
        defer { progress.unpublish() }

        let deadline = ContinuousClock.now + .seconds(3)
        while (monitor.snapshot?.fraction ?? 0) < 0.4 && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(monitor.snapshots.count == 1)
        #expect((monitor.snapshot?.fraction ?? 0) >= 0.4)
        #expect(monitor.snapshot?.isFinished == false)

        try FileManager.default.moveItem(at: temporary, to: elsewhere.appendingPathComponent(temporary.lastPathComponent))
        let markedMissing = Date()
        monitor.poll(at: markedMissing)
        monitor.poll(at: markedMissing.addingTimeInterval(1))
        #expect(monitor.snapshots.first { !$0.isFinished } == nil)
        #expect(!progress.isFinished)
    }

    @Test
    @MainActor
    func publishedProgressWithoutAFileEventDismissesAfterItsTemporaryFileDisappears() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let downloads = root.appendingPathComponent("Downloads", isDirectory: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let monitor = BrowserDownloadMonitor(directories: [downloads], eventPaths: [], fileNameResolver: { _ in [:] })
        monitor.start()
        defer { monitor.stop() }

        let temporary = downloads.appendingPathComponent("video.mp4.crdownload")
        try Data("partial".utf8).write(to: temporary)
        let progress = Progress(totalUnitCount: 100)
        progress.kind = .file
        progress.fileOperationKind = .downloading
        progress.fileURL = temporary
        progress.completedUnitCount = 40
        progress.publish()
        defer { progress.unpublish() }

        let deadline = ContinuousClock.now + .seconds(3)
        while monitor.snapshot == nil && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(monitor.snapshot?.isFinished == false)

        try FileManager.default.removeItem(at: temporary)
        let markedMissing = Date()
        monitor.poll(at: markedMissing)
        monitor.poll(at: markedMissing.addingTimeInterval(1))
        #expect(monitor.snapshots.first { !$0.isFinished } == nil)
        #expect(!progress.isFinished)
    }

    @Test
    @MainActor
    func publishedCrdownloadRenameCompletesWithoutAFileEvent() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let downloads = root.appendingPathComponent("Downloads", isDirectory: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let monitor = BrowserDownloadMonitor(directories: [downloads], eventPaths: [], fileNameResolver: { _ in [:] })
        var transfers: [BrowserCompletedTransfer] = []
        monitor.onCompletedTransfer = { transfers.append($0) }
        monitor.start()
        defer { monitor.stop() }

        let temporary = downloads.appendingPathComponent("image.jpeg.crdownload")
        let completed = temporary.deletingPathExtension()
        try Data("partial".utf8).write(to: temporary)
        let progress = Progress(totalUnitCount: 100)
        progress.kind = .file
        progress.fileOperationKind = .downloading
        progress.fileURL = temporary
        progress.completedUnitCount = 40
        progress.publish()
        defer { progress.unpublish() }

        let deadline = ContinuousClock.now + .seconds(3)
        while monitor.snapshot == nil && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(monitor.snapshot?.isFinished == false)

        try FileManager.default.moveItem(at: temporary, to: completed)
        monitor.poll(at: Date())
        #expect(monitor.snapshot?.isFinished == true)
        #expect(monitor.snapshot?.fileName == "image.jpeg")
        #expect(transfers.map(\.fileName) == ["image.jpeg"])
        progress.completedUnitCount = 100
        progress.unpublish()
        #expect(transfers.map(\.fileName) == ["image.jpeg"])
    }

    @Test
    @MainActor
    func finalPathProgressFollowsItsTemporarySibling() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let downloads = root.appendingPathComponent("Downloads", isDirectory: true)
        let elsewhere = root.appendingPathComponent("Elsewhere", isDirectory: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: elsewhere, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let monitor = BrowserDownloadMonitor(directories: [downloads], eventPaths: [], fileNameResolver: { _ in [:] })
        var transfers: [BrowserCompletedTransfer] = []
        monitor.onCompletedTransfer = { transfers.append($0) }
        monitor.start()
        defer { monitor.stop() }

        let completed = downloads.appendingPathComponent("report.pdf")
        let temporary = completed.appendingPathExtension("crdownload")
        try Data("partial".utf8).write(to: temporary)
        let progress = Progress(totalUnitCount: 100)
        progress.kind = .file
        progress.fileOperationKind = .downloading
        progress.fileURL = completed
        progress.completedUnitCount = 40
        progress.publish()
        defer { progress.unpublish() }

        let deadline = ContinuousClock.now + .seconds(3)
        while (monitor.snapshot?.fraction ?? 0) < 0.4 && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(monitor.snapshot?.fileName == "report.pdf")
        #expect(monitor.snapshot?.isFinished == false)
        monitor.poll(at: Date())

        try FileManager.default.moveItem(at: temporary, to: elsewhere.appendingPathComponent(temporary.lastPathComponent))
        let markedMissing = Date()
        monitor.poll(at: markedMissing)
        monitor.poll(at: markedMissing.addingTimeInterval(1))
        #expect(monitor.snapshots.first { !$0.isFinished } == nil)
        #expect(transfers.isEmpty)
        #expect(!progress.isFinished)
    }

    @Test
    @MainActor
    func finalPathProgressCompletesWhenItsTemporarySiblingIsRenamed() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let downloads = root.appendingPathComponent("Downloads", isDirectory: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let monitor = BrowserDownloadMonitor(directories: [downloads], eventPaths: [], fileNameResolver: { _ in [:] })
        var transfers: [BrowserCompletedTransfer] = []
        monitor.onCompletedTransfer = { transfers.append($0) }
        monitor.start()
        defer { monitor.stop() }

        let completed = downloads.appendingPathComponent("report.pdf")
        let temporary = completed.appendingPathExtension("crdownload")
        try Data("partial".utf8).write(to: temporary)
        let progress = Progress(totalUnitCount: 100)
        progress.kind = .file
        progress.fileOperationKind = .downloading
        progress.fileURL = completed
        progress.completedUnitCount = 40
        progress.publish()
        defer { progress.unpublish() }

        let deadline = ContinuousClock.now + .seconds(3)
        while (monitor.snapshot?.fraction ?? 0) < 0.4 && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(monitor.snapshot?.isFinished == false)
        monitor.poll(at: Date())
        try FileManager.default.moveItem(at: temporary, to: completed)
        monitor.poll(at: Date())
        #expect(monitor.snapshot?.isFinished == true)
        #expect(monitor.snapshot?.fileName == "report.pdf")
        #expect(transfers.map(\.fileName) == ["report.pdf"])
        progress.completedUnitCount = 100
        progress.unpublish()
        #expect(transfers.map(\.fileName) == ["report.pdf"])
    }

    @Test
    @MainActor
    func finalPathProgressRemembersItsTemporarySiblingBeforeTheFirstPoll() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let downloads = root.appendingPathComponent("Downloads", isDirectory: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let monitor = BrowserDownloadMonitor(directories: [downloads], eventPaths: [], fileNameResolver: { _ in [:] })
        var transfers: [BrowserCompletedTransfer] = []
        monitor.onCompletedTransfer = { transfers.append($0) }
        monitor.start()
        defer { monitor.stop() }

        let completed = downloads.appendingPathComponent("report.pdf")
        let temporary = completed.appendingPathExtension("crdownload")
        try Data("partial".utf8).write(to: temporary)
        let progress = Progress(totalUnitCount: 100)
        progress.kind = .file
        progress.fileOperationKind = .downloading
        progress.fileURL = completed
        progress.completedUnitCount = 40
        progress.publish()
        defer { progress.unpublish() }

        let deadline = ContinuousClock.now + .seconds(3)
        while monitor.snapshot?.fraction != 0.4 && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(monitor.snapshot?.fraction == 0.4)
        #expect(monitor.snapshot?.isFinished == false)
        try FileManager.default.moveItem(at: temporary, to: completed)
        monitor.poll(at: Date())
        #expect(monitor.snapshot?.isFinished == true)
        #expect(transfers.map(\.fileName) == ["report.pdf"])
    }

    @Test
    @MainActor
    func aReplacementTemporaryFileDoesNotEraseTheRenamedDownload() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let downloads = root.appendingPathComponent("Downloads", isDirectory: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let monitor = BrowserDownloadMonitor(directories: [downloads], eventPaths: [], fileNameResolver: { _ in [:] })
        var transfers: [BrowserCompletedTransfer] = []
        monitor.onCompletedTransfer = { transfers.append($0) }
        monitor.start()
        defer { monitor.stop() }

        let temporary = downloads.appendingPathComponent("image.jpeg.crdownload")
        let completed = temporary.deletingPathExtension()
        try Data("original".utf8).write(to: temporary)
        let progress = Progress(totalUnitCount: 100)
        progress.kind = .file
        progress.fileOperationKind = .downloading
        progress.fileURL = temporary
        progress.completedUnitCount = 40
        progress.publish()
        defer { progress.unpublish() }

        let deadline = ContinuousClock.now + .seconds(3)
        while monitor.snapshot?.fraction != 0.4 && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(monitor.snapshot?.fraction == 0.4)
        #expect(monitor.snapshot?.isFinished == false)
        monitor.poll(at: Date())
        try FileManager.default.moveItem(at: temporary, to: completed)
        try Data("replacement".utf8).write(to: temporary)
        monitor.poll(at: Date())
        #expect(monitor.snapshot?.isFinished == true)
        #expect(monitor.snapshot?.fileName == "image.jpeg")
        #expect(transfers.map(\.fileName) == ["image.jpeg"])
        let replacement = try Data(contentsOf: temporary)
        #expect(replacement == Data("replacement".utf8))
    }

    @Test
    @MainActor
    func removedTemporaryFileDismissesEvenIfProgressStaysPublished() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let downloads = root.appendingPathComponent("Downloads", isDirectory: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let monitor = BrowserDownloadMonitor(directories: [downloads], eventPaths: [], fileNameResolver: { _ in [:] })
        monitor.start()
        defer { monitor.stop() }

        let temporary = downloads.appendingPathComponent("video.mp4.crdownload")
        try Data("partial".utf8).write(to: temporary)
        let identity = try #require(BrowserDownloadFileIdentity(url: temporary))
        monitor.handleFileEvent(
            at: temporary, fileID: identity.inode, renamed: false,
            runningBundleIdentifiers: ["com.google.Chrome"]
        )
        let progress = Progress(totalUnitCount: 100)
        progress.kind = .file
        progress.fileOperationKind = .downloading
        progress.fileURL = temporary
        progress.completedUnitCount = 40
        progress.publish()
        defer { progress.unpublish() }

        let deadline = ContinuousClock.now + .seconds(3)
        while (monitor.snapshot?.fraction ?? 0) < 0.4 && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect((monitor.snapshot?.fraction ?? 0) >= 0.4)

        try FileManager.default.removeItem(at: temporary)
        monitor.handleFileEvent(at: temporary, fileID: identity.inode, renamed: false, removed: true)
        #expect(monitor.snapshots.first { !$0.isFinished } == nil)
        #expect(!progress.isFinished)
    }

    @Test
    @MainActor
    func unrelatedPartSiblingCannotFinishPublishedProgress() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let completed = root.appendingPathComponent("report.pdf")
        let temporary = completed.appendingPathExtension("part")
        try Data("curl".utf8).write(to: temporary)
        let monitor = BrowserDownloadMonitor(
            directories: [root], eventPaths: [], fileNameResolver: { _ in [:] },
            fileWriterResolver: { _ in .inspected(browserBundleIdentifiers: [], hasOtherProcess: true) }
        )
        var transfers: [BrowserCompletedTransfer] = []
        monitor.onCompletedTransfer = { transfers.append($0) }
        monitor.start()
        defer { monitor.stop() }
        let progress = Progress(totalUnitCount: 100)
        progress.kind = .file
        progress.fileOperationKind = .downloading
        progress.fileURL = completed
        progress.completedUnitCount = 40
        progress.publish()
        defer { progress.unpublish() }
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(monitor.snapshots.isEmpty)
        try FileManager.default.moveItem(at: temporary, to: completed)
        monitor.poll(at: Date())
        #expect(monitor.snapshots.isEmpty)
        #expect(transfers.isEmpty)
        #expect(!progress.isFinished)
    }

    @Test(arguments: [false, true])
    @MainActor
    func hiddenPublishedDownloadStillCompletesAfterCopyAndDelete(_ removedEvent: Bool) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let completed = root.appendingPathComponent("report.pdf")
        let temporary = completed.appendingPathExtension("crdownload")
        try Data("download".utf8).write(to: temporary)
        let identity = try #require(BrowserDownloadFileIdentity(url: temporary))
        let monitor = BrowserDownloadMonitor(directories: [root], eventPaths: [], fileNameResolver: { _ in [:] })
        var transfers: [BrowserCompletedTransfer] = []
        monitor.onCompletedTransfer = { transfers.append($0) }
        monitor.start()
        defer { monitor.stop() }
        let progress = Progress(totalUnitCount: 100)
        progress.kind = .file
        progress.fileOperationKind = .downloading
        progress.fileURL = temporary
        progress.completedUnitCount = 40
        progress.publish()
        var isPublished = true
        defer { if isPublished { progress.unpublish() } }
        let deadline = ContinuousClock.now + .seconds(3)
        while monitor.snapshot == nil && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        monitor.handleFileEvent(at: temporary, fileID: identity.inode, renamed: false)
        try FileManager.default.copyItem(at: temporary, to: completed)
        try FileManager.default.removeItem(at: temporary)
        if removedEvent {
            monitor.handleFileEvent(at: temporary, fileID: identity.inode, renamed: false, removed: true)
        }
        let now = Date()
        monitor.poll(at: now)
        monitor.poll(at: now.addingTimeInterval(1))
        #expect(monitor.snapshot == nil)
        #expect(transfers.isEmpty)
        progress.fileURL = completed
        progress.completedUnitCount = 100
        progress.unpublish()
        isPublished = false
        let completionDeadline = ContinuousClock.now + .seconds(3)
        while transfers.isEmpty && ContinuousClock.now < completionDeadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(transfers.map(\.fileName) == ["report.pdf"])
        #expect(monitor.snapshot?.isFinished == true)
    }

    @Test
    @MainActor
    func progressKeepsFollowingAnIntermediateTemporaryRename() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let temporary = root.appendingPathComponent("Unconfirmed 123.crdownload")
        let renamed = root.appendingPathComponent("report.pdf.crdownload")
        try Data("partial".utf8).write(to: temporary)
        let identity = try #require(BrowserDownloadFileIdentity(url: temporary))
        let monitor = BrowserDownloadMonitor(directories: [root], eventPaths: [], fileNameResolver: { _ in [:] })
        monitor.start()
        defer { monitor.stop() }
        let progress = Progress(totalUnitCount: 100)
        progress.kind = .file
        progress.fileOperationKind = .downloading
        progress.fileURL = temporary
        progress.completedUnitCount = 40
        progress.publish()
        defer { progress.unpublish() }
        let deadline = ContinuousClock.now + .seconds(3)
        while monitor.snapshot == nil && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        monitor.handleFileEvent(at: temporary, fileID: identity.inode, renamed: false)
        try FileManager.default.moveItem(at: temporary, to: renamed)
        monitor.handleFileEvent(at: renamed, fileID: identity.inode, renamed: true)
        let now = Date()
        monitor.poll(at: now)
        monitor.poll(at: now.addingTimeInterval(1))
        #expect(monitor.snapshot?.fileName == "report.pdf")
        #expect(monitor.snapshot?.isFinished == false)
        #expect(monitor.snapshot?.fraction == 0.4)
    }

    @Test
    @MainActor
    func firefoxQuarantineCannotOverrideANonBrowserPartWriter() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let temporary = root.appendingPathComponent("report.pdf.part")
        try Data("curl".utf8).write(to: temporary)
        let marker = Data("0081;00000000;Firefox;".utf8)
        try #require(marker.withUnsafeBytes {
            setxattr(temporary.path, "com.apple.quarantine", $0.baseAddress, $0.count, 0, 0)
        } == 0)
        let identity = try #require(BrowserDownloadFileIdentity(url: temporary))
        let monitor = BrowserDownloadMonitor(directories: [root], eventPaths: [], fileNameResolver: { _ in [:] })
        monitor.start()
        defer { monitor.stop() }
        monitor.handleFileEvent(
            at: temporary, fileID: identity.inode, renamed: false,
            runningBundleIdentifiers: ["org.mozilla.firefox"],
            writers: .inspected(browserBundleIdentifiers: [], hasOtherProcess: true)
        )
        #expect(monitor.snapshots.isEmpty)
    }

    @Test
    @MainActor
    func registrationUsesTheTemporaryIdentityCapturedByTheCallback() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let temporary = root.appendingPathComponent("report.pdf.crdownload")
        let completed = temporary.deletingPathExtension()
        try Data("original".utf8).write(to: temporary)
        let progress = Progress(totalUnitCount: 100)
        progress.fileURL = temporary
        progress.completedUnitCount = 40
        let box = ProgressBox(progress)
        try FileManager.default.moveItem(at: temporary, to: completed)
        try Data("replacement".utf8).write(to: temporary)
        let monitor = BrowserDownloadMonitor(directories: [], eventPaths: [], fileNameResolver: { _ in [:] })
        var transfers: [BrowserCompletedTransfer] = []
        monitor.onCompletedTransfer = { transfers.append($0) }
        monitor.start()
        defer { monitor.stop() }
        monitor.register(token: UUID(), box: box, directory: root)
        monitor.poll(at: Date())
        #expect(monitor.snapshot?.isFinished == true)
        #expect(transfers.map(\.fileName) == ["report.pdf"])
        #expect(try Data(contentsOf: temporary) == Data("replacement".utf8))
    }

    @Test(arguments: [false, true])
    @MainActor
    func pendingWriterInspectionKeepsTheMainActorResponsiveAndRejectsStaleResults(_ restart: Bool) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let temporary = root.appendingPathComponent("report.pdf.part")
        try Data("download".utf8).write(to: temporary)
        let identity = try #require(BrowserDownloadFileIdentity(url: temporary))
        let gate = BrowserDownloadWriterGate()
        let monitor = BrowserDownloadMonitor(
            directories: [], eventPaths: [], fileNameResolver: { _ in [:] },
            fileWriterResolver: { _ in await gate.resolve() }
        )
        monitor.start()
        defer { monitor.stop() }
        for _ in 0..<3 {
            monitor.handleFileEvent(at: temporary, fileID: identity.inode, renamed: false)
        }
        #expect(await XCTWaiter.fulfillment(of: [gate.requested], timeout: 3) == .completed)
        #expect(await gate.count == 1)
        #expect(monitor.snapshots.isEmpty)
        if restart {
            monitor.stop()
            monitor.start()
        } else {
            try FileManager.default.moveItem(at: temporary, to: root.appendingPathComponent("retired"))
            try Data("replacement".utf8).write(to: temporary)
        }
        await gate.finish()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(monitor.snapshots.isEmpty)
    }

    @Test(arguments: [O_RDONLY, O_WRONLY, O_EVTONLY])
    func onlyWritableFileHandlesAreDownloadWriters(_ flags: Int32) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let temporary = root.appendingPathComponent("report.pdf.part")
        try Data("download".utf8).write(to: temporary)
        let descriptor = open(temporary.path, flags)
        try #require(descriptor >= 0)
        defer { close(descriptor) }
        let writers = await BrowserDownloadFileOpener.writersInBackground(ofFileAt: temporary)
        #expect(writers == .inspected(browserBundleIdentifiers: [], hasOtherProcess: flags == O_WRONLY))
    }

    @Test
    func closingUnrelatedFileDescriptorsDoesNotMakeWriterInspectionUnknown() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let temporary = root.appendingPathComponent("report.pdf.part")
        let unrelated = root.appendingPathComponent("unrelated.tmp")
        try Data("download".utf8).write(to: temporary)
        try Data("other".utf8).write(to: unrelated)
        let identity = try #require(BrowserDownloadFileIdentity(url: temporary))
        let descriptor = open(temporary.path, O_RDONLY)
        try #require(descriptor >= 0)
        defer { close(descriptor) }
        let stopped = OSAllocatedUnfairLock(initialState: false)
        let group = DispatchGroup()
        defer {
            stopped.withLock { $0 = true }
            group.wait()
        }
        for _ in 0..<2 {
            group.enter()
            DispatchQueue.global(qos: .userInitiated).async {
                defer { group.leave() }
                while !stopped.withLock({ $0 }) {
                    let fd = open(unrelated.path, O_RDONLY)
                    if fd >= 0 { close(fd) }
                }
            }
        }
        for _ in 0..<200 {
            #expect(BrowserDownloadFileOpener.hasWriteHandle(pid: getpid(), identity: identity) == false)
        }
    }

    @Test(arguments: [false, true])
    @MainActor
    func firefoxFinishesWhileInitialWriterInspectionIsPending(_ publishedProgress: Bool) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let temporary = root.appendingPathComponent("report.pdf.part")
        let completed = temporary.deletingPathExtension()
        try Data("download".utf8).write(to: temporary)
        let identity = try #require(BrowserDownloadFileIdentity(url: temporary))
        let gate = BrowserDownloadWriterGate()
        let delivered = XCTestExpectation(description: "Firefox completion delivered")
        let monitor = BrowserDownloadMonitor(
            directories: [root], eventPaths: [], fileNameResolver: { _ in [:] },
            fileWriterResolver: { _ in await gate.resolve() }
        )
        var transfers: [BrowserCompletedTransfer] = []
        monitor.onCompletedTransfer = { transfers.append($0); delivered.fulfill() }
        monitor.start()
        defer { monitor.stop() }
        let progress = Progress(totalUnitCount: 100)
        progress.kind = .file
        progress.fileURL = temporary
        progress.completedUnitCount = 40
        if publishedProgress { progress.publish() }
        var isPublished = publishedProgress
        defer { if isPublished { progress.unpublish() } }
        monitor.handleFileEvent(at: temporary, fileID: identity.inode, renamed: false)
        #expect(await XCTWaiter.fulfillment(of: [gate.requested], timeout: 3) == .completed)
        try FileManager.default.moveItem(at: temporary, to: completed)
        monitor.handleFileEvent(at: completed, fileID: identity.inode, renamed: true)
        if publishedProgress {
            progress.fileURL = completed
            progress.completedUnitCount = 100
            progress.unpublish()
            isPublished = false
        }
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(transfers.isEmpty)
        await gate.finish()
        #expect(await XCTWaiter.fulfillment(of: [delivered], timeout: 3) == .completed)
        #expect(transfers.map(\.fileName) == ["report.pdf"])
        #expect(monitor.snapshot?.isFinished == true)
    }

    @Test
    @MainActor
    func curlReusingTemporaryPathDoesNotDiscardHiddenFirefoxCompletion() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let temporary = root.appendingPathComponent("report.pdf.part")
        let completed = temporary.deletingPathExtension()
        try Data("Firefox".utf8).write(to: temporary)
        let identity = try #require(BrowserDownloadFileIdentity(url: temporary))
        let delivered = XCTestExpectation(description: "Original Firefox completion delivered")
        let monitor = BrowserDownloadMonitor(
            directories: [root], eventPaths: [], fileNameResolver: { _ in [:] },
            fileWriterResolver: { _ in .inspected(browserBundleIdentifiers: ["org.mozilla.firefox"], hasOtherProcess: false) }
        )
        var transfers: [BrowserCompletedTransfer] = []
        monitor.onCompletedTransfer = { transfers.append($0); delivered.fulfill() }
        monitor.start()
        defer { monitor.stop() }
        monitor.handleFileEvent(at: temporary, fileID: identity.inode, renamed: false,
                                writers: .inspected(browserBundleIdentifiers: ["org.mozilla.firefox"], hasOtherProcess: false))
        let progress = Progress(totalUnitCount: 100)
        progress.kind = .file
        progress.fileURL = temporary
        progress.completedUnitCount = 40
        progress.publish()
        var isPublished = true
        defer { if isPublished { progress.unpublish() } }
        let deadline = ContinuousClock.now + .seconds(3)
        while monitor.snapshot?.fraction != 0.4 && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        try FileManager.default.copyItem(at: temporary, to: completed)
        try FileManager.default.moveItem(at: temporary, to: root.appendingPathComponent("retired.part"))
        let now = Date()
        monitor.poll(at: now)
        monitor.poll(at: now.addingTimeInterval(1))
        #expect(monitor.snapshot == nil)
        try Data("curl".utf8).write(to: temporary)
        let replacement = try #require(BrowserDownloadFileIdentity(url: temporary))
        #expect(replacement != identity)
        monitor.handleFileEvent(at: temporary, fileID: replacement.inode, renamed: false,
                                writers: .inspected(browserBundleIdentifiers: [], hasOtherProcess: true))
        progress.fileURL = completed
        progress.completedUnitCount = 100
        progress.unpublish()
        isPublished = false
        #expect(await XCTWaiter.fulfillment(of: [delivered], timeout: 3) == .completed)
        #expect(transfers.map(\.fileName) == ["report.pdf"])
    }

    @Test
    @MainActor
    func crossFolderRenameOffersDestinationAndReleasesOldFolder() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let downloads = root.appendingPathComponent("Downloads", isDirectory: true)
        let first = root.appendingPathComponent("First", isDirectory: true)
        let chosen = root.appendingPathComponent("Chosen", isDirectory: true)
        for directory in [downloads, first, chosen] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        defer { try? FileManager.default.removeItem(at: root) }

        let monitor = BrowserDownloadMonitor(directories: [downloads], eventPaths: [], fileNameResolver: { _ in [:] })
        var transfers: [BrowserCompletedTransfer] = []
        monitor.onCompletedTransfer = { transfers.append($0) }
        monitor.start()
        defer { monitor.stop() }

        let temporary = first.appendingPathComponent("report.pdf.crdownload")
        let completed = chosen.appendingPathComponent("report.pdf")
        try Data("download".utf8).write(to: temporary)
        let identity = try #require(BrowserDownloadFileIdentity(url: temporary))
        monitor.handleFileEvent(
            at: temporary, fileID: identity.inode, renamed: false,
            runningBundleIdentifiers: ["com.google.Chrome"]
        )
        try FileManager.default.moveItem(at: temporary, to: completed)
        monitor.handleFileEvent(at: completed, fileID: identity.inode, renamed: true)
        #expect(transfers.first?.directoryURL.resolvingSymlinksInPath() == chosen.resolvingSymlinksInPath())

        let unrelated = Progress(totalUnitCount: 100)
        unrelated.kind = .file
        unrelated.fileOperationKind = .downloading
        unrelated.fileURL = first.appendingPathComponent("later.pdf")
        unrelated.completedUnitCount = 20
        unrelated.publish()
        defer { unrelated.unpublish() }
        try await Task.sleep(for: .milliseconds(300))
        #expect(monitor.snapshot?.isFinished == true)
        #expect(transfers.count == 1)
    }

    @Test(arguments: [Int64(9_990), 10_000])
    func cancelledProgressCannotCompleteATransfer(_ completed: Int64) {
        let progress = Progress(totalUnitCount: 10_000)
        progress.completedUnitCount = completed
        progress.cancel()
        #expect(!BrowserDownloadMonitor.completedSuccessfully(progress))
    }

    @Test
    func onlyFinishedProgressCompletesATransfer() {
        let progress = Progress(totalUnitCount: 10_000)
        progress.completedUnitCount = 9_990
        #expect(!BrowserDownloadMonitor.completedSuccessfully(progress))
        progress.completedUnitCount = 10_000
        #expect(BrowserDownloadMonitor.completedSuccessfully(progress))
    }

    @Test
    func staleCallbacksAreRejectedAfterStopAndRestart() {
        var lifecycle = BrowserDownloadMonitorLifecycle()
        let firstGeneration = lifecycle.start()
        #expect(lifecycle.accepts(firstGeneration))

        lifecycle.stop()
        #expect(!lifecycle.accepts(firstGeneration))

        let secondGeneration = lifecycle.start()
        #expect(!lifecycle.accepts(firstGeneration))
        #expect(lifecycle.accepts(secondGeneration))
    }

    @Test
    @MainActor
    func deallocatingStartedMonitorCancelsFinishedHold() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let downloads = root.appendingPathComponent("Downloads", isDirectory: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let holdStarted = XCTestExpectation(description: "Finished hold sleeper started")
        let holdCancelled = XCTestExpectation(description: "Finished hold task was cancelled on deinit")
        var transfers: [BrowserCompletedTransfer] = []
        weak var released: BrowserDownloadMonitor?

        do {
            let monitor = BrowserDownloadMonitor(
                directories: [downloads],
                eventPaths: [root],
                holdSleeper: { _ in
                    holdStarted.fulfill()
                    await withTaskCancellationHandler {
                        try? await Task.sleep(for: .seconds(60))
                    } onCancel: {
                        holdCancelled.fulfill()
                    }
                },
                fileNameResolver: { _ in [:] }
            )
            released = monitor
            monitor.onCompletedTransfer = { transfers.append($0) }
            monitor.start()

            let temporary = downloads.appendingPathComponent("report.pdf.crdownload")
            let completed = downloads.appendingPathComponent("report.pdf")
            try Data("download".utf8).write(to: temporary)
            let identity = try #require(BrowserDownloadFileIdentity(url: temporary))
            monitor.handleFileEvent(
                at: temporary, fileID: identity.inode, renamed: false,
                runningBundleIdentifiers: ["com.google.Chrome"]
            )
            try FileManager.default.moveItem(at: temporary, to: completed)
            monitor.handleFileEvent(at: completed, fileID: identity.inode, renamed: true)
            #expect(await XCTWaiter.fulfillment(of: [holdStarted], timeout: 3) == .completed)
            #expect(transfers.count == 1)
        }

        #expect(released == nil)
        #expect(await XCTWaiter.fulfillment(of: [holdCancelled], timeout: 3) == .completed)
    }

    @Test
    @MainActor
    func idleAndUnrelatedNonTempEventsSkipUnnecessaryFileStats() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        var eventIdentityCalls = 0
        var urlIdentityCalls = 0
        let monitor = BrowserDownloadMonitor(
            directories: [root],
            eventPaths: [],
            fileNameResolver: { _ in [:] },
            eventFileIdentityResolver: { url, fileID in
                eventIdentityCalls += 1
                guard fileID > 0 else { return nil }
                var metadata = stat()
                guard lstat(url.deletingLastPathComponent().path, &metadata) == 0 else { return nil }
                return BrowserDownloadFileIdentity(device: metadata.st_dev, inode: fileID)
            },
            urlFileIdentityResolver: { url in
                urlIdentityCalls += 1
                return BrowserDownloadFileIdentity(url: url)
            }
        )
        var transfers: [BrowserCompletedTransfer] = []
        monitor.onCompletedTransfer = { transfers.append($0) }
        monitor.start()
        defer { monitor.stop() }

        let unrelated = root.appendingPathComponent("notes.txt")
        let temporary = root.appendingPathComponent("report.pdf.crdownload")
        let completed = root.appendingPathComponent("report.pdf")
        try Data("notes".utf8).write(to: unrelated)
        try Data("download".utf8).write(to: temporary)
        let unrelatedIdentity = try #require(BrowserDownloadFileIdentity(url: unrelated))
        let downloadIdentity = try #require(BrowserDownloadFileIdentity(url: temporary))

        monitor.handleFileEvent(at: unrelated, fileID: unrelatedIdentity.inode, renamed: false)
        monitor.handleFileEvent(at: unrelated, fileID: unrelatedIdentity.inode, renamed: true)
        #expect(eventIdentityCalls == 0)
        #expect(urlIdentityCalls == 0)

        monitor.handleFileEvent(
            at: temporary, fileID: downloadIdentity.inode, renamed: false,
            runningBundleIdentifiers: ["com.google.Chrome"]
        )
        #expect(eventIdentityCalls == 1)
        #expect(monitor.snapshot?.agent == .chrome)

        monitor.handleFileEvent(at: unrelated, fileID: unrelatedIdentity.inode, renamed: false)
        #expect(eventIdentityCalls == 1)
        #expect(urlIdentityCalls == 0)

        monitor.handleFileEvent(at: unrelated, fileID: unrelatedIdentity.inode, renamed: true)
        #expect(eventIdentityCalls == 2)
        #expect(urlIdentityCalls == 0)

        try FileManager.default.moveItem(at: temporary, to: completed)
        monitor.handleFileEvent(at: completed, fileID: downloadIdentity.inode, renamed: true)
        #expect(eventIdentityCalls == 3)
        #expect(urlIdentityCalls == 1)
        #expect(transfers.map(\.fileName) == ["report.pdf"])
    }

    @Test
    @MainActor
    func activeFileWriterLookupSkipsUnrelatedRenamesAndCapturesMatchingFinalURL() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let lookupStarted = XCTestExpectation(description: "Writer lookup started")
        let gate = OSAllocatedUnfairLock<CheckedContinuation<BrowserDownloadFileWriters, Never>?>(initialState: nil)
        let eventIdentityCalls = OSAllocatedUnfairLock(initialState: 0)
        let urlIdentityCalls = OSAllocatedUnfairLock(initialState: 0)

        let monitor = BrowserDownloadMonitor(
            directories: [root],
            eventPaths: [],
            fileNameResolver: { _ in [:] },
            fileWriterResolver: { _ in
                await withCheckedContinuation { continuation in
                    gate.withLock { $0 = continuation }
                    lookupStarted.fulfill()
                }
            },
            eventFileIdentityResolver: { url, fileID in
                eventIdentityCalls.withLock { $0 += 1 }
                guard fileID > 0 else { return nil }
                var metadata = stat()
                guard lstat(url.deletingLastPathComponent().path, &metadata) == 0 else { return nil }
                return BrowserDownloadFileIdentity(device: metadata.st_dev, inode: fileID)
            },
            urlFileIdentityResolver: { url in
                urlIdentityCalls.withLock { $0 += 1 }
                return BrowserDownloadFileIdentity(url: url)
            }
        )
        let completedTransfer = XCTestExpectation(description: "Completed matching part download")
        var transfers: [BrowserCompletedTransfer] = []
        monitor.onCompletedTransfer = { transfer in
            transfers.append(transfer)
            completedTransfer.fulfill()
        }
        monitor.start()
        defer {
            gate.withLock { continuation in
                continuation?.resume(returning: .unknown)
                continuation = nil
            }
            monitor.stop()
        }

        let unrelated = root.appendingPathComponent("notes.txt")
        let temporary = root.appendingPathComponent("video.mp4.part")
        let completed = root.appendingPathComponent("video.mp4")
        try Data("notes".utf8).write(to: unrelated)
        try Data("partial".utf8).write(to: temporary)
        let unrelatedIdentity = try #require(BrowserDownloadFileIdentity(url: unrelated))
        let partIdentity = try #require(BrowserDownloadFileIdentity(url: temporary))

        monitor.handleFileEvent(
            at: temporary, fileID: partIdentity.inode, renamed: false,
            runningBundleIdentifiers: ["org.mozilla.firefox"],
            writers: nil
        )
        #expect(await XCTWaiter.fulfillment(of: [lookupStarted], timeout: 3) == .completed)
        let baselineEventCalls = eventIdentityCalls.withLock { $0 }
        let baselineURLCalls = urlIdentityCalls.withLock { $0 }

        monitor.handleFileEvent(at: unrelated, fileID: unrelatedIdentity.inode, renamed: true)
        #expect(eventIdentityCalls.withLock { $0 } == baselineEventCalls + 1)
        #expect(urlIdentityCalls.withLock { $0 } == baselineURLCalls)

        try FileManager.default.moveItem(at: temporary, to: completed)
        monitor.handleFileEvent(at: completed, fileID: partIdentity.inode, renamed: true)
        #expect(eventIdentityCalls.withLock { $0 } == baselineEventCalls + 2)
        #expect(urlIdentityCalls.withLock { $0 } == baselineURLCalls + 1)

        gate.withLock { continuation in
            continuation?.resume(
                returning: .inspected(browserBundleIdentifiers: ["org.mozilla.firefox"], hasOtherProcess: false)
            )
            continuation = nil
        }
        #expect(await XCTWaiter.fulfillment(of: [completedTransfer], timeout: 3) == .completed)
        #expect(transfers.map(\.fileName) == ["video.mp4"])
    }
}

struct BrowserDownloadFileNameMonitorTests {
    @Test(arguments: [false, true], [false, true])
    @MainActor
    func unconfirmedDownloadKeepsTargetNameAcrossProgressAndFileEvents(fileEventsFirst: Bool, currentChromeMetadata: Bool) async throws {
        let fixture = try BrowserDownloadHistoryFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let completed = fixture.temporaryURL.deletingLastPathComponent().appendingPathComponent("Cursor-darwin-arm64.dmg")
        var home = fixture.home
        var metadata: BrowserDownloadMetadataFixture?
        if currentChromeMetadata {
            let database = try BrowserDownloadMetadataFixture()
            metadata = database
            try database.write([.init(value: BrowserDownloadMetadataFixture.download(
                current: fixture.temporaryURL.path, target: completed.path
            ))])
            home = database.history.home
        } else {
            try fixture.insertDownload(targetPath: completed.path)
        }
        defer { if let metadata { try? FileManager.default.removeItem(at: metadata.history.root) } }
        try Data("partial".utf8).write(to: fixture.temporaryURL)
        let identity = try #require(BrowserDownloadFileIdentity(url: fixture.temporaryURL))
        let resolver = BrowserDownloadFileNameResolver(homeDirectory: home)
        let resolutions = FileNameResolutionCounter()
        let monitor = BrowserDownloadMonitor(
            directories: [fixture.temporaryURL.deletingLastPathComponent()], eventPaths: [],
            fileNameResolver: { downloads in
                await resolutions.record()
                return resolver.fileNames(for: downloads)
            }
        )
        var transfers: [BrowserCompletedTransfer] = []
        monitor.onCompletedTransfer = { transfers.append($0) }
        monitor.start()
        defer { monitor.stop() }
        let progress = Progress(totalUnitCount: 100)
        progress.kind = .file
        progress.fileOperationKind = .downloading
        progress.fileURL = fixture.temporaryURL
        progress.completedUnitCount = 40
        defer { progress.unpublish() }
        let observeFile = {
            monitor.handleFileEvent(
                at: fixture.temporaryURL, fileID: identity.inode, renamed: false,
                runningBundleIdentifiers: ["com.google.Chrome"]
            )
        }

        if fileEventsFirst {
            await expectSnapshots(monitor, matching: { $0.first?.fileName == completed.lastPathComponent }, perform: observeFile)
        }
        await expectSnapshots(monitor, matching: {
            $0.count == 1 && $0.first?.fileName == completed.lastPathComponent && $0.first?.progressText == "40%"
        }, perform: { progress.publish() })
        observeFile()
        #expect(monitor.snapshots.count == 1)
        #expect(monitor.snapshot?.fileName == "Cursor-darwin-arm64.dmg")
        #expect(monitor.snapshot?.progressText == "40%")
        #expect(transfers.isEmpty)

        await expectSnapshots(monitor, matching: {
            $0.first?.fileName == completed.lastPathComponent && $0.first?.progressText == "75%"
        }, perform: { progress.completedUnitCount = 75 })
        try FileManager.default.moveItem(at: fixture.temporaryURL, to: completed)
        monitor.handleFileEvent(at: completed, fileID: identity.inode, renamed: true)
        #expect(monitor.snapshot?.fileName == "Cursor-darwin-arm64.dmg")
        #expect(monitor.snapshot?.isFinished == true)
        #expect(transfers.count == 1)
        #expect(transfers.first?.directoryURL == completed.deletingLastPathComponent())
        #expect(await resolutions.count <= (fileEventsFirst ? 2 : 1), "Resolved names must stop repeated metadata reads")
    }

    @Test
    @MainActor
    func missingMetadataIsRetriedWithoutChangingProgress() async throws {
        let fixture = try BrowserDownloadHistoryFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        try Data("partial".utf8).write(to: fixture.temporaryURL)
        let resolver = BrowserDownloadFileNameResolver(homeDirectory: fixture.home)
        let attempted = XCTestExpectation(description: "First metadata lookup returned no name")
        let monitor = BrowserDownloadMonitor(
            directories: [fixture.temporaryURL.deletingLastPathComponent()], eventPaths: [],
            fileNameResolver: { downloads in
                let names = resolver.fileNames(for: downloads)
                if names.isEmpty { attempted.fulfill() }
                return names
            }
        )
        monitor.start()
        defer { monitor.stop() }
        let progress = Progress(totalUnitCount: 100)
        progress.kind = .file
        progress.fileOperationKind = .downloading
        progress.fileURL = fixture.temporaryURL
        progress.completedUnitCount = 40
        progress.publish()
        defer { progress.unpublish() }
        #expect(await XCTWaiter.fulfillment(of: [attempted], timeout: 3) == .completed)
        #expect(monitor.snapshot?.fileName == "未确认 156370")
        #expect(monitor.snapshot?.progressText == "40%")
        try fixture.insertDownload(targetPath: "/Downloads/Cursor-darwin-arm64.dmg")
        await expectSnapshots(monitor, matching: { $0.first?.fileName == "Cursor-darwin-arm64.dmg" }, perform: {})
        #expect(monitor.snapshot?.progressText == "40%")
    }

    @Test(arguments: [false, true])
    @MainActor
    func lateMetadataCannotReplaceAFinishedOrStoppedDownload(stop: Bool) async throws {
        let fixture = try BrowserDownloadHistoryFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        try Data("partial".utf8).write(to: fixture.temporaryURL)
        let identity = try #require(BrowserDownloadFileIdentity(url: fixture.temporaryURL))
        let gate = FileNameResolutionGate()
        let monitor = BrowserDownloadMonitor(
            directories: [], eventPaths: [],
            fileNameResolver: { downloads in await gate.resolve(downloads) }
        )
        monitor.start()
        defer { monitor.stop() }
        monitor.handleFileEvent(
            at: fixture.temporaryURL, fileID: identity.inode, renamed: false,
            runningBundleIdentifiers: ["com.google.Chrome"]
        )
        #expect(await XCTWaiter.fulfillment(of: [gate.requested], timeout: 3) == .completed)
        let completed = fixture.temporaryURL.deletingLastPathComponent().appendingPathComponent("actual.dmg")
        if stop {
            monitor.stop()
        } else {
            try FileManager.default.moveItem(at: fixture.temporaryURL, to: completed)
            monitor.handleFileEvent(at: completed, fileID: identity.inode, renamed: true)
        }
        await gate.finish(with: [fixture.temporaryURL: "stale.dmg"])
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(monitor.snapshot?.fileName == (stop ? nil : "actual.dmg"))
        #expect(monitor.snapshot?.isFinished == (stop ? nil : true))
    }

    @Test
    @MainActor
    func slowLookupDoesNotDuplicateWorkOrOverwriteARestartedDownload() async throws {
        let fixture = try BrowserDownloadHistoryFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        try Data("partial".utf8).write(to: fixture.temporaryURL)
        let identity = try #require(BrowserDownloadFileIdentity(url: fixture.temporaryURL))
        let gate = FileNameResolutionGate()
        let monitor = BrowserDownloadMonitor(
            directories: [fixture.temporaryURL.deletingLastPathComponent()], eventPaths: [],
            fileNameResolver: { downloads in await gate.resolve(downloads) }
        )
        monitor.start()
        defer { monitor.stop() }
        monitor.handleFileEvent(
            at: fixture.temporaryURL, fileID: identity.inode, renamed: false,
            runningBundleIdentifiers: ["com.google.Chrome"]
        )
        #expect(await XCTWaiter.fulfillment(of: [gate.requested], timeout: 3) == .completed)
        let progress = Progress(totalUnitCount: 100)
        progress.kind = .file
        progress.fileOperationKind = .downloading
        progress.fileURL = fixture.temporaryURL
        progress.completedUnitCount = 40
        progress.publish()
        defer { progress.unpublish() }
        await expectSnapshots(monitor, matching: { $0.first?.progressText == "40%" }, perform: {})
        await expectSnapshots(monitor, matching: { $0.first?.progressText == "75%" }, perform: { progress.completedUnitCount = 75 })
        #expect(await gate.requestCount == 1, "Polling must keep one metadata lookup in flight")

        monitor.stop()
        monitor.start()
        await expectSnapshots(monitor, matching: { $0.first?.progressText == "75%" }, perform: {})
        #expect(await XCTWaiter.fulfillment(of: [gate.secondRequested], timeout: 3) == .completed)
        let currentID = try #require(monitor.snapshot?.id)
        await gate.finish(with: [fixture.temporaryURL: "stale.dmg"])
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(monitor.snapshot?.id == currentID)
        #expect(monitor.snapshot?.fileName == "未确认 156370")
        #expect(await XCTWaiter.fulfillment(of: [gate.unexpectedRequest], timeout: 0.8) == .completed)
        #expect(await gate.requestCount == 2, "Restarting must allow a new lookup")
        await gate.finish(with: [fixture.temporaryURL: "current.dmg"])
        await expectSnapshots(monitor, matching: { $0.first?.fileName == "current.dmg" }, perform: {})
        await gate.finishAll()
    }

    @Test
    @MainActor
    func namedTemporaryFileDoesNotQueryBrowserMetadata() async throws {
        let fixture = try BrowserDownloadHistoryFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let temporary = fixture.temporaryURL.deletingLastPathComponent().appendingPathComponent("Cursor.dmg.crdownload")
        try Data("partial".utf8).write(to: temporary)
        let resolutions = FileNameResolutionCounter()
        let monitor = BrowserDownloadMonitor(
            directories: [temporary.deletingLastPathComponent()], eventPaths: [],
            fileNameResolver: { _ in await resolutions.record(); return [:] }
        )
        monitor.start()
        defer { monitor.stop() }
        let progress = Progress(totalUnitCount: 100)
        progress.kind = .file
        progress.fileOperationKind = .downloading
        progress.fileURL = temporary
        progress.completedUnitCount = 40
        progress.publish()
        defer { progress.unpublish() }
        await expectSnapshots(monitor, matching: { $0.first?.progressText == "40%" }, perform: {})
        await expectSnapshots(monitor, matching: { $0.first?.progressText == "75%" }, perform: { progress.completedUnitCount = 75 })
        #expect(monitor.snapshot?.fileName == "Cursor.dmg")
        #expect(await resolutions.count == 0, "A usable filename must not trigger browser metadata reads")
    }

    @Test(arguments: [false, true])
    @MainActor
    func changedPublishedURLCanResolveMetadata(replacementExists: Bool) async throws {
        let fixture = try BrowserDownloadHistoryFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let temporary = fixture.temporaryURL
        let directory = temporary.deletingLastPathComponent()
        let original = directory.appendingPathComponent("original.dmg.crdownload")
        try Data("original".utf8).write(to: original)
        let monitor = BrowserDownloadMonitor(
            directories: [directory], eventPaths: [],
            fileNameResolver: { downloads in downloads[temporary] != nil ? [temporary: "resolved.dmg"] : [:] }
        )
        monitor.start()
        defer { monitor.stop() }

        let progress = Progress(totalUnitCount: 100)
        progress.kind = .file
        progress.fileOperationKind = .downloading
        progress.fileURL = original
        progress.completedUnitCount = 40
        defer { progress.unpublish() }
        await expectSnapshots(monitor, matching: { $0.first?.fileName == "original.dmg" }, perform: { progress.publish() })
        let token = try #require(monitor.snapshot?.id)
        if replacementExists {
            try Data("previous download".utf8).write(to: temporary)
            let previous = try #require(BrowserDownloadFileIdentity(url: temporary))
            monitor.handleFileEvent(
                at: temporary, fileID: previous.inode, renamed: false,
                runningBundleIdentifiers: ["com.google.Chrome"]
            )
            let retired = directory.appendingPathComponent("Retired", isDirectory: true)
            try FileManager.default.createDirectory(at: retired, withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: temporary, to: retired.appendingPathComponent(temporary.lastPathComponent))
            try Data("replacement".utf8).write(to: temporary)
            let replacement = try #require(BrowserDownloadFileIdentity(url: temporary))
            #expect(replacement != previous)
        }
        await expectSnapshots(
            monitor,
            matching: { $0.contains { $0.id == token && $0.fileName == "resolved.dmg" } },
            perform: { progress.fileURL = temporary }
        )
        #expect(monitor.snapshots.first { $0.id == token }?.progressText == "40%")
    }

    @Test
    @MainActor
    func lateMetadataCannotOverwriteANewTemporaryPathForTheSameDownload() async throws {
        let fixture = try BrowserDownloadHistoryFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        try Data("partial".utf8).write(to: fixture.temporaryURL)
        let identity = try #require(BrowserDownloadFileIdentity(url: fixture.temporaryURL))
        let gate = FileNameResolutionGate()
        let monitor = BrowserDownloadMonitor(
            directories: [], eventPaths: [],
            fileNameResolver: { downloads in await gate.resolve(downloads) }
        )
        monitor.start()
        defer { monitor.stop() }
        monitor.handleFileEvent(
            at: fixture.temporaryURL, fileID: identity.inode, renamed: false,
            runningBundleIdentifiers: ["com.google.Chrome"]
        )
        #expect(await XCTWaiter.fulfillment(of: [gate.requested], timeout: 3) == .completed)
        let token = try #require(monitor.snapshot?.id)
        let renamed = fixture.temporaryURL.deletingLastPathComponent().appendingPathComponent("renamed.dmg.crdownload")
        try FileManager.default.moveItem(at: fixture.temporaryURL, to: renamed)
        monitor.handleFileEvent(
            at: renamed, fileID: identity.inode, renamed: true,
            runningBundleIdentifiers: ["com.google.Chrome"]
        )
        await gate.finish(with: [fixture.temporaryURL: "stale.dmg"])
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        #expect(monitor.snapshot?.id == token)
        #expect(monitor.snapshot?.fileName == "renamed.dmg")
        #expect(monitor.snapshot?.isFinished == false)
    }

    @Test
    @MainActor
    func lateMetadataCannotNameAReusedTemporaryPath() async throws {
        let fixture = try BrowserDownloadHistoryFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let temporary = fixture.temporaryURL
        let replacement = temporary.deletingLastPathComponent().appendingPathComponent("replacement")
        try Data("old".utf8).write(to: temporary)
        try Data("new".utf8).write(to: replacement)
        let oldIdentity = try #require(BrowserDownloadFileIdentity(url: temporary))
        let newIdentity = try #require(BrowserDownloadFileIdentity(url: replacement))
        let gate = FileNameResolutionGate()
        let monitor = BrowserDownloadMonitor(
            directories: [], eventPaths: [],
            fileNameResolver: { downloads in await gate.resolve(downloads) }
        )
        monitor.start()
        defer { monitor.stop() }
        monitor.handleFileEvent(
            at: temporary, fileID: oldIdentity.inode, renamed: false,
            runningBundleIdentifiers: ["com.google.Chrome"]
        )
        try #require(await XCTWaiter.fulfillment(of: [gate.requested], timeout: 3) == .completed)

        try FileManager.default.removeItem(at: temporary)
        try FileManager.default.moveItem(at: replacement, to: temporary)
        monitor.handleFileEvent(
            at: temporary, fileID: newIdentity.inode, renamed: false,
            runningBundleIdentifiers: ["com.microsoft.edgemac"]
        )
        var displayedStaleName = false
        let observation = monitor.$snapshots.sink { snapshots in
            displayedStaleName = displayedStaleName || snapshots.contains { $0.fileName == "stale.dmg" }
        }
        await gate.finish(with: [temporary: "stale.dmg"])
        try #require(await XCTWaiter.fulfillment(of: [gate.secondRequested], timeout: 3) == .completed)
        await gate.finish(with: [temporary: "current.dmg"])
        await expectSnapshots(monitor, matching: { snapshots in
            snapshots.contains { $0.agent == .edge && $0.fileName == "current.dmg" }
        }, perform: {})
        #expect(!displayedStaleName)
        withExtendedLifetime(observation) {}
    }

    @Test
    @MainActor
    func unresolvedMetadataThrottlesRepeatedPollsInsteadOfRunningEveryTick() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let unresolved = root.appendingPathComponent("Unconfirmed 1.crdownload")
        let first = root.appendingPathComponent("Unconfirmed 2.crdownload")
        let second = root.appendingPathComponent("Unconfirmed 3.crdownload")
        let gate = FileNameResolutionGate()
        let monitor = BrowserDownloadMonitor(
            directories: [],
            eventPaths: [],
            pollInterval: 60,
            fileNameResolver: { downloads in await gate.resolve(downloads) }
        )
        monitor.start()
        defer { monitor.stop() }

        func observe(_ url: URL) throws {
            try Data("partial".utf8).write(to: url)
            let identity = try #require(BrowserDownloadFileIdentity(url: url))
            monitor.handleFileEvent(
                at: url, fileID: identity.inode, renamed: false,
                runningBundleIdentifiers: ["com.google.Chrome"]
            )
        }

        let start = Date()
        try observe(unresolved)
        try observe(first)
        monitor.poll(at: start)
        try #require(await XCTWaiter.fulfillment(of: [gate.requested], timeout: 3) == .completed)
        #expect(await gate.requests.last == [unresolved: .chrome, first: .chrome])
        await gate.finish(with: [first: "first.dmg"])
        await expectSnapshots(monitor, matching: { $0.contains { $0.fileName == "first.dmg" } }, perform: {})

        try observe(second)
        monitor.poll(at: start.addingTimeInterval(0.25))
        try #require(await XCTWaiter.fulfillment(of: [gate.secondRequested], timeout: 3) == .completed)
        #expect(await gate.requests.last == [second: .chrome])
        await gate.finish(with: [second: "second.dmg"])
        await expectSnapshots(monitor, matching: { $0.contains { $0.fileName == "second.dmg" } }, perform: {})

        monitor.poll(at: start.addingTimeInterval(1))
        try #require(await XCTWaiter.fulfillment(of: [gate.thirdRequested], timeout: 3) == .completed)
        #expect(await gate.requests.last == [unresolved: .chrome])
        await gate.finish(with: [unresolved: "resolved.dmg"])
        await expectSnapshots(monitor, matching: { $0.contains { $0.fileName == "resolved.dmg" } }, perform: {})
    }

    @Test(arguments: [false, true])
    @MainActor
    func stoppingOrDeallocatingMonitorCancelsInFlightLookup(stop: Bool) async throws {
        let fixture = try BrowserDownloadHistoryFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        try Data("partial".utf8).write(to: fixture.temporaryURL)
        let identity = try #require(BrowserDownloadFileIdentity(url: fixture.temporaryURL))
        let started = XCTestExpectation(description: "Metadata lookup started")
        let cancelled = XCTestExpectation(description: "Metadata lookup task was cancelled")
        var monitor: BrowserDownloadMonitor? = BrowserDownloadMonitor(
            directories: [], eventPaths: [],
            fileNameResolver: { _ in
                await withTaskCancellationHandler {
                    started.fulfill()
                    try? await Task.sleep(for: .seconds(10))
                } onCancel: {
                    cancelled.fulfill()
                }
                return [:]
            }
        )
        weak var released: BrowserDownloadMonitor?
        released = monitor
        monitor?.start()
        monitor?.handleFileEvent(
            at: fixture.temporaryURL, fileID: identity.inode, renamed: false,
            runningBundleIdentifiers: ["com.google.Chrome"]
        )
        #expect(await XCTWaiter.fulfillment(of: [started], timeout: 3) == .completed)

        if stop {
            monitor?.stop()
        } else {
            monitor = nil
            #expect(released == nil)
        }
        #expect(await XCTWaiter.fulfillment(of: [cancelled], timeout: 3) == .completed)
    }

    @MainActor
    private func expectSnapshots(
        _ monitor: BrowserDownloadMonitor,
        matching predicate: @escaping ([BrowserDownloadSnapshot]) -> Bool,
        perform: () -> Void
    ) async {
        let updated = XCTestExpectation(description: "Download snapshots match the expected name and progress")
        let observation = monitor.$snapshots.filter(predicate).prefix(1).sink { _ in updated.fulfill() }
        perform()
        #expect(await XCTWaiter.fulfillment(of: [updated], timeout: 3) == .completed)
        withExtendedLifetime(observation) {}
    }
}

private actor FileNameResolutionGate {
    nonisolated let requested = XCTestExpectation(description: "Metadata lookup is suspended")
    nonisolated let secondRequested = XCTestExpectation(description: "Restarted metadata lookup is suspended")
    nonisolated let thirdRequested = XCTestExpectation(description: "Third metadata lookup is suspended")
    nonisolated let unexpectedRequest: XCTestExpectation = {
        let expectation = XCTestExpectation(description: "No third lookup may run while the second is suspended")
        expectation.isInverted = true
        return expectation
    }()
    private var continuations: [CheckedContinuation<[URL: String], Never>] = []
    private(set) var requests: [[URL: BrowserDownloadAgent]] = []
    var requestCount: Int { requests.count }

    func resolve(_ downloads: [URL: BrowserDownloadAgent]) async -> [URL: String] {
        await withCheckedContinuation { continuation in
            continuations.append(continuation)
            requests.append(downloads)
            requested.fulfill()
            if requestCount == 2 { secondRequested.fulfill() }
            if requestCount == 3 { thirdRequested.fulfill() }
            if requestCount > 2 { unexpectedRequest.fulfill() }
        }
    }

    func finish(with names: [URL: String]) {
        continuations.removeFirst().resume(returning: names)
    }

    func finishAll() {
        for continuation in continuations { continuation.resume(returning: [:]) }
        continuations.removeAll()
    }
}

private actor FileNameResolutionCounter {
    private(set) var count = 0

    func record() { count += 1 }
}

private actor BrowserDownloadWriterGate {
    nonisolated let requested = XCTestExpectation(description: "writer inspection started")
    private var continuation: CheckedContinuation<BrowserDownloadFileWriters, Never>?
    private(set) var count = 0

    func resolve() async -> BrowserDownloadFileWriters {
        count += 1
        return await withCheckedContinuation {
            continuation = $0
            requested.fulfill()
        }
    }

    func finish() {
        continuation?.resume(returning: .inspected(browserBundleIdentifiers: ["org.mozilla.firefox"], hasOtherProcess: false))
        continuation = nil
    }
}

struct BrowserDownloadSnapshotTests {
    private func snapshot(
        fraction: Double?,
        isFinished: Bool = false
    ) -> BrowserDownloadSnapshot {
        BrowserDownloadSnapshot(
            agent: .chrome,
            fileName: "report.pdf",
            fraction: fraction,
            isFinished: isFinished
        )
    }

    /// Cap in-progress progress at 99%; reserve 100% for the completed checkmark.
    @Test
    func progressTextCapsAtNinetyNineWhileDownloading() {
        #expect(snapshot(fraction: 0.723).progressText == "72%")
        #expect(snapshot(fraction: 0.9999).progressText == "99%")
        #expect(snapshot(fraction: 1).progressText == "99%")
        #expect(snapshot(fraction: 1, isFinished: true).progressText == "100%")
    }

    @Test
    func progressTextFallsBackWhenTotalSizeUnknown() {
        #expect(snapshot(fraction: nil).progressText == "…")
        #expect(snapshot(fraction: nil, isFinished: true).progressText == "100%")
    }

    @Test
    func fractionIsClampedIntoUnitRange() {
        #expect(snapshot(fraction: -0.5).fraction == 0)
        #expect(snapshot(fraction: 1.5).fraction == 1)
    }

    @Test
    func nonFiniteFractionFallsBackToUnknownProgress() {
        for fraction in [Double.nan, Double.infinity, -Double.infinity] {
            let value = snapshot(fraction: fraction)
            #expect(value.fraction == nil)
            #expect(value.progressText == "…")
        }

        var mutated = snapshot(fraction: 0.5)
        mutated.fraction = .nan
        #expect(mutated.progressText == "…")
    }

    /// Progress jitter within the same integer percent must not refresh the Dynamic Island.
    @Test
    func displayKeyIgnoresSubPercentChanges() {
        #expect(snapshot(fraction: 0.7201).displayKey == snapshot(fraction: 0.7299).displayKey)
        #expect(snapshot(fraction: 0.72).displayKey != snapshot(fraction: 0.73).displayKey)
        #expect(
            snapshot(fraction: 1).displayKey != snapshot(fraction: 1, isFinished: true).displayKey
        )
    }
}

struct BrowserDownloadFileURLPolicyTests {
    @Test
    func airDropKeepsTheURLCapturedForEachPublishedItem() {
        let first = URL(fileURLWithPath: "/Users/test/Downloads/first.bin")
        let second = URL(fileURLWithPath: "/Users/test/Downloads/second.bin")

        #expect(
            !BrowserDownloadMonitor.shouldReplacePublishedFileURL(
                first,
                with: second,
                agent: .airDrop
            )
        )
        #expect(
            BrowserDownloadMonitor.shouldReplacePublishedFileURL(
                nil,
                with: first,
                agent: .airDrop
            )
        )
    }

    @Test
    func browserCanAdoptALaterPublishedURL() {
        let first = URL(fileURLWithPath: "/Users/test/Downloads/report.pdf")
        let temporary = first.appendingPathExtension("crdownload")

        #expect(
            BrowserDownloadMonitor.shouldReplacePublishedFileURL(
                first,
                with: temporary,
                agent: .chrome
            )
        )
        #expect(
            !BrowserDownloadMonitor.shouldReplacePublishedFileURL(
                first,
                with: first,
                agent: .chrome
            )
        )
    }
}

struct BrowserDownloadTrackerTests {
    private func entry(
        agent: BrowserDownloadAgent? = .chrome,
        fileName: String = "report.pdf",
        fraction: Double? = 0,
        startedAt: Date = Date()
    ) -> BrowserDownloadTracker.Entry {
        BrowserDownloadTracker.Entry(
            fileURL: URL(fileURLWithPath: "/Users/x/Downloads/\(fileName)"),
            agent: agent,
            fileName: fileName,
            fraction: fraction,
            startedAt: startedAt
        )
    }

    @Test
    func snapshotIsNilWithoutEntries() {
        let tracker = BrowserDownloadTracker()
        #expect(tracker.snapshot == nil)
    }

    @Test
    func activeEntryReportsProgressAndUnfinishedState() {
        var tracker = BrowserDownloadTracker()
        let token = UUID()
        tracker.insert(token: token, entry: entry())
        tracker.update(token: token, fraction: 0.42)

        #expect(tracker.snapshot?.fraction == 0.42)
        #expect(tracker.snapshot?.isFinished == false)
        #expect(tracker.snapshot?.progressText == "42%")
        #expect(tracker.snapshot?.agent == .chrome)
    }

    /// Intermediate files may land after progress is published; the source agent must be backfillable.
    @Test
    func agentCanBeResolvedAfterInsertion() {
        var tracker = BrowserDownloadTracker()
        let token = UUID()
        tracker.insert(token: token, entry: entry(agent: nil))
        #expect(tracker.snapshot?.agent == nil)

        tracker.update(token: token, agent: .safari)
        #expect(tracker.snapshot?.agent == .safari)
    }

    @Test
    func agentUpdateWithNilKeepsPreviouslyResolvedAgent() {
        var tracker = BrowserDownloadTracker()
        let token = UUID()
        tracker.insert(token: token, entry: entry(agent: .edge))
        tracker.update(token: token, agent: nil)

        #expect(tracker.snapshot?.agent == .edge)
    }

    @Test
    func successfulFinishHoldsCompletedSnapshot() {
        var tracker = BrowserDownloadTracker()
        let token = UUID()
        tracker.insert(token: token, entry: entry())

        let held = tracker.finish(token: token, succeeded: true)
        #expect(held)
        #expect(tracker.entries.isEmpty)
        #expect(tracker.snapshot?.isFinished == true)
        #expect(tracker.snapshot?.progressText == "100%")

        tracker.clearFinishedHold()
        #expect(tracker.snapshot == nil)
    }

    /// Cancel or failure shows no checkmark and disappears immediately.
    @Test
    func failedFinishLeavesNothingToDisplay() {
        var tracker = BrowserDownloadTracker()
        let token = UUID()
        tracker.insert(token: token, entry: entry())

        let held = tracker.finish(token: token, succeeded: false)
        #expect(held == false)
        #expect(tracker.snapshot == nil)
    }

    @Test
    func finishingUnknownTokenReportsNoHold() {
        var tracker = BrowserDownloadTracker()
        let held = tracker.finish(token: UUID(), succeeded: true)
        #expect(held == false)
        #expect(tracker.snapshot == nil)
    }

    /// Concurrent downloads preserve every item for the expanded dashboard and average progress for the compact island.
    @Test
    func concurrentDownloadsExposeItemsAndAverageProgress() {
        var tracker = BrowserDownloadTracker()
        let chrome = UUID()
        let safari = UUID()
        tracker.insert(
            token: chrome,
            entry: entry(
                agent: .chrome,
                fileName: "report.zip",
                fraction: 0.2,
                startedAt: Date(timeIntervalSince1970: 100)
            )
        )
        tracker.insert(
            token: safari,
            entry: entry(
                agent: .safari,
                fileName: "archive.dmg",
                fraction: 0.8,
                startedAt: Date(timeIntervalSince1970: 200)
            )
        )

        #expect(tracker.snapshots.map(\.id) == [safari, chrome])
        #expect(tracker.snapshots.map(\.agent) == [.safari, .chrome])
        #expect(tracker.snapshots.map(\.fileName) == ["archive.dmg", "report.zip"])
        #expect(tracker.snapshot?.agent == nil)
        #expect(tracker.snapshot?.fileName == "2 项下载")
        #expect(tracker.snapshot?.fraction == 0.5)
        #expect(tracker.snapshot?.progressText == "50%")

        _ = tracker.finish(token: safari, succeeded: true)
        // Prefer an in-progress download over a just-finished checkmark when one is still active.
        #expect(tracker.snapshot?.fileName == "report.zip")
        #expect(tracker.snapshot?.isFinished == false)
    }

    @Test(arguments: [0.66, 0.67])
    func repeatedAirDropItemPublicationsProduceOneBatchCard(fraction: Double) {
        var tracker = BrowserDownloadTracker()
        for index in 0..<210 {
            tracker.insert(
                token: UUID(),
                entry: entry(agent: .airDrop, fileName: "IMG_\(index).HEIC", fraction: fraction)
            )
        }

        #expect(tracker.snapshots.count == 1)
        #expect(tracker.snapshots[0].agent == .airDrop)
        #expect(tracker.snapshots[0].fileName == "210 项下载")
        #expect(tracker.snapshots[0].progressText == "\(Int(fraction * 100))%")
        #expect(tracker.snapshot?.fraction == fraction)
    }

    @Test
    func fallbackBatchKeepsItsIdentityAndCountDuringUnpublication() {
        var tracker = BrowserDownloadTracker()
        let first = UUID()
        let second = UUID()
        tracker.insert(token: first, entry: entry(agent: .airDrop, fileName: "first.bin", fraction: 0.4))
        tracker.insert(token: second, entry: entry(agent: .airDrop, fileName: "second.bin", fraction: 0.4))
        let batchID = tracker.snapshots.first?.id
        _ = tracker.finish(token: first, succeeded: true)

        #expect(tracker.snapshots.count == 1)
        #expect(tracker.snapshots.first?.id == batchID)
        #expect(tracker.snapshots.first?.fileName == "2 项下载")
        #expect(tracker.snapshots.first?.isFinished == false)

        _ = tracker.finish(token: second, succeeded: true)
        #expect(tracker.snapshots.first?.id == batchID)
        #expect(tracker.snapshots.first?.fileName == "2 项下载")
        #expect(tracker.snapshots.first?.progressText == "100%")
        #expect(tracker.snapshots.first?.isFinished == true)
    }

    @Test
    func realBatchIdentifiersKeepSimultaneousAirDropsSeparateWithoutDuplicatingFiles() {
        var tracker = BrowserDownloadTracker()
        let first = UUID()
        let second = UUID()
        tracker.insert(token: UUID(), entry: entry(agent: .airDrop, fileName: "a.bin", fraction: 0.2))
        tracker.insert(token: UUID(), entry: entry(agent: .airDrop, fileName: "b.bin", fraction: 0.2))
        tracker.insert(token: UUID(), entry: entry(agent: .airDrop, fileName: "c.bin", fraction: 0.8))
        tracker.updateAirDropBatches([
            AirDropBatch(id: first, fileNames: ["a.bin", "b.bin"], fraction: 0.2, startedAt: Date(timeIntervalSince1970: 100)),
            AirDropBatch(id: second, fileNames: ["c.bin"], fraction: 0.8, startedAt: Date(timeIntervalSince1970: 200)),
        ])

        #expect(tracker.snapshots.map(\.id) == [second, first])
        #expect(tracker.snapshots.map(\.progressText) == ["80%", "20%"])
        #expect(tracker.snapshots.map(\.fileName) == ["c.bin", "2 项下载"])

        tracker.updateAirDropBatches([])
        #expect(tracker.snapshots.count == 1)
        #expect(tracker.snapshots.first?.fileName == "3 项下载")
    }

    @Test
    func browserCardsRemainIndependentAlongsideAirDropBatch() {
        var tracker = BrowserDownloadTracker()
        tracker.insert(token: UUID(), entry: entry(agent: .airDrop, fileName: "a.bin", fraction: 0.6))
        tracker.insert(token: UUID(), entry: entry(agent: .airDrop, fileName: "b.bin", fraction: 0.6))
        tracker.insert(token: UUID(), entry: entry(agent: .chrome, fileName: "report.pdf", fraction: 0.2))
        tracker.insert(token: UUID(), entry: entry(agent: .chrome, fileName: "archive.zip", fraction: 0.8))

        #expect(tracker.snapshots.count == 3)
        #expect(tracker.snapshots.filter { $0.agent == .airDrop }.count == 1)
        #expect(Set(tracker.snapshots.filter { $0.agent == .chrome }.map(\.fileName)) == ["report.pdf", "archive.zip"])
    }

    @Test
    func concurrentDownloadsIgnoreUnknownFractionsWhenAveraging() {
        var tracker = BrowserDownloadTracker()
        tracker.insert(token: UUID(), entry: entry(fileName: "known.zip", fraction: 0.4))
        tracker.insert(token: UUID(), entry: entry(fileName: "unknown.zip", fraction: nil))

        #expect(tracker.snapshot?.fraction == 0.4)
        #expect(tracker.snapshot?.progressText == "40%")
    }

    /// A newly started download immediately replaces the previous success hold state.
    @Test
    func newDownloadReplacesFinishedHold() {
        var tracker = BrowserDownloadTracker()
        let first = UUID()
        tracker.insert(token: first, entry: entry(fileName: "first.zip"))
        _ = tracker.finish(token: first, succeeded: true)
        #expect(tracker.snapshot?.isFinished == true)

        tracker.insert(token: UUID(), entry: entry(fileName: "second.zip"))
        #expect(tracker.snapshot?.fileName == "second.zip")
        #expect(tracker.snapshot?.isFinished == false)

        tracker.clearFinishedHold()
        #expect(tracker.snapshot?.fileName == "second.zip")
    }

    @Test
    func removeAllClearsEntriesAndHold() {
        var tracker = BrowserDownloadTracker()
        let token = UUID()
        tracker.insert(token: token, entry: entry())
        _ = tracker.finish(token: token, succeeded: true)
        tracker.removeAll()

        #expect(tracker.snapshot == nil)
        #expect(tracker.entries.isEmpty)
    }

    @Test
    func uniqueAgentsDeduplicatesAndSortsNewestFirst() {
        var tracker = BrowserDownloadTracker()
        tracker.insert(
            token: UUID(),
            entry: entry(
                agent: .chrome,
                fileName: "file1.zip",
                startedAt: Date(timeIntervalSince1970: 100)
            )
        )
        tracker.insert(
            token: UUID(),
            entry: entry(
                agent: .safari,
                fileName: "file2.zip",
                startedAt: Date(timeIntervalSince1970: 200)
            )
        )
        tracker.insert(
            token: UUID(),
            entry: entry(
                agent: .chrome,
                fileName: "file3.zip",
                startedAt: Date(timeIntervalSince1970: 300)
            )
        )

        #expect(tracker.uniqueAgents == [.chrome, .safari])
    }

    @Test
    func uniqueAgentsIgnoresNilAgents() {
        var tracker = BrowserDownloadTracker()
        tracker.insert(token: UUID(), entry: entry(agent: nil, fileName: "file1.zip"))
        tracker.insert(token: UUID(), entry: entry(agent: .firefox, fileName: "file2.zip"))
        tracker.insert(token: UUID(), entry: entry(agent: nil, fileName: "file3.zip"))

        #expect(tracker.uniqueAgents == [.firefox])
    }

    @Test
    func uniqueAgentsEmptyWhenNoEntries() {
        let tracker = BrowserDownloadTracker()
        #expect(tracker.uniqueAgents.isEmpty)
    }

    @Test
    func uniqueAgentsKeepsFinishedAgentDuringHold() {
        var tracker = BrowserDownloadTracker()
        let token = UUID()
        tracker.insert(token: token, entry: entry(agent: .safari))

        _ = tracker.finish(token: token, succeeded: true)

        #expect(tracker.uniqueAgents == [.safari])
    }
}

struct BrowserDownloadCompletionTrackerTests {
    private func entry(url: URL?, agent: BrowserDownloadAgent?) -> BrowserDownloadTracker.Entry {
        BrowserDownloadTracker.Entry(
            fileURL: url,
            agent: agent,
            fileName: url.map(BrowserDownloadAgentResolver.displayFileName) ?? "下载",
            fraction: 1,
            startedAt: Date(timeIntervalSince1970: 100)
        )
    }

    private func temporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-completed-transfer-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    @Test
    func chromeTemporaryNameResolvesToRenamedFinalFile() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let temporary = directory.appendingPathComponent("Unconfirmed 123.crdownload")
        let completed = directory.appendingPathComponent("report.pdf")
        let unrelated = directory.appendingPathComponent("Unconfirmed 123")
        try Data("older".utf8).write(to: unrelated)
        try Data("download".utf8).write(to: temporary)
        var tracker = BrowserDownloadCompletionTracker()
        let finishedAt = Date(timeIntervalSince1970: 200)

        tracker.record(token: UUID(), entry: entry(url: temporary, agent: .chrome), succeeded: true, at: finishedAt)
        #expect(tracker.resolve(at: finishedAt, directories: [directory], hasActiveAirDrop: false) == nil)
        try FileManager.default.moveItem(at: temporary, to: completed)

        let transfer = tracker.resolve(at: finishedAt, directories: [directory], hasActiveAirDrop: false)
        #expect(transfer?.fileName == "report.pdf")
        #expect(transfer?.directoryURL.resolvingSymlinksInPath() == directory.resolvingSymlinksInPath())
    }

    @Test
    func capturedTemporaryIdentitySurvivesRenameBeforeUnpublish() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let temporary = directory.appendingPathComponent("Unconfirmed 456.crdownload")
        let completed = directory.appendingPathComponent("invoice.pdf")
        try Data("download".utf8).write(to: temporary)
        let identity = try #require(BrowserDownloadFileIdentity(url: temporary))
        try FileManager.default.moveItem(at: temporary, to: completed)
        var finishedEntry = entry(url: temporary, agent: .chrome)
        finishedEntry.fileIdentity = identity
        var tracker = BrowserDownloadCompletionTracker()

        tracker.record(
            token: UUID(), entry: finishedEntry, succeeded: true,
            at: Date(timeIntervalSince1970: 200)
        )

        #expect(tracker.resolve(
            at: Date(timeIntervalSince1970: 200), directories: [directory], hasActiveAirDrop: false
        )?.fileName == "invoice.pdf")
    }

    @Test(arguments: ["crdownload", "download", "part", "opdownload"])
    func browserWaitsForTheFinalFileInsteadOfOpeningATemporaryDownload(_ suffix: String) throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let completed = directory.appendingPathComponent("report.pdf")
        let temporary = completed.appendingPathExtension(suffix)
        try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: false)
        var tracker = BrowserDownloadCompletionTracker()
        let finishedAt = Date(timeIntervalSince1970: 200)

        tracker.record(token: UUID(), entry: entry(url: temporary, agent: .chrome), succeeded: true, at: finishedAt)
        #expect(tracker.resolve(at: finishedAt, directories: [directory], hasActiveAirDrop: false) == nil)
        try Data("done".utf8).write(to: completed)
        let resolved = tracker.resolve(
            at: finishedAt.addingTimeInterval(0.5), directories: [directory], hasActiveAirDrop: false
        )
        let transfer = try #require(resolved)
        #expect(transfer.fileName == "report.pdf")
        #expect(transfer.directoryURL == directory)
        #expect(tracker.resolve(at: finishedAt.addingTimeInterval(1), directories: [directory], hasActiveAirDrop: false) == nil)
    }

    @Test
    func airDropWaitsForTheBatchAndTheFinalDestination() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let stagingDirectory = directory.appendingPathComponent("NSIRD_sharingd_123", isDirectory: true)
        try FileManager.default.createDirectory(at: stagingDirectory, withIntermediateDirectories: false)
        let staged = stagingDirectory.appendingPathComponent("photo.HEIC")
        try Data("photo".utf8).write(to: staged)
        var tracker = BrowserDownloadCompletionTracker()
        let finishedAt = Date(timeIntervalSince1970: 200)

        tracker.record(token: UUID(), entry: entry(url: staged, agent: .airDrop), succeeded: true, at: finishedAt)
        #expect(tracker.resolve(at: finishedAt, directories: [directory], hasActiveAirDrop: true) == nil)
        #expect(tracker.resolve(at: finishedAt, directories: [directory], hasActiveAirDrop: false) == nil)

        let finalURL = directory.appendingPathComponent("photo.HEIC")
        try FileManager.default.moveItem(at: staged, to: finalURL)
        let resolved = tracker.resolve(
            at: finishedAt.addingTimeInterval(1), directories: [directory], hasActiveAirDrop: false
        )
        let transfer = try #require(resolved)
        #expect(transfer.directoryURL == directory)
        #expect(transfer.fileName == "photo.HEIC")
    }

    @Test
    func failedMissingAndExpiredTransfersNeverPublishAFolder() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let missing = directory.appendingPathComponent("missing.pdf")
        var tracker = BrowserDownloadCompletionTracker()
        let finishedAt = Date(timeIntervalSince1970: 200)

        tracker.record(token: UUID(), entry: entry(url: missing, agent: .chrome), succeeded: false, at: finishedAt)
        tracker.record(token: UUID(), entry: entry(url: nil, agent: .chrome), succeeded: true, at: finishedAt)
        tracker.record(token: UUID(), entry: entry(url: missing, agent: nil), succeeded: true, at: finishedAt)
        #expect(!tracker.hasPending)

        tracker.record(token: UUID(), entry: entry(url: missing, agent: .chrome), succeeded: true, at: finishedAt)
        #expect(tracker.resolve(at: finishedAt, directories: [directory], hasActiveAirDrop: false) == nil)
        #expect(tracker.resolve(at: finishedAt.addingTimeInterval(11), directories: [directory], hasActiveAirDrop: false) == nil)
        try Data("late".utf8).write(to: missing)
        #expect(tracker.resolve(at: finishedAt.addingTimeInterval(11), directories: [directory], hasActiveAirDrop: false) == nil)
        #expect(!tracker.hasPending)
    }

    @Test
    func newestCompletedDownloadWinsEvenWhenAnotherDownloadIsStillActive() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = directory.appendingPathComponent("first.pdf")
        let second = directory.appendingPathComponent("second.pdf")
        try Data().write(to: first)
        try Data().write(to: second)
        var tracker = BrowserDownloadCompletionTracker()
        let finishedAt = Date(timeIntervalSince1970: 200)

        tracker.record(token: UUID(), entry: entry(url: first, agent: .chrome), succeeded: true, at: finishedAt)
        #expect(tracker.resolve(at: finishedAt, directories: [directory], hasActiveAirDrop: false)?.fileName == "first.pdf")
        tracker.record(token: UUID(), entry: entry(url: second, agent: .safari), succeeded: true, at: finishedAt)
        #expect(tracker.resolve(at: finishedAt, directories: [directory], hasActiveAirDrop: false)?.fileName == "second.pdf")
    }

    @Test
    func completedAirDropBatchDoesNotWaitForAnotherBatch() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("received.HEIC")
        try Data().write(to: file)
        let completedBatch = UUID()
        let activeBatch = UUID()
        let finishedAt = Date(timeIntervalSince1970: 200)
        var tracker = BrowserDownloadCompletionTracker()
        tracker.record(
            token: UUID(), entry: entry(url: file, agent: .airDrop), succeeded: true,
            airDropBatchID: completedBatch, at: finishedAt
        )
        #expect(tracker.resolve(
            at: finishedAt, directories: [directory], hasActiveAirDrop: true,
            activeAirDropBatchIDs: [completedBatch, activeBatch]
        ) == nil)
        #expect(tracker.resolve(
            at: finishedAt, directories: [directory], hasActiveAirDrop: true,
            activeAirDropBatchIDs: [activeBatch]
        )?.fileName == "received.HEIC")
    }

    @Test
    func oldPendingDownloadCannotReplaceANewerCompletedDownload() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let oldFile = directory.appendingPathComponent("old.pdf")
        let newFile = directory.appendingPathComponent("new.pdf")
        try Data().write(to: newFile)
        let finishedAt = Date(timeIntervalSince1970: 200)
        var tracker = BrowserDownloadCompletionTracker()
        tracker.record(token: UUID(), entry: entry(url: oldFile, agent: .chrome), succeeded: true, at: finishedAt)
        tracker.record(token: UUID(), entry: entry(url: newFile, agent: .safari), succeeded: true, at: finishedAt)
        #expect(tracker.resolve(at: finishedAt, directories: [directory], hasActiveAirDrop: false)?.fileName == "new.pdf")
        try Data().write(to: oldFile)
        #expect(tracker.resolve(at: finishedAt, directories: [directory], hasActiveAirDrop: false) == nil)
    }

    @Test
    func receivingBatchDoesNotConsumeTheFinalFileResolutionWindow() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("received.HEIC")
        try Data().write(to: file)
        let batch = UUID()
        let finishedAt = Date(timeIntervalSince1970: 200)
        var tracker = BrowserDownloadCompletionTracker()
        tracker.record(
            token: UUID(), entry: entry(url: file, agent: .airDrop), succeeded: true,
            airDropBatchID: batch, at: finishedAt
        )
        #expect(tracker.resolve(
            at: finishedAt, directories: [directory], hasActiveAirDrop: true,
            activeAirDropBatchIDs: [batch]
        ) == nil)
        #expect(tracker.resolve(
            at: finishedAt.addingTimeInterval(60), directories: [directory], hasActiveAirDrop: false
        )?.fileName == "received.HEIC")
    }

    @Test
    func airDropDoesNotResolveAnOldNamesakeWhileTheNewFileIsStillStaged() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let staging = directory.appendingPathComponent("NSIRD_sharingd_fixture", isDirectory: true)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: false)
        let staged = staging.appendingPathComponent("photo.HEIC")
        try Data("new".utf8).write(to: staged)
        try Data("old".utf8).write(to: directory.appendingPathComponent("photo.HEIC"))
        let finishedAt = Date(timeIntervalSince1970: 200)
        var tracker = BrowserDownloadCompletionTracker()
        tracker.record(token: UUID(), entry: entry(url: staged, agent: .airDrop), succeeded: true, at: finishedAt)
        #expect(tracker.resolve(at: finishedAt, directories: [directory], hasActiveAirDrop: false) == nil)
    }

    @Test
    func nonFileURLsAndAirDropTraversalNeverResolveAFolder() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let finishedAt = Date(timeIntervalSince1970: 200)
        var tracker = BrowserDownloadCompletionTracker()
        tracker.record(
            token: UUID(), entry: entry(url: URL(string: "https://example.invalid/report.pdf"), agent: .chrome),
            succeeded: true, at: finishedAt
        )
        #expect(!tracker.hasPending)
        let downloads = directory.appendingPathComponent("downloads", isDirectory: true)
        try FileManager.default.createDirectory(at: downloads, withIntermediateDirectories: false)
        try Data("outside".utf8).write(to: directory.appendingPathComponent("outside.txt"))
        for name in ["../outside.txt", "/", ".", "..", ""] {
            tracker.removeAll()
            var malicious = entry(url: downloads.appendingPathComponent("NSIRD_fixture/missing"), agent: .airDrop)
            malicious.fileName = name
            tracker.record(token: UUID(), entry: malicious, succeeded: true, at: finishedAt)
            #expect(tracker.resolve(at: finishedAt, directories: [downloads], hasActiveAirDrop: false) == nil)
        }
    }

    @Test
    func stoppingClearsPendingCompletionWithoutReplayingIt() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("later.zip")
        var tracker = BrowserDownloadCompletionTracker()
        let finishedAt = Date(timeIntervalSince1970: 200)

        tracker.record(token: UUID(), entry: entry(url: file, agent: .chrome), succeeded: true, at: finishedAt)
        #expect(tracker.hasPending)
        tracker.removeAll()
        try Data().write(to: file)
        #expect(tracker.resolve(at: finishedAt, directories: [directory], hasActiveAirDrop: false) == nil)
    }
}
