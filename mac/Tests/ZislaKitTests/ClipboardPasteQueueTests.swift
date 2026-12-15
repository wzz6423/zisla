import AppKit
import Testing

@testable import ZislaKit

@MainActor
struct ClipboardPasteQueueTests {
    @Test
    func pastesToCurrentInputAndRestoresClipboard() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        fixture.enqueue(.text("queued"))
        fixture.copy(.text("current"))

        await fixture.queue.pasteNext()?.value

        #expect(fixture.probe.submissions == [.text("queued")])
        #expect(fixture.queue.state == .idle)
        #expect(fixture.queue.feedback == .submitted)
        #expect(fixture.board.string(forType: .string) == "current")
    }

    @Test
    func capturesOnlyNewVersionsIncludingRepeatedCopiesAndPastesOneAtATime() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        let png = try #require(Data(base64Encoded:
            "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVQIHWP4z8DwHwAFgAI/ScLbtAAAAABJRU5ErkJggg=="))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("example.txt")
        try Data("fixture".utf8).write(to: file)
        let contents: [ClipboardHistoryContent] = [.text("same"), .text("same"), .image(png), try .file(at: file)]

        var previews: [ClipboardHistoryContent] = []
        var counts: [Int] = []
        let feedback = fixture.queue.$feedback.sink { result in
            guard result == .submitted, let next = fixture.queue.nextItem else { return }
            previews.append(next.content)
            counts.append(next.remaining)
        }
        defer { feedback.cancel() }
        fixture.queue.setEnabled(true)
        fixture.copy(.text("before start"))
        fixture.queue.start()
        #expect(fixture.queue.state == .collecting(0))
        for content in contents.dropLast() {
            fixture.copy(content)
            fixture.monitor.pollNow()
            fixture.monitor.pollNow()
        }
        fixture.copy(try #require(contents.last))
        fixture.queue.finish()
        #expect(fixture.queue.state == .ready(4))
        #expect(!fixture.monitor.isEnabled)

        fixture.copy(.text("after finish"))
        for (index, expected) in contents.enumerated() {
            let pending = try #require(fixture.queue.pasteNext())
            #expect(fixture.queue.pasteNext() == nil)
            await pending.value
            #expect(fixture.probe.submissions == Array(contents.prefix(index + 1)))
            #expect(fixture.probe.submissions.last == expected)
            #expect(fixture.board.string(forType: .string) == "after finish")
        }
        #expect(fixture.queue.state == .idle)
        #expect(fixture.queue.feedback == .submitted)
        #expect(fixture.queue.pasteNext() == nil)
        #expect(previews == Array(contents.dropFirst()))
        #expect(counts == [3, 2, 1])
        #expect(fixture.queue.nextItem == nil)
    }

    @Test
    func collectionShortcutTogglesWithoutReplacingPendingItems() async throws {
        let fixture = Fixture()
        defer { fixture.close() }

        fixture.queue.toggleCollection()
        #expect(fixture.queue.state == .idle)

        fixture.queue.setEnabled(true)
        fixture.queue.toggleCollection()
        #expect(fixture.queue.state == .collecting(0))
        fixture.queue.toggleCollection()
        #expect(fixture.queue.state == .idle)

        fixture.queue.toggleCollection()
        fixture.copy(.text("queued"))
        fixture.queue.toggleCollection()
        #expect(fixture.queue.state == .ready(1))
        fixture.queue.toggleCollection()
        #expect(fixture.queue.state == .ready(1))

        let paste = try #require(fixture.queue.pasteNext())
        fixture.queue.toggleCollection()
        #expect(fixture.queue.state == .pasting(1))
        await paste.value
        #expect(fixture.probe.submissions == [.text("queued")])
        #expect(fixture.queue.state == .idle)
    }

    @Test
    func collectionNoticesIncludeEmptyStopsAndTheLastCapture() {
        let fixture = Fixture()
        defer { fixture.close() }
        var events: [ClipboardPasteQueue.CollectionEvent] = []
        var firstItems: [ClipboardHistoryContent?] = []
        fixture.queue.onCollectionEvent = { [weak queue = fixture.queue] event in
            events.append(event)
            if case .stopped = event { firstItems.append(queue?.nextItem?.content) }
        }

        fixture.queue.start()
        fixture.queue.finish()
        #expect(events.isEmpty)

        fixture.queue.setEnabled(true)
        fixture.queue.start()
        fixture.queue.finish()
        #expect(events == [.started, .stopped(0)])

        fixture.queue.toggleCollection()
        fixture.copy(.text("first"))
        fixture.monitor.pollNow()
        fixture.copy(.text("last"))
        fixture.queue.toggleCollection()
        #expect(events == [.started, .stopped(0), .started, .added(1), .added(2), .stopped(2)])
        #expect(firstItems == [nil, .text("first")])
    }

    enum CollectionExit: CaseIterable {
        case finish
        case cancel
        case disable
    }

    @Test(arguments: CollectionExit.allCases)
    func quickActionsResumeOnlyAfterANewCopy(exit: CollectionExit) {
        let fixture = Fixture()
        defer { fixture.close() }
        fixture.monitor.setEnabled(true)
        fixture.queue.setEnabled(true)

        let linkMonitor = ClipboardLinkMonitor(pasteboard: fixture.board, pollInterval: 3600)
        var detectedLinks: [String] = []
        linkMonitor.onLinkDetected = { _, link in detectedLinks.append(link) }
        linkMonitor.shouldIgnoreChange = { [weak queue = fixture.queue] changeCount in
            queue?.suppressesQuickActions(for: changeCount) == true
        }
        linkMonitor.setEnabled(true)

        fixture.queue.start()
        let first = "https://example.test/first.zip"
        let last = "https://example.test/last.zip"
        fixture.copy(.text(first))
        fixture.monitor.pollNow()
        linkMonitor.pollNow()
        #expect(fixture.queue.state == .collecting(1))

        fixture.copy(.text(last))
        switch exit {
        case .finish:
            fixture.queue.finish()
            #expect(fixture.queue.state == .ready(2))
        case .cancel:
            fixture.queue.cancel()
            #expect(fixture.queue.state == .idle)
        case .disable:
            fixture.queue.setEnabled(false)
            #expect(fixture.queue.state == .idle)
        }

        linkMonitor.pollNow()
        fixture.monitor.pollNow()
        #expect(detectedLinks.isEmpty)
        #expect(fixture.probe.quickActionCandidates.isEmpty)
        #expect(fixture.probe.history == [.text(first), .text(last)])

        fixture.copy(.text(last))
        fixture.queue.cancel()
        linkMonitor.pollNow()
        fixture.monitor.pollNow()
        #expect(detectedLinks == [last])
        #expect(fixture.probe.quickActionCandidates == [.text(last)])
        #expect(fixture.probe.history == [.text(first), .text(last), .text(last)])
    }

    @Test
    func ignoresExcludedSourcesAndConcealedCopiesWithoutChangingHistoryObservation() {
        let fixture = Fixture()
        defer { fixture.close() }
        fixture.monitor.setEnabled(true)
        fixture.queue.setEnabled(true)
        fixture.probe.exclusions = ["fake.excluded"]
        var events: [ClipboardPasteQueue.CollectionEvent] = []
        fixture.queue.onCollectionEvent = { events.append($0) }
        fixture.copy(.text("pending history"))
        fixture.queue.start()
        #expect(fixture.probe.history == [.text("pending history")])
        fixture.copy(.text("excluded"))
        #expect(fixture.board.setPropertyList(["bundleIdentifier": "fake.excluded", "name": "Excluded"],
                                              forType: ClipboardHistoryPasteboard.sourceAppMarkerType))
        fixture.monitor.pollNow()
        fixture.copy(.text("concealed fixture"))
        #expect(fixture.board.setData(Data(), forType: .init("org.nspasteboard.ConcealedType")))
        fixture.monitor.pollNow()
        fixture.copy(.text("included"))
        fixture.queue.finish()
        #expect(fixture.queue.state == .ready(1))
        #expect(fixture.probe.history == [.text("pending history"), .text("excluded"), .text("included")])
        #expect(fixture.monitor.isEnabled)
        #expect(events == [.started, .added(1), .stopped(1)])
        #expect(fixture.queue.nextItem?.content == .text("included"))
    }

    @Test
    func stagingAndRestorationDoNotRecaptureOrReplaceRichAndMultipleClipboardItems() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        fixture.monitor.setEnabled(true)
        fixture.enqueue(.text("https://example.test/queued.mp4"))

        let linkMonitor = ClipboardLinkMonitor(pasteboard: fixture.board, pollInterval: 3600)
        var detected: [String] = []
        linkMonitor.shouldIgnoreChange = { [weak queue = fixture.queue] in queue?.ownsChange($0) == true }
        linkMonitor.onLinkDetected = { _, text in detected.append(text) }
        linkMonitor.setEnabled(true)

        let first = NSPasteboardItem()
        #expect(first.setString("https://example.test/current.mp4", forType: .string))
        let rich = Data("{\\rtf1 fixture}".utf8)
        #expect(first.setData(rich, forType: .rtf))
        let second = NSPasteboardItem()
        #expect(second.setString("second item", forType: .string))
        fixture.board.clearContents()
        #expect(fixture.board.writeObjects([first, second]))
        fixture.monitor.pollNow()
        linkMonitor.pollNow()

        fixture.probe.onWait = { _ in
            fixture.monitor.pollNow()
            linkMonitor.pollNow()
        }
        let task = try #require(fixture.queue.pasteNext())
        await task.value
        fixture.probe.onWait = nil
        fixture.monitor.pollNow()
        linkMonitor.pollNow()
        #expect(fixture.board.pasteboardItems?.count == 2)
        #expect(fixture.board.pasteboardItems?.first?.data(forType: .rtf) == rich)
        #expect(fixture.board.pasteboardItems?.last?.string(forType: .string) == "second item")
        let originalText = "https://example.test/current.mp4\nsecond item"
        #expect(fixture.probe.history == [.text("https://example.test/queued.mp4"), .text(originalText)])
        #expect(detected == [originalText])
        fixture.copy(.text("https://example.test/new.mp4"))
        fixture.monitor.pollNow()
        linkMonitor.pollNow()
        #expect(detected == [originalText, "https://example.test/new.mp4"])
    }

    @Test
    func deniedPermissionAndMissingTargetKeepHeadForRetryWithoutChangingClipboard() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        fixture.enqueue(.text("queued"))
        fixture.copy(.text("current"))
        let currentVersion = fixture.board.changeCount
        fixture.probe.hasPermission = false
        #expect(fixture.queue.pasteNext() == nil)
        #expect(fixture.queue.feedback == .permissionRequired)
        #expect(fixture.queue.state == .ready(1))
        #expect(fixture.board.changeCount == currentVersion)

        fixture.probe.hasPermission = true
        fixture.probe.targetAvailable = false
        #expect(fixture.queue.pasteNext() == nil)
        #expect(fixture.queue.feedback == .targetUnavailable)
        #expect(fixture.board.changeCount == currentVersion)
        fixture.probe.targetAvailable = true
        fixture.probe.isFocused = false
        #expect(fixture.queue.pasteNext() == nil)
        #expect(fixture.queue.feedback == .targetChanged)
        #expect(fixture.board.changeCount == currentVersion)
        #expect(fixture.probe.submissions.isEmpty)

        fixture.probe.isFocused = true
        await fixture.queue.pasteNext()?.value
        #expect(fixture.probe.submissions == [.text("queued")])
        #expect(fixture.queue.state == .idle)
    }

    @Test(arguments: [
        ClipboardPasteQueue.Feedback.permissionRequired,
        .targetChanged, .clipboardChanged, .pasteFailed,
    ])
    func failureAfterStagingKeepsHeadAndRetryUsesCurrentTarget(error: ClipboardPasteQueue.Feedback) async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        fixture.enqueue(.text("queued"))
        fixture.copy(.text("current"))
        fixture.probe.onWait = { duration in
            #expect(duration == .milliseconds(80))
            switch error {
            case .permissionRequired: fixture.probe.hasPermission = false
            case .targetChanged: fixture.probe.isFocused = false
            case .clipboardChanged: fixture.copy(.text("new clipboard from outside"))
            case .pasteFailed: fixture.probe.canSubmit = false
            default: Issue.record("Unexpected failure probe")
            }
        }
        await fixture.queue.pasteNext()?.value
        #expect(fixture.probe.submissions.isEmpty)
        #expect(fixture.queue.feedback == error)
        #expect(fixture.queue.state == .ready(1))
        #expect(fixture.queue.nextItem?.content == .text("queued"))
        let expected = error == .clipboardChanged ? "new clipboard from outside" : "current"
        #expect(fixture.board.string(forType: .string) == expected)

        fixture.probe.reset()
        await fixture.queue.pasteNext()?.value
        #expect(fixture.probe.submissions == [.text("queued")])
        #expect(fixture.board.string(forType: .string) == expected)
        #expect(fixture.queue.state == .idle)
    }

    @Test
    func externalCopyAfterSubmissionWinsAndIsTheNextCollectionBaseline() async {
        let fixture = Fixture()
        defer { fixture.close() }
        fixture.enqueue(.text("queued"))
        fixture.probe.onWait = { duration in
            if duration == .milliseconds(250) {
                fixture.copy(.text("new clipboard from outside"))
                fixture.queue.cancel()
                fixture.queue.start()
            }
        }
        await fixture.queue.pasteNext()?.value
        fixture.probe.onWait = nil
        #expect(fixture.queue.state == .collecting(0))
        #expect(fixture.board.string(forType: .string) == "new clipboard from outside")
        fixture.queue.finish()
        #expect(fixture.queue.state == .idle)
        #expect(fixture.probe.submissions == [.text("queued")])
    }

    @Test(arguments: [false, true])
    func cancelOrDisableBeforeSendingClearsEntryAndRestoresOnlyAnOwnedClipboard(disable: Bool) async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        fixture.enqueue(.text("queued"))
        fixture.copy(.text("current"))
        let task = try #require(fixture.queue.pasteNext())
        if disable {
            fixture.copy(.text("newer"))
            fixture.queue.setEnabled(false)
        } else {
            fixture.queue.cancel()
        }
        await task.value
        #expect(fixture.queue.state == .idle)
        #expect(fixture.queue.nextItem == nil)
        #expect(fixture.probe.submissions.isEmpty)
        #expect(fixture.board.string(forType: .string) == (disable ? "newer" : "current"))
        fixture.queue.start()
        #expect(fixture.queue.state == (disable ? .idle : .collecting(0)))
    }

    @Test
    func disabledAndEmptyCollectionDoNotObserveAndSensitiveCurrentClipboardIsUntouched() {
        let fixture = Fixture()
        defer { fixture.close() }
        fixture.queue.start()
        fixture.copy(.text("ignored"))
        fixture.monitor.pollNow()
        #expect(!fixture.monitor.isEnabled)
        #expect(fixture.queue.state == .idle)
        fixture.queue.setEnabled(true)
        fixture.queue.start()
        fixture.queue.finish()
        #expect(fixture.queue.state == .idle)

        fixture.enqueue(.text("queued"))
        fixture.copy(.text("concealed fixture"))
        #expect(fixture.board.setData(Data(), forType: .init("org.nspasteboard.ConcealedType")))
        let version = fixture.board.changeCount
        #expect(fixture.queue.pasteNext() == nil)
        #expect(fixture.queue.state == .ready(1))
        #expect(fixture.queue.feedback == .clipboardUnavailable)
        #expect(fixture.board.changeCount == version)
    }

    @Test
    func missingFileLeavesCurrentClipboardAndQueueIntact() throws {
        let fixture = Fixture()
        defer { fixture.close() }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data("fixture".utf8).write(to: file)
        fixture.enqueue(try .file(at: file))
        try FileManager.default.removeItem(at: file)
        fixture.copy(.text("current"))
        let version = fixture.board.changeCount
        #expect(fixture.queue.pasteNext() == nil)
        #expect(fixture.queue.state == .ready(1))
        #expect(fixture.queue.feedback == .clipboardUnavailable)
        #expect(fixture.board.changeCount == version)
    }

    @MainActor
    private final class Probe {
        var history: [ClipboardHistoryContent] = []
        var quickActionCandidates: [ClipboardHistoryContent] = []
        var exclusions: Set<String> = []
        var hasPermission = true
        var isFocused = true
        var targetAvailable = true
        var canSubmit = true
        var onWait: ((Duration) -> Void)?
        var submissions: [ClipboardHistoryContent] = []

        func reset() {
            onWait = nil
            hasPermission = true
            isFocused = true
            targetAvailable = true
            canSubmit = true
        }
    }

    @MainActor
    private final class Fixture {
        let board: NSPasteboard
        let monitor: ClipboardHistoryMonitor
        let queue: ClipboardPasteQueue
        let probe = Probe()

        init() {
            let board = NSPasteboard.withUniqueName()
            self.board = board
            let monitor = ClipboardHistoryMonitor(
                pasteboard: board, pollInterval: 3600, workspaceNotificationCenter: NotificationCenter(),
                sourceAppProvider: { _ in nil }, sourceAppResolver: { _ in nil }
            )
            self.monitor = monitor
            let probe = probe
            let queue = ClipboardPasteQueue(
                monitor: monitor, hasPermission: { probe.hasPermission },
                captureTarget: {
                    VoiceTranscriptDelivery.capturePasteTarget(
                        for: probe.targetAvailable ? 4_242 : nil,
                        frontmostProcessIdentifier: { probe.isFocused ? 4_242 : nil },
                        postPaste: { _ in
                            guard probe.canSubmit else { return false }
                            if let file = FileShelfPasteboard.readFileURLs(from: board).first,
                               let content = try? ClipboardHistoryContent.file(at: file) {
                                probe.submissions.append(content)
                            } else if let image = board.data(forType: .png) {
                                probe.submissions.append(.image(image))
                            } else if let text = board.string(forType: .string) {
                                probe.submissions.append(.text(text))
                            }
                            return true
                        }
                    )
                },
                wait: { probe.onWait?($0) }
            )
            self.queue = queue
            monitor.onContentCaptured = { [weak monitor, weak queue] content, source in
                probe.history.append(content)
                let changeCount = monitor?.lastPasteboardChangeCount
                guard let queue else { return }
                queue.collect(content, from: source, excluding: probe.exclusions)
                if let changeCount, !queue.suppressesQuickActions(for: changeCount) {
                    probe.quickActionCandidates.append(content)
                }
            }
        }

        func copy(_ content: ClipboardHistoryContent) {
            #expect(ClipboardHistoryPasteboard.write(content, to: board))
        }

        func enqueue(_ content: ClipboardHistoryContent) {
            queue.setEnabled(true)
            queue.start()
            copy(content)
            queue.finish()
        }

        func close() {
            probe.reset()
            queue.stop()
            monitor.setEnabled(false)
            board.releaseGlobally()
        }
    }
}
