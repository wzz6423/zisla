import AppKit
import Combine
import Darwin
import Foundation
import Network
import os
import SwiftUI
import Testing
import Vision
import ZislaCore
import ZislaKit
@testable import Zisla

@Suite(.timeLimit(.minutes(1)))
struct ShelfLANTransferTests {
    @Test @MainActor
    func windowStaysCenteredWhenContentResizesAndTheShareIsReopened() async throws {
        let screen = try #require(WindowPlacement.screenUnderMouse())
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let shelf = FileShelfStore(storageURL: root.appendingPathComponent("shelf.json"))
        let transfer = ShelfLANTransfer(shelf: shelf, settings: try Self.settings())
        defer { transfer.stop() }
        let window = try #require(transfer.prepareWindow([], language: .english))
        await Self.layout(try #require(window.contentView))

        func expectCentered(_ window: NSWindow) {
            #expect(abs(window.frame.midX - screen.visibleFrame.midX) <= 1)
            #expect(abs(window.frame.midY - screen.visibleFrame.midY) <= 1)
            #expect(!window.isVisible)
        }
        expectCentered(window)
        for height in [180.0, 460.0, 240.0] {
            window.setContentSize(CGSize(width: 420, height: height))
            expectCentered(window)
        }

        await Self.layout(try #require(window.contentView))
        window.setFrameOrigin(NSPoint(x: screen.visibleFrame.minX + 15, y: screen.visibleFrame.minY + 15))
        let reopened = try #require(transfer.prepareWindow([], language: .english))
        #expect(reopened === window)
        expectCentered(reopened)
        await Self.layout(try #require(reopened.contentView))
        expectCentered(reopened)

        transfer.stop()
        let replacement = try #require(transfer.prepareWindow([], language: .english))
        #expect(replacement !== window)
        await Self.layout(try #require(replacement.contentView))
        expectCentered(replacement)
    }

    @Test(arguments: AppLanguage.allCases) @MainActor
    func windowFitsItsContentAndKeepsExpiryUnitsBesideTheField(language: AppLanguage) async throws {
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let settings = try Self.settings()
        let shelf = FileShelfStore(storageURL: root.appendingPathComponent("shelf.json"))
        let file = root.appendingPathComponent(String(repeating: "long-filename-", count: 14) + ".txt")
        try Data([1]).write(to: file)
        try #require(shelf.add([file]) == 1)
        let transfer = ShelfLANTransfer(shelf: shelf, settings: settings, address: { Self.loopback })
        defer { transfer.stop() }
        let window = try #require(transfer.prepareWindow(shelf.items, language: language))
        window.setFrameOrigin(NSPoint(x: -100_000, y: -100_000))
        let host = try #require(window.contentView)
        await Self.layout(host)
        let idleHeight = host.frame.height
        #expect(abs(host.frame.width - 420) < 1)
        #expect(idleHeight < 300, "Idle content must not leave a fixed-height gap: \(host.frame)")
        let objects = Self.accessibilityObjects(host)
        let name = try #require(objects.first { Self.value($0, "accessibilityValue") as? String == file.lastPathComponent })
        let nameFrame = try #require(Self.value(name, "accessibilityFrame") as? NSRect)
        let fullName = NSHostingView(rootView: Text(file.lastPathComponent).font(.headline)
            .frame(width: nameFrame.width).fixedSize(horizontal: false, vertical: true))
        #expect(nameFrame.height >= fullName.fittingSize.height - 1, "The complete long filename must remain readable")
        let label = try #require(objects.first { Self.value($0, "accessibilityValue") as? String == AppLocalization.string("链接有效期", language: language) })
        let units = try #require(objects.first { Self.value($0, "accessibilityValue") as? String == AppLocalization.string("分钟", language: language) })
        let field = try #require(objects.first { Self.value($0, "accessibilityRole") as? String == NSAccessibility.Role.textField.rawValue })
        let labelFrame = try #require(Self.value(label, "accessibilityFrame") as? NSRect)
        let fieldFrame = try #require(Self.value(field, "accessibilityFrame") as? NSRect)
        let unitsFrame = try #require(Self.value(units, "accessibilityFrame") as? NSRect)
        let idleBounds = window.convertToScreen(host.convert(host.bounds, to: nil)).insetBy(dx: -1, dy: -1)
        #expect([labelFrame, fieldFrame, unitsFrame, nameFrame].allSatisfy(idleBounds.contains))
        #expect(abs(fieldFrame.midY - unitsFrame.midY) < 4 && abs(fieldFrame.midY - labelFrame.midY) < 4)
        #expect(language.isRightToLeft ? unitsFrame.maxX <= fieldFrame.minX + 1 : unitsFrame.minX >= fieldFrame.maxX - 1)
        #expect(!objects.contains { Self.value($0, "accessibilityRole") as? String == NSAccessibility.Role.button.rawValue
                && ["关闭", "取消"].map { AppLocalization.string($0, language: language) }.contains(Self.value($0, "accessibilityTitle") as? String ?? "")
        })

        let (states, updates) = AsyncStream.makeStream(of: ShelfLANTransfer.State.self)
        let subscription = transfer.$state.sink { updates.yield($0) }
        defer { subscription.cancel(); updates.finish() }
        var state = states.makeAsyncIterator()
        #expect(await state.next() == .idle)
        transfer.start(shelf.items, language: language)
        #expect(await state.next() == .preparing)
        let link = try Self.activeURL(await state.next())
        await Self.layout(host)
        #expect(abs(host.frame.width - 420) < 1)
        #expect(host.frame.height > idleHeight + 100 && host.frame.height < 600,
                "Ready content must grow to fit the QR code without filling the screen: \(host.frame)")
        #expect(abs(host.frame.height - host.fittingSize.height) < 1)
        let linkText = try #require(Self.accessibilityObjects(host).first {
            Self.value($0, "accessibilityValue") as? String == link.absoluteString
                && (($0 as? NSAccessibilityProtocol)?.accessibilityRange(forLine: 0).length ?? 0) > 0
        } as? NSAccessibilityProtocol)
        let firstLine = linkText.accessibilityRange(forLine: 0)
        #expect(firstLine.location == 0 && firstLine.length > "http://".count,
                "The first URL line must continue into the host instead of breaking after the scheme")
        let linkWidth = linkText.accessibilityFrame().width
        let glyphWidth = ("0" as NSString).size(withAttributes: [.font: NSFont.monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)]).width
        let capacity = min(link.absoluteString.utf16.count, Int((linkWidth - 8) / glyphWidth))
        #expect(firstLine.length >= capacity - 1, "URL characters must fill the available line before wrapping")
        let contentBounds = host.convert(host.bounds, to: nil)
        let screenBounds = window.convertToScreen(contentBounds).insetBy(dx: -1, dy: -1)
        for object in Self.accessibilityObjects(host) {
            if let frame = Self.value(object, "accessibilityFrame") as? NSRect, frame.width > 0, frame.height > 0 {
                #expect(screenBounds.contains(frame), "\(language.rawValue) content exceeds its window: \(frame) outside \(screenBounds)")
            }
        }
        #expect(!window.isVisible)
    }

    @Test(arguments: [180.0, 290.0, 380.0], [
        "http://127.0.0.1:1234/x",
        "http://192.168.31.215:57123/0cf3c9c4-90a5-4645-b7ed-ac14fba53128",
        "http://192.168.31.215:57123/" + String(repeating: "abcdef0123456789-", count: 10),
    ]) @MainActor
    func linkFillsLinesAndCopiesTheUnchangedURL(width: Double, text: String) async throws {
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let url = try #require(URL(string: text))
        let host = NSHostingView(rootView: ShelfLANTransferLink(url: url)
            .environment(\.layoutDirection, .rightToLeft).frame(width: width)
            .fixedSize(horizontal: false, vertical: true))
        let window = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.setFrameOrigin(NSPoint(x: -100_000, y: -100_000))
        window.contentView = host
        defer { window.close() }
        await Self.layout(host)
        let linkText = try #require(Self.accessibilityObjects(host).first {
            Self.value($0, "accessibilityValue") as? String == text
                && (($0 as? NSAccessibilityProtocol)?.accessibilityRange(forLine: 0).length ?? 0) > 0
        } as? NSAccessibilityProtocol)
        let first = linkText.accessibilityRange(forLine: 0)
        let font = NSFont.monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        let glyphWidth = ("0" as NSString).size(withAttributes: [.font: font]).width
        let capacity = min(text.utf16.count, Int((width - 8) / glyphWidth))
        #expect(first.location == 0 && first.length >= capacity - 1)
        let scheme = linkText.accessibilityFrame(for: NSRange(location: 0, length: 7))
        let hostStart = linkText.accessibilityFrame(for: NSRange(location: 7, length: 1))
        let last = linkText.accessibilityFrame(for: NSRange(location: text.utf16.count - 1, length: 1))
        #expect(linkText.accessibilityFrame().insetBy(dx: -1, dy: -1).contains(last),
                "The link must grow to show its final character without clipping")
        #expect(abs(scheme.midY - hostStart.midY) < 1 && hostStart.minX >= scheme.maxX - 1,
                "URLs retain left-to-right character order even in a right-to-left interface")
        func fields(_ view: NSView) -> [NSTextField] {
            (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(fields)
        }
        let field = try #require(fields(host).first)
        field.selectText(nil)
        let editor = try #require(field.currentEditor() as? NSTextView)
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        pasteboard.declareTypes(editor.writablePasteboardTypes, owner: nil)
        #expect(editor.writeSelection(to: pasteboard, types: editor.writablePasteboardTypes))
        #expect(pasteboard.string(forType: .string) == text, "Visual wrapping must not insert separators into the copied URL")
    }

    @Test @MainActor
    func escapeFromTheExpiryEditorClosesTheWindow() async throws {
        _ = NSApplication.shared
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let settings = try Self.settings()
        let shelf = FileShelfStore(storageURL: root.appendingPathComponent("shelf.json"))
        let file = root.appendingPathComponent("file")
        try Data([1]).write(to: file)
        try #require(shelf.add([file]) == 1)
        let transfer = ShelfLANTransfer(shelf: shelf, settings: settings, address: { Self.loopback })
        defer { transfer.stop() }
        let window = try #require(transfer.prepareWindow(shelf.items, language: .english))
        let host = try #require(window.contentView)
        await Self.layout(host)
        func fields(in view: NSView) -> [NSTextField] {
            (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap { fields(in: $0) }
        }
        let field = try #require(fields(in: host).first { $0.isEditable })
        #expect(window.makeFirstResponder(field))
        let editor = try #require(window.firstResponder as? NSTextView)
        let event = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                                  windowNumber: window.windowNumber, context: nil,
                                                  characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}",
                                                  isARepeat: false, keyCode: 53))
        editor.keyDown(with: event)
        await Self.layout(host)
        #expect(transfer.prepareWindow(shelf.items, language: .english) !== window, "Escape from the editor must close the current sharing window")
        #expect(!window.isVisible)
    }

    @Test @MainActor func emptyAndFailedWindowsKeepOnlyTheirContentHeight() async throws {
        _ = NSApplication.shared
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let settings = try Self.settings()
        let shelf = FileShelfStore(storageURL: root.appendingPathComponent("shelf.json"))
        let transfer = ShelfLANTransfer(shelf: shelf, settings: settings, address: { nil })
        defer { transfer.stop() }
        let empty = try #require(transfer.prepareWindow([], language: .english))
        let emptyHost = try #require(empty.contentView)
        await Self.layout(emptyHost)
        #expect(emptyHost.frame.height < 100 && abs(emptyHost.frame.height - emptyHost.fittingSize.height) < 1)
        let file = root.appendingPathComponent("file")
        try Data([1]).write(to: file)
        try #require(shelf.add([file]) == 1)
        let selected = try #require(transfer.prepareWindow(shelf.items, language: .english))
        let selectedHost = try #require(selected.contentView)
        transfer.start(shelf.items, language: .english)
        #expect(transfer.state == .failed("Connect your Mac to Wi-Fi or Ethernet with an IPv4 address"))
        await Self.layout(selectedHost)
        #expect(selectedHost.frame.height < 250 && abs(selectedHost.frame.height - selectedHost.fittingSize.height) < 1)
        #expect(!selected.isVisible && !empty.isVisible)
    }

    @Test(arguments: [false, true]) @MainActor
    func closingWhilePreparingCancelsTheArchive(useEscape: Bool) async throws {
        _ = NSApplication.shared
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let settings = try Self.settings()
        let folder = root.appendingPathComponent("folder", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        let shelf = FileShelfStore(storageURL: root.appendingPathComponent("shelf.json"))
        try #require(shelf.add([folder]) == 1)
        let (entered, workStarted) = AsyncStream.makeStream(of: URL.self)
        let (wait, release) = AsyncStream.makeStream(of: Void.self)
        let (finished, workFinished) = AsyncStream.makeStream(of: Void.self)
        let transfer = ShelfLANTransfer(shelf: shelf, settings: settings, address: { Self.loopback },
                                        temporaryDirectory: root, archive: { _, output in
                                            defer { workFinished.yield(()) }
                                            try Data([7]).write(to: output)
                                            workStarted.yield(output)
                                            for await _ in wait { }
                                        })
        defer { release.finish(); transfer.stop() }
        let window = try #require(transfer.prepareWindow(shelf.items, language: .english))
        let host = try #require(window.contentView)
        await Self.layout(host)
        let idleHeight = host.frame.height
        transfer.start(shelf.items, language: .english)
        var inputs = entered.makeAsyncIterator()
        let output = try #require(await inputs.next())
        await Self.layout(host)
        #expect(transfer.state == .preparing)
        #expect(host.frame.height < idleHeight && abs(host.frame.height - host.fittingSize.height) < 1)
        if useEscape { window.cancelOperation(nil) }
        else { window.performClose(nil) }
        #expect(transfer.state == .idle)
        #expect(!FileManager.default.fileExists(atPath: output.deletingLastPathComponent().path))
        release.finish()
        var completions = finished.makeAsyncIterator()
        _ = await completions.next()
        #expect(transfer.state == .idle && !window.isVisible)
    }

    @Test @MainActor
    func prepareFileDeferRemovesStagingDirectoryAfterEagerCleanupFails() async throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let settings = try Self.settings()
        let folder = root.appendingPathComponent("folder", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        let shelf = FileShelfStore(storageURL: root.appendingPathComponent("shelf.json"))
        try #require(shelf.add([folder]) == 1)

        let (entered, workStarted) = AsyncStream.makeStream(of: URL.self)
        let (finished, workFinished) = AsyncStream.makeStream(of: Void.self)
        let gateState = OSAllocatedUnfairLock<(released: Bool, continuation: CheckedContinuation<Void, Never>?)>(
            initialState: (false, nil)
        )
        let release: @Sendable () -> Void = {
            let continuation = gateState.withLock { state -> CheckedContinuation<Void, Never>? in
                state.released = true
                defer { state.continuation = nil }
                return state.continuation
            }
            continuation?.resume()
        }
        let transfer = ShelfLANTransfer(
            shelf: shelf,
            settings: settings,
            address: { Self.loopback },
            temporaryDirectory: root,
            archive: { _, output in
                let directory = output.deletingLastPathComponent()
                defer {
                    try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
                    workFinished.yield(())
                }
                try Data([7]).write(to: output)
                try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: directory.path)
                workStarted.yield(directory)
                await withCheckedContinuation { continuation in
                    let shouldResume = gateState.withLock { state -> Bool in
                        if !state.released { state.continuation = continuation }
                        return state.released
                    }
                    if shouldResume { continuation.resume() }
                }
            }
        )
        defer { release(); transfer.stop() }

        transfer.start(shelf.items, language: .english)
        var inputs = entered.makeAsyncIterator()
        let directory = try #require(await inputs.next())
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path) }

        transfer.stop()
        #expect(FileManager.default.fileExists(atPath: directory.path))

        release()
        var completions = finished.makeAsyncIterator()
        _ = await completions.next()

        let deadline = ContinuousClock.now.advanced(by: .seconds(2))
        while FileManager.default.fileExists(atPath: directory.path), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(!FileManager.default.fileExists(atPath: directory.path))
    }

    @Test(arguments: [false, true]) @MainActor
    func closingTheWindowRevokesTheDownloadLink(useEscape: Bool) async throws {
        _ = NSApplication.shared
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let settings = try Self.settings()
        let shelf = FileShelfStore(storageURL: root.appendingPathComponent("shelf.json"))
        let file = root.appendingPathComponent("file")
        try Data([1]).write(to: file)
        try #require(shelf.add([file]) == 1)
        let transfer = ShelfLANTransfer(shelf: shelf, settings: settings, address: { Self.loopback })
        defer { transfer.stop() }
        let window = try #require(transfer.prepareWindow(shelf.items, language: .english))
        let (states, updates) = AsyncStream.makeStream(of: ShelfLANTransfer.State.self)
        let subscription = transfer.$state.sink { updates.yield($0) }
        defer { subscription.cancel(); updates.finish() }
        var state = states.makeAsyncIterator()
        #expect(await state.next() == .idle)
        transfer.start(shelf.items, language: .english)
        #expect(await state.next() == .preparing)
        let link = try Self.activeURL(await state.next())
        if useEscape { window.cancelOperation(nil) }
        else { window.performClose(nil) }
        #expect(transfer.state == .idle)
        let session = Self.client()
        defer { session.invalidateAndCancel() }
        await #expect(throws: (any Error).self) { _ = try await Self.request(link, method: "POST", session: session) }
        #expect(!window.isVisible)
    }

    @MainActor private static func layout(_ host: NSView) async {
        for _ in 0..<5 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }
    }

    @MainActor private static func value(_ object: NSObject, _ key: String) -> Any? {
        object.responds(to: NSSelectorFromString(key)) ? object.value(forKey: key) : nil
    }

    @MainActor private static func accessibilityObjects(_ object: NSObject) -> [NSObject] {
        [object] + (value(object, "accessibilityChildren") as? [NSObject] ?? []).flatMap(accessibilityObjects)
    }

    @Test(arguments: [
        "POST /other HTTP/1.1\r\nHost: 127.0.0.1:1234\r\n\r\n",
        "POST /secret/../other HTTP/1.1\r\nHost: 127.0.0.1:1234\r\n\r\n",
        "POST /secret?path=%2Fetc HTTP/1.1\r\nHost: 127.0.0.1:1234\r\n\r\n",
        "POST http://127.0.0.1:1234/secret HTTP/1.1\r\nHost: 127.0.0.1:1234\r\n\r\n",
        "POST /secret HTTP/1.1\r\nHost: foreign.invalid\r\n\r\n",
        "POST /secret HTTP/1.1\r\nHost: 127.0.0.1:1234\r\nHost: 127.0.0.1:1234\r\n\r\n",
        "POST /secret HTTP/1.1\r\nHost : 127.0.0.1:1234\r\n\r\n",
        "POST /secret HTTP/1.1\r\nHost: 127.0.0.1:1234\r\nContent-Length: 1\r\n\r\n",
        "POST /secret HTTP/1.1\r\nHost: 127.0.0.1:1234\r\nContent-Length: 0\r\nContent-Length: 0\r\n\r\n",
        "POST /secret HTTP/1.1\r\nHost: 127.0.0.1:1234\r\nTransfer-Encoding: chunked\r\n\r\n",
        "POST /secret HTTP/1.1\r\nHost: 127.0.0.1:1234\r\n\r\nGET /secret HTTP/1.1\r\n\r\n",
        "POST /secret HTTP/1.1\r\nHost: 127.0.0.1:1234\r\nExpect: 100-continue\r\n\r\n",
        "PUT /secret HTTP/1.1\r\nHost: 127.0.0.1:1234\r\n\r\n",
        "POST /secret HTTP/1.1\r\n\r\n",
    ])
    func ambiguousOrUnauthorizedRequestsCannotDownload(_ request: String) throws {
        let data = Data(request.utf8)
        let end = try #require(data.range(of: ShelfLANHTTP.separator))
        let result = ShelfLANHTTP.request(data, headerEnd: end, route: "/secret", authority: "127.0.0.1:1234")
        #expect(result == .badRequest || result == .notFound || result == .methodNotAllowed)
    }

    @Test func filenameEscapesThePreviewAndCannotInjectAHeader() {
        let name = "<x>& café\r\nX-Fake: value.png"
        let disposition = ShelfLANHTTP.disposition(for: name)
        #expect(!disposition.contains("\r") && !disposition.contains("\n"))
        #expect(disposition.contains("caf%C3%A9%0D%0AX-Fake%3A%20value.png"))
        let page = ShelfLANHTTP.preview(filename: name, button: "تنزيل", locale: "ar", rightToLeft: true)
        let html = String(decoding: page, as: UTF8.self)
        #expect(html.contains(#"lang="ar" dir="rtl""#))
        #expect(html.contains("&lt;x&gt;&amp; café"))
        #expect(html.contains(#"<form method="post">"#))
        #expect(!html.contains("<x>"))
    }

    @Test @MainActor func displayedQRCodeContainsTheCompleteLink() throws {
        let url = try #require(URL(string: "http://192.168.1.42:64000/cd9529af-1166-4026-bcf1-53ca6d847bc6"))
        let image = try #require(ShelfLANTransfer.qrImage(url))
        let request = VNDetectBarcodesRequest()
        request.symbologies = [.qr]
        try VNImageRequestHandler(cgImage: image).perform([request])
        #expect(request.results?.first?.payloadStringValue == url.absoluteString)
    }

    @Test func localPeerMustBeOnTheBoundSubnet() {
        let address = ShelfLANAddress(host: IPv4Address("192.168.50.20")!, mask: UInt32(0xff_ff_ff_00).bigEndian)
        #expect(address.contains(.hostPort(host: "192.168.50.80", port: .http)))
        #expect(!address.contains(.hostPort(host: "192.168.51.80", port: .http)))
        #expect(!address.contains(.hostPort(host: "::1", port: .http)))
    }

    @Test func refusesSymbolicLinksAndNonRegularFilesBeforeOpeningAListener() throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("file")
        try Data([1]).write(to: file)
        let symlink = root.appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: symlink, withDestinationURL: file)
        let fifo = root.appendingPathComponent("fifo")
        try #require(mkfifo(fifo.path, 0o600) == 0)
        #expect(throws: (any Error).self) { _ = try ShelfLANTransferFile(url: symlink) }
        #expect(throws: (any Error).self) { _ = try ShelfLANTransferFile(url: fifo) }
    }

    @Test func independentRequestsKeepDownloadingTheSelectedBytes() async throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("café.png")
        let wanted = Data((0..<(700 * 1024)).map { UInt8(truncatingIfNeeded: $0) })
        try wanted.write(to: file)
        let (server, stream) = try Self.startServer(file)
        defer { server.cancel() }
        var events = stream.makeAsyncIterator()
        let url = try Self.readyURL(await events.next())
        #expect(url.host == "127.0.0.1")
        let session = Self.client()
        defer { session.invalidateAndCancel() }

        // The handle remains tied to the selected inode. Appending data cannot enlarge the response.
        let selected = root.appendingPathComponent("selected.png")
        try FileManager.default.moveItem(at: file, to: selected)
        let writer = try FileHandle(forWritingTo: selected)
        try writer.seekToEnd()
        try writer.write(contentsOf: Data("extra".utf8))
        try writer.close()
        try Data("replacement".utf8).write(to: file)

        let (head, headResponse) = try await Self.request(url, method: "HEAD", session: session)
        #expect(head.isEmpty && headResponse.statusCode == 200)
        let (preview, previewResponse) = try await Self.request(url, method: "GET", session: session)
        #expect(preview == Self.preview)
        #expect(previewResponse.value(forHTTPHeaderField: "Cache-Control") == "no-store")
        #expect(previewResponse.value(forHTTPHeaderField: "Content-Disposition") == nil)
        let (_, unknown) = try await Self.request(url.appendingPathComponent("other"), method: "POST", session: session)
        #expect(unknown.statusCode == 404)

        for _ in 0..<2 {
            let (body, headers) = try await Self.request(url, method: "POST", session: session)
            #expect(body == wanted && headers.statusCode == 200)
            #expect(headers.value(forHTTPHeaderField: "Content-Disposition") == ShelfLANHTTP.disposition(for: "café.png"))
            #expect(headers.value(forHTTPHeaderField: "Content-Length") == String(wanted.count))
            let (page, response) = try await Self.request(url, method: "GET", session: session)
            #expect(page == Self.preview && response.statusCode == 200)
        }
    }

    @Test func stalledAndDisconnectedClientsDoNotInterruptOtherDownloads() async throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("file")
        var wanted = Data(count: 32 * 1024 * 1024)
        wanted[0] = 1
        wanted[256 * 1024] = 2
        wanted[wanted.count - 1] = 3
        try wanted.write(to: file)
        let (server, stream) = try Self.startServer(file)
        defer { server.cancel() }
        var events = stream.makeAsyncIterator()
        let url = try Self.readyURL(await events.next())
        let port = try #require(url.port)
        let request = "POST \(url.path) HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\nContent-Length: 0\r\n\r\n"
        let (response, first) = try await Self.openRawRequest(request, url: url)
        defer { first.cancel() }
        #expect(response.hasPrefix("HTTP/1.1 200 "))

        let session = Self.client()
        defer { session.invalidateAndCancel() }
        let (page, preview) = try await Self.request(url, method: "GET", session: session)
        #expect(page == Self.preview && preview.statusCode == 200)
        let (body, second) = try await Self.request(url, method: "POST", session: session)
        #expect(body == wanted && second.statusCode == 200)
        first.cancel()
        let (retry, retryResponse) = try await Self.request(url, method: "POST", session: session)
        #expect(retry == wanted && retryResponse.statusCode == 200)
    }

    @Test func completedDownloadsReleaseSlotsEvenIfClientsKeepTheirWriteSideOpen() async throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("file")
        try Data([1]).write(to: file)
        let (server, stream) = try Self.startServer(file)
        defer { server.cancel() }
        var events = stream.makeAsyncIterator()
        let url = try Self.readyURL(await events.next())
        let port = try #require(url.port)
        let request = "POST \(url.path) HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\nContent-Length: 0\r\n\r\n"
        var clients: [NWConnection] = []
        defer { clients.forEach { $0.cancel() } }
        for _ in 0..<13 {
            let (response, client) = try await Self.openRawRequest(request, url: url, endRequest: false)
            clients.append(client)
            #expect(response.hasPrefix("HTTP/1.1 200 "))
        }
    }

    @Test func truncatedAndOversizedHeadersCannotClaimTheDownload() async throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("file")
        try Data([1]).write(to: file)
        let (server, stream) = try Self.startServer(file)
        defer { server.cancel() }
        var events = stream.makeAsyncIterator()
        let url = try Self.readyURL(await events.next())
        let authority = "127.0.0.1:\(try #require(url.port))"
        let incomplete = "POST \(url.path) HTTP/1.1\r\nHost: \(authority)\r\n"
        let oversized = incomplete + "X-Long: " + String(repeating: "x", count: ShelfLANHTTP.headerLimit)
        let bad = try await Self.rawRequest(incomplete, url: url)
        #expect(bad.hasPrefix("HTTP/1.1 400 "))
        let tooLarge = try await Self.rawRequest(oversized, url: url)
        #expect(tooLarge.hasPrefix("HTTP/1.1 431 "))

        let session = Self.client()
        defer { session.invalidateAndCancel() }
        let (payload, _) = try await Self.request(url, method: "POST", session: session)
        #expect(payload == Data([1]))
    }

    @Test(arguments: [0.5, 1.0])
    func configuredExpirationRevokesAUsedLink(lifetime: TimeInterval) async throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("file")
        try Data().write(to: file)
        let started = Date()
        let (server, stream) = try Self.startServer(file, lifetime: lifetime)
        defer { server.cancel() }
        var events = stream.makeAsyncIterator()
        guard case .ready(let url, let expiry) = await events.next() else {
            Issue.record("Expected the listener to report its deadline")
            return
        }
        #expect(expiry >= started.addingTimeInterval(lifetime))
        #expect(expiry <= Date().addingTimeInterval(lifetime))
        let session = Self.client()
        defer { session.invalidateAndCancel() }
        let (data, response) = try await Self.request(url, method: "POST", session: session)
        #expect(data.isEmpty && response.statusCode == 200)
        #expect(await events.next() == .expired)
        await #expect(throws: (any Error).self) { _ = try await Self.request(url, method: "POST", session: session) }
    }

    @Test func readFailureRevokesTheLinkAndARecreatedShareCanSucceed() async throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("file")
        try Data([7, 3]).write(to: file)
        let (server, stream) = try Self.startServer(file)
        defer { server.cancel() }
        var events = stream.makeAsyncIterator()
        let staleURL = try Self.readyURL(await events.next())
        let writer = try FileHandle(forWritingTo: file)
        try writer.truncate(atOffset: 0)
        try writer.close()
        let session = Self.client()
        defer { session.invalidateAndCancel() }

        await #expect(throws: (any Error).self) { _ = try await Self.request(staleURL, method: "POST", session: session) }
        #expect(await events.next() == .failed)
        let (retry, retryStream) = try Self.startServer(file)
        defer { retry.cancel() }
        var retryEvents = retryStream.makeAsyncIterator()
        let url = try Self.readyURL(await retryEvents.next())
        #expect(url.path != staleURL.path)
        let (payload, response) = try await Self.request(url, method: "POST", session: session)
        #expect(payload.isEmpty && response.statusCode == 200)
    }

    @Test @MainActor func defaultOnAndExplicitOptOutDoNotProbeUntilRequested() async throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let settings = try Self.settings()
        let shelf = FileShelfStore(storageURL: root.appendingPathComponent("shelf.json"))
        let file = root.appendingPathComponent("file")
        try Data([1]).write(to: file)
        try #require(shelf.add([file]) == 1)
        var lookups = 0
        let transfer = ShelfLANTransfer(shelf: shelf, settings: settings, address: { lookups += 1; return nil })
        #expect(transfer.isEnabled && transfer.state == .idle && lookups == 0)
        settings.settings.shelfLANTransferEnabled = false
        transfer.start(shelf.items, language: .english)
        #expect(!transfer.isEnabled && transfer.state == .idle && lookups == 0)

        settings.settings.shelfLANTransferEnabled = true
        #expect(transfer.isEnabled && transfer.state == .idle && lookups == 0)
        transfer.start([], language: .english)
        guard case .failed = transfer.state else { Issue.record("Missing unsupported selection status"); return }
        #expect(lookups == 0)
        transfer.start(shelf.items, language: .english)
        #expect(transfer.state == .failed("Connect your Mac to Wi-Fi or Ethernet with an IPv4 address"))
        #expect(lookups == 1)
    }

    @Test(arguments: ["", " ", "0", "61", "+1", "-1", "1.5", "1 0", "1\n0", "abc", String(Int.max) + "0"]) @MainActor
    func invalidExpiryInputDoesNotProduceMinutes(_ input: String) {
        #expect(ShelfLANTransfer.parseExpiryMinutes(input) == nil)
    }

    @Test(arguments: zip(["1", "６０", " \t١٠\n"], [1, 60, 10])) @MainActor
    func enteredMinutesReachTheListenerAndDisablingRevokesIt(input: String, minutes: Int) async throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let settings = try Self.settings()
        let shelf = FileShelfStore(storageURL: root.appendingPathComponent("shelf.json"))
        let file = root.appendingPathComponent("file")
        try Data([1]).write(to: file)
        try #require(shelf.add([file]) == 1)
        settings.settings.shelfLANTransferEnabled = true
        let transfer = ShelfLANTransfer(shelf: shelf, settings: settings, address: { Self.loopback })
        defer { transfer.stop() }
        let (states, updates) = AsyncStream.makeStream(of: ShelfLANTransfer.State.self)
        let subscription = transfer.$state.sink { updates.yield($0) }
        defer { subscription.cancel(); updates.finish() }
        var state = states.makeAsyncIterator()
        #expect(await state.next() == .idle)
        let enteredMinutes = try #require(ShelfLANTransfer.parseExpiryMinutes(input))
        #expect(enteredMinutes == minutes)
        let started = Date()
        transfer.start(shelf.items, language: .english, expiresAfterMinutes: enteredMinutes)
        #expect(await state.next() == .preparing)
        guard case .ready(let first, let expiry) = await state.next() else {
            Issue.record("Expected a ready link with the chosen expiry")
            return
        }
        #expect(expiry >= started.addingTimeInterval(TimeInterval(minutes * 60)))
        #expect(expiry <= Date().addingTimeInterval(TimeInterval(minutes * 60)))
        let session = Self.client()
        defer { session.invalidateAndCancel() }
        let (body, response) = try await Self.request(first, method: "POST", session: session)
        #expect(body == Data([1]) && response.statusCode == 200)
        #expect(transfer.state == .ready(first, expiresAt: expiry))
        settings.settings.shelfLANTransferEnabled = false
        #expect(transfer.state == .idle)
        #expect(await state.next() == .idle)
        await #expect(throws: (any Error).self) { _ = try await Self.request(first, method: "POST", session: session) }

        settings.settings.shelfLANTransferEnabled = true
        transfer.start(shelf.items, language: .english)
        #expect(await state.next() == .preparing)
        let retry = try Self.activeURL(await state.next())
        #expect(retry.path != first.path)
        transfer.stop()
        #expect(transfer.state == .idle)
        await #expect(throws: (any Error).self) { _ = try await Self.request(retry, method: "POST", session: session) }
    }

    @Test @MainActor func cancellationUnlinksAnInProgressArchiveAndRejectsItsStaleResult() async throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let settings = try Self.settings()
        settings.settings.shelfLANTransferEnabled = true
        let folder = root.appendingPathComponent("folder", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        let shelf = FileShelfStore(storageURL: root.appendingPathComponent("shelf.json"))
        try #require(shelf.add([folder]) == 1)
        let (entered, workStarted) = AsyncStream.makeStream(of: URL.self)
        let (wait, release) = AsyncStream.makeStream(of: Void.self)
        let (finished, workFinished) = AsyncStream.makeStream(of: Void.self)
        let transfer = ShelfLANTransfer(shelf: shelf, settings: settings, address: { Self.loopback },
                                        temporaryDirectory: root, archive: { _, output in
                                            defer { workFinished.yield(()) }
                                            try Data([7]).write(to: output)
                                            workStarted.yield(output)
                                            for await _ in wait { }
                                        })
        defer { release.finish(); transfer.stop() }
        transfer.start(shelf.items, language: .english)
        var inputs = entered.makeAsyncIterator()
        let output = try #require(await inputs.next())
        #expect(FileManager.default.fileExists(atPath: output.path))
        settings.settings.fileShelfEnabled = false
        #expect(transfer.state == .idle)
        #expect(!FileManager.default.fileExists(atPath: output.deletingLastPathComponent().path))
        var completions = finished.makeAsyncIterator()
        _ = await completions.next()
        #expect(transfer.state == .idle)
    }

    @Test @MainActor func archiveFailureRemovesPartialOutputBeforeRetry() async throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let settings = try Self.settings()
        settings.settings.shelfLANTransferEnabled = true
        let folder = root.appendingPathComponent("folder", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        let shelf = FileShelfStore(storageURL: root.appendingPathComponent("shelf.json"))
        try #require(shelf.add([folder]) == 1)
        let failure = CocoaError(.fileWriteOutOfSpace)
        let transfer = ShelfLANTransfer(shelf: shelf, settings: settings, address: { Self.loopback },
                                        temporaryDirectory: root, archive: { _, output in
                                            try Data([1]).write(to: output)
                                            throw failure
                                        })
        defer { transfer.stop() }
        let (states, updates) = AsyncStream.makeStream(of: ShelfLANTransfer.State.self)
        let subscription = transfer.$state.sink { updates.yield($0) }
        defer { subscription.cancel(); updates.finish() }
        var state = states.makeAsyncIterator()
        #expect(await state.next() == .idle)
        for _ in 0..<2 {
            transfer.start(shelf.items, language: .english)
            #expect(await state.next() == .preparing)
            #expect(await state.next() == .failed(failure.localizedDescription))
            let children = try FileManager.default.contentsOfDirectory(atPath: root.path)
            #expect(!children.contains { $0.hasPrefix("zisla-shelf-lan-") })
        }
    }

    @Test(arguments: [false, true]) @MainActor func foldersAndMixedSelectionsUseTheExistingZIPPath(includeFile: Bool) async throws {
        let root = try Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let settings = try Self.settings()
        settings.settings.shelfLANTransferEnabled = true
        let folder = root.appendingPathComponent("folder", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        let nested = folder.appendingPathComponent("nested.txt")
        try Data("nested".utf8).write(to: nested)
        let second = root.appendingPathComponent("second.txt")
        try Data("second".utf8).write(to: second)
        let shelf = FileShelfStore(storageURL: root.appendingPathComponent("shelf.json"))
        try #require(shelf.add(includeFile ? [folder, second] : [folder]) == (includeFile ? 2 : 1))

        let transfer = ShelfLANTransfer(shelf: shelf, settings: settings, address: { Self.loopback }, temporaryDirectory: root)
        defer { transfer.stop() }
        let (states, updates) = AsyncStream.makeStream(of: ShelfLANTransfer.State.self)
        let subscription = transfer.$state.sink { updates.yield($0) }
        defer { subscription.cancel(); updates.finish() }
        transfer.start(shelf.items, language: .english)
        var state = states.makeAsyncIterator()
        #expect(await state.next() == .idle)
        #expect(await state.next() == .preparing)
        let link = try Self.activeURL(await state.next())
        let session = Self.client()
        defer { session.invalidateAndCancel() }
        let (data, response) = try await Self.request(link, method: "POST", session: session)
        let filename = includeFile ? "Archive.zip" : "folder.zip"
        #expect(response.value(forHTTPHeaderField: "Content-Disposition")?.contains(filename) == true)
        #expect(data.prefix(4) == Data([0x50, 0x4b, 0x03, 0x04]))
        let (repeated, repeatedResponse) = try await Self.request(link, method: "POST", session: session)
        #expect(repeated == data && repeatedResponse.statusCode == 200)
        #expect(try Self.activeURL(transfer.state) == link)
        let archive = root.appendingPathComponent("download.zip")
        try data.write(to: archive)
        let files = try await AIAgentProcessRunner.run(executableURL: URL(fileURLWithPath: "/usr/bin/unzip"),
                                                       arguments: ["-Z1", archive.path], workingDirectoryURL: root)
        #expect(files.status == 0)
        let entries = String(decoding: files.standardOutput, as: UTF8.self).split(separator: "\n")
        #expect(entries.contains("folder/nested.txt"))
        #expect(entries.contains("second.txt") == includeFile)
        let children = try FileManager.default.contentsOfDirectory(atPath: root.path)
        #expect(!children.contains { $0.hasPrefix("zisla-shelf-lan-") })
    }

    private static let loopback = ShelfLANAddress(host: .loopback, mask: .max)
    private static let preview = ShelfLANHTTP.preview(filename: "café.png", button: "Download", locale: "en", rightToLeft: false)

    private static func temporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("ShelfLANTransferTests-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        return directory
    }

    @MainActor private static func settings() throws -> FeatureSettingsStore {
        let suite = "ShelfLANTransferTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        // These tests drive in-memory settings and deliberately avoid the persistence debounce.
        return FeatureSettingsStore(defaults: defaults, persistenceDelay: .seconds(3600))
    }

    private static func startServer(_ url: URL, lifetime: TimeInterval = 10) throws
        -> (ShelfLANTransferServer, AsyncStream<ShelfLANTransferServer.Event>) {
        let (events, updates) = AsyncStream.makeStream(of: ShelfLANTransferServer.Event.self)
        let server = try ShelfLANTransferServer(address: loopback, file: ShelfLANTransferFile(url: url),
                                                page: preview, lifetime: lifetime) { updates.yield($0) }
        server.start()
        return (server, events)
    }

    private static func readyURL(_ event: ShelfLANTransferServer.Event?) throws -> URL {
        guard case .ready(let url, _) = event else { throw CocoaError(.fileReadUnknown) }
        return url
    }

    private static func activeURL(_ state: ShelfLANTransfer.State?) throws -> URL {
        guard case .ready(let url, _) = state else {
            Issue.record("Expected a listening link. Observed \(String(describing: state))")
            throw CocoaError(.fileReadUnknown)
        }
        return url
    }

    private static func client() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 5
        configuration.timeoutIntervalForResource = 5
        configuration.connectionProxyDictionary = [:]
        return URLSession(configuration: configuration)
    }

    private static func request(_ url: URL, method: String, session: URLSession) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: url)
        request.httpMethod = method
        let (data, response) = try await session.data(for: request)
        return (data, try #require(response as? HTTPURLResponse))
    }

    private static func rawRequest(_ head: String, url: URL) async throws -> String {
        let (response, connection) = try await openRawRequest(head, url: url)
        connection.cancel()
        return response
    }

    private static func openRawRequest(_ head: String, url: URL, endRequest: Bool = true) async throws -> (String, NWConnection) {
        let number = try #require(url.port)
        let port = try #require(NWEndpoint.Port(rawValue: UInt16(number)))
        let connection = NWConnection(host: "127.0.0.1", port: port, using: .tcp)
        let queue = DispatchQueue(label: "ShelfLANTransferTests.rawRequest")
        let response: String = try await withCheckedThrowingContinuation { continuation in
            connection.start(queue: queue)
            connection.send(content: Data(head.utf8), contentContext: endRequest ? .finalMessage : .defaultMessage, isComplete: true,
                            completion: .contentProcessed { sendError in
                                if let sendError { continuation.resume(throwing: sendError); return }
                                connection.receive(minimumIncompleteLength: 12, maximumLength: 1024) { data, _, _, error in
                                    if let error { continuation.resume(throwing: error) }
                                    else { continuation.resume(returning: String(decoding: data ?? Data(), as: UTF8.self)) }
                                }
                            })
            queue.asyncAfter(deadline: .now() + 5) { connection.cancel() }
        }
        return (response, connection)
    }
}
