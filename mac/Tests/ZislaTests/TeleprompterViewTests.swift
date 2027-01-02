import AppKit
import Darwin
import SwiftUI
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

@MainActor
@Suite(.serialized)
struct TeleprompterViewTests {
    @Test(arguments: [NSSize(width: 480, height: 360), NSSize(width: 760, height: 640)],
          [LayoutDirection.leftToRight, .rightToLeft])
    func closeButtonUsesTopRightCornerAndDismissesOnce(size: NSSize, direction: LayoutDirection) async throws {
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let key = "toolbox.teleprompterScript"
        let defaults = UserDefaults.standard
        let previousValue = defaults.object(forKey: key)
        defaults.set("", forKey: key)
        defer {
            if let previousValue {
                defaults.set(previousValue, forKey: key)
            } else {
                defaults.removeObject(forKey: key)
            }
        }

        var closeCount = 0
        let host = NSHostingView(rootView: TeleprompterView(onClose: { closeCount += 1 })
            .environment(\.layoutDirection, direction)
            .frame(width: size.width, height: size.height))
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -100_000, y: -100_000), size: size),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.contentView = nil; window.close() }
        for _ in 0..<3 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }

        func closeButton(in object: NSObject) -> NSObject? {
            if object.responds(to: NSSelectorFromString("accessibilityHelp")),
               object.value(forKey: "accessibilityHelp") as? String == AppLocalization.text("关闭提词器") {
                return object
            }
            guard object.responds(to: NSSelectorFromString("accessibilityChildren")) else { return nil }
            return (object.value(forKey: "accessibilityChildren") as? [NSObject] ?? [])
                .lazy.compactMap { closeButton(in: $0) }.first
        }
        let button = try #require(closeButton(in: host), "The empty teleprompter must expose its close button")
        let element = try #require(button as? any NSAccessibilityElementProtocol)
        let frame = element.accessibilityFrame()
        let bounds = window.convertToScreen(host.convert(host.bounds, to: nil))
        #expect(abs(bounds.maxX - frame.maxX - 8) < 1, "Close must match the mirror's right inset")
        #expect(abs(bounds.maxY - frame.maxY - 8) < 1, "Close must match the mirror's top inset")
        func press() {
            button.performSelector(onMainThread: NSSelectorFromString("accessibilityPerformPress"), with: nil, waitUntilDone: true)
        }
        press()
        #expect(closeCount == 1)
        #expect(defaults.string(forKey: key) == "", "Closing must preserve the script")
    }

    @Test
    func editingTextViewPersistsScript() async throws {
        let key = "toolbox.teleprompterScript"
        let defaults = UserDefaults.standard
        let previousValue = defaults.object(forKey: key)
        defaults.set("原文", forKey: key)
        defer {
            if let previousValue {
                defaults.set(previousValue, forKey: key)
            } else {
                defaults.removeObject(forKey: key)
            }
        }

        let hostingView = NSHostingView(rootView:
            TeleprompterView(onClose: {})
                .frame(width: 760, height: 640))
        let textView = try await waitForTextView(in: hostingView)
        #expect(textView.isEditable)

        textView.setSelectedRange(NSRange(location: textView.string.utf16.count, length: 0))
        textView.insertText(" 新增", replacementRange: textView.selectedRange())

        for _ in 0..<20 where defaults.string(forKey: key) != "原文 新增" {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(defaults.string(forKey: key) == "原文 新增")
    }

    @Test
    func recordingPrompterKeepsItsScriptAndFormattingSeparate() async throws {
        let suite = "dev.wzz.zisla.test.prompter.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("Toolbox", forKey: "toolbox.teleprompterScript")
        defaults.set("Private", forKey: "screenRecording.teleprompterScript")
        defaults.set(48, forKey: "screenRecording.teleprompterFontSize")
        defaults.set(true, forKey: "screenRecording.teleprompterCentered")
        let model = ScreenRecordingStudioModel()
        defer { model.shutdown() }
        let header = ScreenRecordingTeleprompterHeader(model: model, windowID: 17)
        let host = NSHostingView(rootView: TeleprompterView(recordingHeader: header, onClose: {})
            .defaultAppStorage(defaults).frame(width: 400, height: 180))
        let editor = try await waitForTextView(in: host)
        #expect(editor.string == "Private")
        #expect(editor.font?.pointSize == 48 && editor.alignment == .center)
        editor.insertText("!", replacementRange: NSRange(location: editor.string.utf16.count, length: 0))
        #expect(defaults.string(forKey: "screenRecording.teleprompterScript") == "Private!")
        let toolboxHost = NSHostingView(rootView: TeleprompterView(onClose: {})
            .defaultAppStorage(defaults).frame(width: 480, height: 360))
        let toolbox = try await waitForTextView(in: toolboxHost)
        #expect(toolbox.string == "Toolbox" && toolbox.font?.pointSize == 34)
    }

    @Test
    func recordingPrompterDefaultsMatchReadableCompactPreset() async throws {
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let suite = "dev.wzz.zisla.test.prompter.defaults.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let model = ScreenRecordingStudioModel()
        defer { model.shutdown() }
        let header = ScreenRecordingTeleprompterHeader(model: model, windowID: 17)
        let host = NSHostingView(rootView: TeleprompterView(recordingHeader: header, onClose: {})
            .defaultAppStorage(defaults).frame(width: 400, height: 180))
        let editor = try await waitForTextView(in: host)
        #expect((editor.typingAttributes[.font] as? NSFont)?.pointSize == 18)
        let paragraph = try #require(editor.typingAttributes[.paragraphStyle] as? NSParagraphStyle)
        #expect(paragraph.lineSpacing == 3)
        #expect(paragraph.alignment == .natural)

        let settingsHost = NSHostingView(rootView: TeleprompterView(recordingHeader: header, onClose: {}).recordingSettings
            .defaultAppStorage(defaults))
        let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -100_000, y: -100_000), size: CGSize(width: 300, height: 320)),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = settingsHost
        defer { window.contentView = nil; window.close() }
        for _ in 0..<3 {
            settingsHost.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }
        func controlValue(named name: String, in object: NSObject) -> Double? {
            let label = object.responds(to: NSSelectorFromString("accessibilityLabel"))
                ? object.value(forKey: "accessibilityLabel") as? String : nil
            let title = object.responds(to: NSSelectorFromString("accessibilityTitle"))
                ? object.value(forKey: "accessibilityTitle") as? String : nil
            if (label == name || title == name),
               object.responds(to: NSSelectorFromString("accessibilityValue")),
               let number = object.value(forKey: "accessibilityValue") as? NSNumber {
                return number.doubleValue
            }
            guard object.responds(to: NSSelectorFromString("accessibilityChildren")) else { return nil }
            return (object.value(forKey: "accessibilityChildren") as? [NSObject] ?? [])
                .lazy.compactMap { controlValue(named: name, in: $0) }.first
        }
        #expect(controlValue(named: AppLocalization.text("字号"), in: settingsHost) == 18)
        #expect(controlValue(named: AppLocalization.text("行距"), in: settingsHost) == 3)
        #expect(controlValue(named: AppLocalization.text("透明度"), in: settingsHost) == 1)
        #expect(controlValue(named: AppLocalization.text("背景透明度"), in: settingsHost) == 0.5)
        #expect(controlValue(named: AppLocalization.text("居中"), in: settingsHost) == 0)
        #expect(controlValue(named: AppLocalization.text("水平镜像"), in: settingsHost) == 0)
    }

    @Test(arguments: [ColorScheme.light, .dark])
    func recordingSettingsKeepLabelsAndValuesReadable(scheme: ColorScheme) throws {
        let renderer = ImageRenderer(content: TeleprompterView(onClose: {}).recordingSettings
            .foregroundStyle(.white)
            .background(scheme == .light ? Color.white : Color.black)
            .environment(\.colorScheme, scheme))
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        let middle = bitmap.pixelsWide / 2
        // Sample the first label and value above the slider so the track cannot satisfy the check.
        for (part, columns) in [("label", 0..<middle), ("value", middle..<bitmap.pixelsWide)] {
            let hasText = (16..<32).contains { y in
                columns.contains { x in
                    guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return false }
                    return scheme == .light ? color.brightnessComponent < 0.65 : color.brightnessComponent > 0.35
                }
            }
            #expect(hasText, "The font size \(part) must contrast with the popover in \(scheme) mode")
        }
    }

    @Test
    func changingStylePreservesTheScriptAndSelection() throws {
        let scroll = TeleprompterScrollContainer()
        let editor = try #require(scroll.documentView as? NSTextView)
        let script = "提词 🎙️\nمرحبا\nLast line"
        #expect(scroll.setScript("", style: .init()))
        #expect((editor.typingAttributes[.font] as? NSFont)?.pointSize == 34)
        #expect(scroll.setScript(script, style: .init()))
        let selection = NSRange(location: 0, length: 2)
        editor.setSelectedRange(selection)
        for style in [TeleprompterTextStyle(fontSize: 96, lineSpacing: 40, centered: true),
                      .init(fontSize: 16, lineSpacing: 0)] {
            #expect(!scroll.setScript(script, style: style), "A style adjustment must not rewind playback")
            #expect(editor.string == script && editor.selectedRange() == selection)
            let attributes = try #require(editor.textStorage?.attributes(at: script.utf16.count - 1, effectiveRange: nil))
            #expect((attributes[.font] as? NSFont)?.pointSize == style.fontSize)
            let paragraph = try #require(attributes[.paragraphStyle] as? NSParagraphStyle)
            #expect(paragraph.lineSpacing == style.lineSpacing)
            #expect(paragraph.alignment == (style.centered ? .center : .natural))
        }
    }

    @Test
    func durationInputSaturatesOverflowingComponents() {
        #expect(ToolboxModuleView.durationSeconds(hours: 1, minutes: 90, seconds: 2) == 9_002)
        #expect(
            ToolboxModuleView.durationSeconds(hours: .max, minutes: .max, seconds: .max)
                == ToolboxModuleView.maximumDurationSeconds
        )
    }

    @Test
    func droppedPlainTextFilesReadContentsInsteadOfPaths() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let txtURL = directory.appendingPathComponent("script.txt")
        try Data("  Opening line\nSecond line  ".utf8).write(to: txtURL)

        let mdURL = directory.appendingPathComponent("notes.md")
        try Data("# Heading\nBody".utf8).write(to: mdURL)

        let srtURL = directory.appendingPathComponent("captions.srt")
        try Data("1\n00:00:01,000 --> 00:00:02,000\nSubtitle line".utf8).write(to: srtURL)

        let vttURL = directory.appendingPathComponent("captions.vtt")
        try Data("WEBVTT\n\nCue line".utf8).write(to: vttURL)

        let lrcURL = directory.appendingPathComponent("lyrics.lrc")
        try Data("[00:01.00]Lyric line".utf8).write(to: lrcURL)

        let utf8BOMURL = directory.appendingPathComponent("utf8-bom.txt")
        try (Data([0xEF, 0xBB, 0xBF]) + Data("UTF-8 BOM text".utf8)).write(to: utf8BOMURL)

        let utf16LEURL = directory.appendingPathComponent("utf16-le.txt")
        let utf16LEPayload = try #require("UTF-16 LE text".data(using: .utf16LittleEndian))
        try (Data([0xFF, 0xFE]) + utf16LEPayload).write(to: utf16LEURL)

        let utf16BEURL = directory.appendingPathComponent("utf16-be.txt")
        let utf16BEPayload = try #require("UTF-16 BE text".data(using: .utf16BigEndian))
        try (Data([0xFE, 0xFF]) + utf16BEPayload).write(to: utf16BEURL)

        let symlinkURL = directory.appendingPathComponent("alias.txt")
        try FileManager.default.createSymbolicLink(at: symlinkURL, withDestinationURL: txtURL)

        let extensionlessTextURL = directory.appendingPathComponent("untitled-script")
        try Data("Extensionless HFS text".utf8).write(to: extensionlessTextURL)
        try FileManager.default.setAttributes(
            [.hfsTypeCode: OSType(0x5445_5854)],
            ofItemAtPath: extensionlessTextURL.path
        )

        let linkURL = try #require(URL(string: "https://example.invalid/script"))

        #expect(TeleprompterView.text(from: [.file(txtURL)]) == "Opening line\nSecond line")
        #expect(TeleprompterView.text(from: [.file(mdURL)]) == "# Heading\nBody")
        #expect(TeleprompterView.text(from: [.file(srtURL)]) == "1\n00:00:01,000 --> 00:00:02,000\nSubtitle line")
        #expect(TeleprompterView.text(from: [.file(vttURL)]) == "WEBVTT\n\nCue line")
        #expect(TeleprompterView.text(from: [.file(lrcURL)]) == "[00:01.00]Lyric line")
        let utf8BOMText = TeleprompterView.text(from: [.file(utf8BOMURL)])
        let utf16LEText = TeleprompterView.text(from: [.file(utf16LEURL)])
        let utf16BEText = TeleprompterView.text(from: [.file(utf16BEURL)])
        #expect(utf8BOMText == "UTF-8 BOM text" && !utf8BOMText.unicodeScalars.contains("\u{FEFF}"))
        #expect(utf16LEText == "UTF-16 LE text" && !utf16LEText.unicodeScalars.contains("\u{FEFF}"))
        #expect(utf16BEText == "UTF-16 BE text" && !utf16BEText.unicodeScalars.contains("\u{FEFF}"))
        #expect(TeleprompterView.text(from: [.file(symlinkURL)]) == "Opening line\nSecond line")
        #expect(TeleprompterView.text(from: [.file(extensionlessTextURL)]) == "Extensionless HFS text")
        #expect(
            TeleprompterView.text(from: [.text("  Intro  "), .link(linkURL), .file(mdURL)])
                == "Intro\n\nhttps://example.invalid/script\n\n# Heading\nBody"
        )
    }

    @Test
    func droppedImagesAndImageFilesAreIgnoredWhileMixedDropsKeepText() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let txtURL = directory.appendingPathComponent("script.txt")
        try Data("Spoken script".utf8).write(to: txtURL)

        let pngURL = directory.appendingPathComponent("photo.png")
        try Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]).write(to: pngURL)

        let textInsidePngURL = directory.appendingPathComponent("labeled.png")
        try Data("Plain text disguised as png".utf8).write(to: textInsidePngURL)

        let rawImage = Data([0x89, 0x50, 0x4E, 0x47])
        #expect(TeleprompterView.text(from: [.image(rawImage)]) == "")
        #expect(TeleprompterView.text(from: [.file(pngURL)]) == "")
        #expect(TeleprompterView.text(from: [.file(textInsidePngURL)]) == "")
        #expect(
            TeleprompterView.text(from: [.file(txtURL), .file(pngURL), .image(rawImage)])
                == "Spoken script"
        )
    }

    @Test
    func droppedUnsafeAndNonTextFilesAreRejectedSafely() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let pdfURL = directory.appendingPathComponent("slides.pdf")
        try Data("%PDF-1.7\nReadable text".utf8).write(to: pdfURL)

        let htmlURL = directory.appendingPathComponent("page.html")
        try Data("<p>Markup</p>".utf8).write(to: htmlURL)

        let rtfURL = directory.appendingPathComponent("notes.rtf")
        try Data("{\\rtf1 Hello}".utf8).write(to: rtfURL)

        let zipURL = directory.appendingPathComponent("archive.zip")
        try Data("PK\u{03}\u{04}text".utf8).write(to: zipURL)

        let binaryTxtURL = directory.appendingPathComponent("binary.txt")
        try (Data("hello".utf8) + Data([0x00]) + Data("world".utf8)).write(to: binaryTxtURL)

        let utf16NulURL = directory.appendingPathComponent("utf16-nul.txt")
        try Data([0xFF, 0xFE, 0x41, 0x00, 0x00, 0x00, 0x42, 0x00]).write(to: utf16NulURL)

        let invalidUTF8URL = directory.appendingPathComponent("invalid.txt")
        try Data([0xC3, 0x28, 0x80, 0xFF]).write(to: invalidUTF8URL)

        let emptyURL = directory.appendingPathComponent("empty.txt")
        try Data().write(to: emptyURL)

        let whitespaceURL = directory.appendingPathComponent("whitespace.txt")
        try (Data([0xEF, 0xBB, 0xBF]) + Data(" \n\t ".utf8)).write(to: whitespaceURL)

        let limitBytes = 512 * 1_024
        let exactLimitURL = directory.appendingPathComponent("exact-limit.txt")
        let exactLimitContent = String(repeating: "a", count: limitBytes)
        try Data(exactLimitContent.utf8).write(to: exactLimitURL)

        let oversizedURL = directory.appendingPathComponent("oversized.txt")
        try Data(repeating: UInt8(ascii: "a"), count: limitBytes + 1).write(to: oversizedURL)

        let folderURL = directory.appendingPathComponent("folder.txt")
        try FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)

        let idleFIFOURL = directory.appendingPathComponent("idle-pipe.txt")
        #expect(Darwin.mkfifo(idleFIFOURL.path, 0o600) == 0)

        let populatedFIFOURL = directory.appendingPathComponent("populated-pipe.txt")
        #expect(Darwin.mkfifo(populatedFIFOURL.path, 0o600) == 0)
        let fifoDescriptor = Darwin.open(populatedFIFOURL.path, O_RDWR | O_NONBLOCK)
        try #require(fifoDescriptor >= 0)
        defer { Darwin.close(fifoDescriptor) }
        let fifoPayload = Array("fifo text".utf8)
        #expect(Darwin.write(fifoDescriptor, fifoPayload, fifoPayload.count) == fifoPayload.count)

        let validTxtURL = directory.appendingPathComponent("valid.txt")
        try Data("Local secret".utf8).write(to: validTxtURL)
        let nonFileURLWithLocalPath = try #require(URL(string: "https://example.invalid\(validTxtURL.path)"))

        #expect(TeleprompterView.text(from: [.file(pdfURL)]) == "")
        #expect(TeleprompterView.text(from: [.file(htmlURL)]) == "")
        #expect(TeleprompterView.text(from: [.file(rtfURL)]) == "")
        #expect(TeleprompterView.text(from: [.file(zipURL)]) == "")
        #expect(TeleprompterView.text(from: [.file(binaryTxtURL)]) == "")
        #expect(TeleprompterView.text(from: [.file(utf16NulURL)]) == "")
        #expect(TeleprompterView.text(from: [.file(invalidUTF8URL)]) == "")
        #expect(TeleprompterView.text(from: [.file(emptyURL)]) == "")
        #expect(TeleprompterView.text(from: [.file(whitespaceURL)]) == "")
        let exactLimitResult = TeleprompterView.text(from: [.file(exactLimitURL)])
        #expect(exactLimitResult.utf8.count == limitBytes && exactLimitResult == exactLimitContent)
        #expect(TeleprompterView.text(from: [.file(oversizedURL)]) == "")
        #expect(TeleprompterView.text(from: [.file(folderURL)]) == "")
        #expect(TeleprompterView.text(from: [.file(idleFIFOURL)]) == "")
        #expect(TeleprompterView.text(from: [.file(populatedFIFOURL)]) == "")
        var remainingFIFOBytes = [UInt8](repeating: 0, count: fifoPayload.count)
        let remainingFIFOCount = Darwin.read(fifoDescriptor, &remainingFIFOBytes, remainingFIFOBytes.count)
        #expect(
            remainingFIFOCount == fifoPayload.count && remainingFIFOBytes == fifoPayload,
            "Rejecting a FIFO must happen via fstat before reading or draining its bytes"
        )
        #expect(TeleprompterView.text(from: [.file(nonFileURLWithLocalPath)]) == "")
    }

    @Test
    func applyingDropPreservesExistingScriptForIgnoredItemsAndLoadsPlainTextFiles() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let txtURL = directory.appendingPathComponent("script.txt")
        try Data("Dropped script content".utf8).write(to: txtURL)

        let pngURL = directory.appendingPathComponent("image.png")
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: pngURL)

        var script = "Existing script"
        var isAutoScrolling = true

        TeleprompterView.applyDroppedItems(
            [.image(Data([0x89, 0x50]))],
            script: &script,
            isAutoScrolling: &isAutoScrolling
        )
        #expect(script == "Existing script")
        #expect(isAutoScrolling)

        TeleprompterView.applyDroppedItems(
            [.file(pngURL)],
            script: &script,
            isAutoScrolling: &isAutoScrolling
        )
        #expect(script == "Existing script")
        #expect(isAutoScrolling)

        TeleprompterView.applyDroppedItems(
            [.file(txtURL)],
            script: &script,
            isAutoScrolling: &isAutoScrolling
        )
        #expect(script == "Dropped script content")
        #expect(!isAutoScrolling)
    }

    @Test
    func scrollCoordinatorUpdateNeverMutatesAutoScrollBindingSynchronously() async throws {
        let scrollView = TeleprompterScrollContainer()
        scrollView.frame = NSRect(x: 0, y: 0, width: 320, height: 120)

        var autoScrolling = false
        var autoScrollingWrites = 0
        let autoScrollingBinding = Binding(
            get: { autoScrolling },
            set: {
                autoScrollingWrites += 1
                autoScrolling = $0
            }
        )

        let coordinator = TeleprompterScrollView.Coordinator(
            script: .constant(""),
            isAutoScrolling: autoScrollingBinding
        )
        defer { coordinator.stop() }

        let firstScript = (1...60).map { "First script line \($0)" }.joined(separator: "\n")
        let secondScript = (1...60).map { "Second script line \($0)" }.joined(separator: "\n")
        let resetID = UUID()

        coordinator.update(
            scrollView: scrollView,
            script: .constant(firstScript),
            isAutoScrolling: autoScrollingBinding,
            speed: 120,
            style: .init(),
            resetID: resetID
        )
        scrollView.layoutSubtreeIfNeeded()
        #expect(autoScrollingWrites == 0, "Initial update must not mutate SwiftUI state synchronously")
        #expect(scrollView.contentView.bounds.origin.y == 0)

        autoScrolling = true
        coordinator.update(
            scrollView: scrollView,
            script: .constant(firstScript),
            isAutoScrolling: autoScrollingBinding,
            speed: 120,
            style: .init(),
            resetID: resetID
        )
        for _ in 0..<30 where scrollView.contentView.bounds.origin.y == 0 {
            try await Task.sleep(for: .milliseconds(10))
        }
        let offsetAfterStart = scrollView.contentView.bounds.origin.y
        #expect(offsetAfterStart > 0, "Auto-scroll timer must advance scroll offset when active")
        #expect(autoScrollingWrites == 0)

        let updatedStyle = TeleprompterTextStyle(fontSize: 28, lineSpacing: 8, centered: true)
        coordinator.update(
            scrollView: scrollView,
            script: .constant(firstScript),
            isAutoScrolling: autoScrollingBinding,
            speed: 120,
            style: updatedStyle,
            resetID: resetID
        )
        #expect(scrollView.contentView.bounds.origin.y >= offsetAfterStart, "Style-only update must not rewind")
        for _ in 0..<30 where scrollView.contentView.bounds.origin.y <= offsetAfterStart {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(scrollView.contentView.bounds.origin.y > offsetAfterStart, "Style-only update must keep auto-scrolling")
        #expect(autoScrollingWrites == 0)

        // Simulate SwiftUI updating the representable with a new script before .onChange resets isAutoScrolling.
        coordinator.update(
            scrollView: scrollView,
            script: .constant(secondScript),
            isAutoScrolling: autoScrollingBinding,
            speed: 120,
            style: updatedStyle,
            resetID: resetID
        )
        #expect(autoScrollingWrites == 0, "Script update must not mutate SwiftUI state synchronously")
        #expect(scrollView.contentView.bounds.origin.y == 0, "Script update must rewind to top")

        try await Task.sleep(for: .milliseconds(80))
        #expect(scrollView.contentView.bounds.origin.y == 0, "Script update must stop timer without restarting it")
        #expect(autoScrollingWrites == 0)
    }

    @Test
    func externalScriptUpdateAndPasteDisableAutoScrollingInHostedView() async throws {
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }

        let suite = "dev.wzz.zisla.test.prompter.autoscroll.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let key = "screenRecording.teleprompterScript"
        defaults.set("", forKey: key)

        let pasteboard = NSPasteboard(name: .init("dev.wzz.zisla.test.prompter.paste.\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }

        let model = ScreenRecordingStudioModel()
        defer { model.shutdown() }
        let header = ScreenRecordingTeleprompterHeader(model: model, windowID: 17)

        let size = NSSize(width: 480, height: 360)
        let host = NSHostingView(
            rootView: TeleprompterView(recordingHeader: header, pasteboard: pasteboard, onClose: {})
                .defaultAppStorage(defaults)
                .frame(width: size.width, height: size.height)
        )
        let window = NSWindow(
            contentRect: CGRect(origin: CGPoint(x: -100_000, y: -100_000), size: size),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer {
            window.contentView = nil
            window.close()
        }

        let settingsHelp = AppLocalization.text("设置")
        let startHelp = AppLocalization.text("开始自动滚动")
        let pauseHelp = AppLocalization.text("暂停自动滚动")
        let pasteHelp = AppLocalization.text("从剪贴板粘贴")

        // Keep controls visible in the accessibility tree once script becomes non-empty.
        let settingsButton = try await waitForButton(withHelp: settingsHelp, in: host, step: "initial settings")
        pressAccessibilityButton(settingsButton)

        let initialScript = (1...40).map { "Line \($0)" }.joined(separator: "\n")
        defaults.set(initialScript, forKey: key)

        let playButton = try await waitForButton(withHelp: startHelp, in: host, enabled: true, step: "initial play")
        pressAccessibilityButton(playButton)
        _ = try await waitForButton(withHelp: pauseHelp, in: host, step: "started scrolling")

        let externalScript = (1...40).map { "External line \($0)" }.joined(separator: "\n")
        defaults.set(externalScript, forKey: key)
        let stoppedButton = try await waitForButton(withHelp: startHelp, in: host, enabled: true, step: "after external script update")

        pressAccessibilityButton(stoppedButton)
        _ = try await waitForButton(withHelp: pauseHelp, in: host, step: "restarted scrolling")
        // Confirm auto-scrolling stays active on a scrollable script rather than stopping at EOF.
        try await Task.sleep(for: .milliseconds(60))
        _ = try await waitForButton(withHelp: pauseHelp, in: host, step: "still scrolling before paste")

        pasteboard.clearContents()
        pasteboard.setString(externalScript, forType: .string)
        let pasteButton = try await waitForButton(withHelp: pasteHelp, in: host, step: "paste button")
        pressAccessibilityButton(pasteButton)
        _ = try await waitForButton(withHelp: startHelp, in: host, enabled: true, step: "after pasting same script")
    }

    @Test
    func voiceFollowAndAutoScrollAreMutuallyExclusiveAndClosingStopsFollower() async throws {
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }

        let suite = "dev.wzz.zisla.test.prompter.voice.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let key = "screenRecording.teleprompterScript"
        defaults.set("", forKey: key)

        let backend = HostedMockSpeechBackend()
        let follower = TeleprompterVoiceFollower(
            backend: backend,
            scheduleSilenceCheck: { _ in {} },
            presentAuthorizationHost: { nil }
        )

        let model = ScreenRecordingStudioModel()
        defer { model.shutdown() }
        let header = ScreenRecordingTeleprompterHeader(model: model, windowID: 23)
        let size = NSSize(width: 400, height: 220)
        var closeCount = 0
        let host = NSHostingView(
            rootView: TeleprompterView(
                recordingHeader: header,
                voiceFollower: follower,
                onClose: { closeCount += 1 }
            )
            .defaultAppStorage(defaults)
            .frame(width: size.width, height: size.height)
        )
        let window = NSWindow(
            contentRect: CGRect(origin: CGPoint(x: -100_000, y: -100_000), size: size),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer {
            window.contentView = nil
            window.close()
        }

        let settingsHelp = AppLocalization.text("设置")
        let startScrollHelp = AppLocalization.text("开始自动滚动")
        let pauseScrollHelp = AppLocalization.text("暂停自动滚动")
        let startVoiceHelp = AppLocalization.text("开启语音跟随")
        let stopVoiceHelp = AppLocalization.text("停止语音跟随")
        let closeHelp = AppLocalization.text("关闭提词器")

        // Keep controls visible in the accessibility tree once script becomes non-empty.
        let settingsButton = try await waitForButton(withHelp: settingsHelp, in: host, step: "settings button")
        pressAccessibilityButton(settingsButton)
        defaults.set((1...40).map { "Voice follow line \($0)" }.joined(separator: "\n"), forKey: key)

        // Enabling auto-scroll first, then Voice Follow pauses fixed-speed auto-scroll.
        let playButton = try await waitForButton(withHelp: startScrollHelp, in: host, enabled: true, step: "play before voice")
        pressAccessibilityButton(playButton)
        _ = try await waitForButton(withHelp: pauseScrollHelp, in: host, step: "auto-scroll active")

        let enableVoiceButton = try await waitForButton(withHelp: startVoiceHelp, in: host, enabled: true, step: "enable voice")
        pressAccessibilityButton(enableVoiceButton)
        _ = try await waitForButton(withHelp: stopVoiceHelp, in: host, step: "voice active")
        _ = try await waitForButton(withHelp: startScrollHelp, in: host, enabled: true, step: "auto-scroll paused by voice")
        #expect(follower.state == .listening)

        // Verify controls remain within the minimum recording panel width.
        let windowBounds = window.convertToScreen(host.convert(host.bounds, to: nil))
        let settingsFrame = try #require(settingsButton as? any NSAccessibilityElementProtocol).accessibilityFrame()
        #expect(settingsFrame.maxX <= windowBounds.maxX + 1, "Recording controls must fit inside 400pt minimum width")

        // Enabling fixed-speed auto-scroll stops Voice Follow.
        let resumeScrollButton = try await waitForButton(withHelp: startScrollHelp, in: host, enabled: true, step: "resume auto-scroll")
        pressAccessibilityButton(resumeScrollButton)
        _ = try await waitForButton(withHelp: startVoiceHelp, in: host, enabled: true, step: "voice stopped by auto-scroll")
        #expect(follower.state == .idle)

        // Start Voice Follow again and verify closing stops it cleanly.
        let restartVoiceButton = try await waitForButton(withHelp: startVoiceHelp, in: host, enabled: true, step: "restart voice")
        pressAccessibilityButton(restartVoiceButton)
        _ = try await waitForButton(withHelp: stopVoiceHelp, in: host, step: "voice active before close")
        let closeButton = try await waitForButton(withHelp: closeHelp, in: host, step: "close button")
        pressAccessibilityButton(closeButton)
        #expect(closeCount == 1)
        #expect(follower.state == .idle)
        #expect(backend.stopCount >= 2)
    }

    @Test
    func scrollContainerMapsOffsetsAndSuppressesManualCallbackOnProgrammaticScroll() throws {
        let scrollView = TeleprompterScrollContainer()
        scrollView.frame = NSRect(x: 0, y: 0, width: 320, height: 140)
        let script = (0..<60).map { "Scroll anchor line \($0) with enough words" }.joined(separator: "\n")
        scrollView.setScript(script, style: .init())
        scrollView.layoutSubtreeIfNeeded()

        var manualScrollOffsets: [Int] = []
        scrollView.onManualScroll = { manualScrollOffsets.append($0) }

        let targetTextOffset = (script as NSString).range(of: "Scroll anchor line 30").location
        scrollView.scroll(toUTF16Offset: targetTextOffset, animated: false)
        let yAfterJump = scrollView.contentView.bounds.origin.y
        #expect(yAfterJump > 0)
        #expect(manualScrollOffsets.isEmpty, "Programmatic instant scroll must not trigger manual re-anchor")

        let roundTrippedOffset = scrollView.firstVisibleUTF16Offset()
        #expect(roundTrippedOffset > 0)
        #expect(roundTrippedOffset < script.utf16.count)

        // Non-gesture bounds changes (e.g. layout or resize clamping) must not trigger manual re-anchor.
        scrollView.contentView.scroll(to: NSPoint(x: 0, y: 20))
        scrollView.reflectScrolledClipView(scrollView.contentView)
        #expect(manualScrollOffsets.isEmpty, "Non-gesture clip-view adjustments must not trigger manual re-anchor")

        // Simulate a genuine user live-scroll gesture to a different position.
        NotificationCenter.default.post(name: NSScrollView.willStartLiveScrollNotification, object: scrollView)
        scrollView.contentView.scroll(to: NSPoint(x: 0, y: 0))
        scrollView.reflectScrolledClipView(scrollView.contentView)
        #expect(manualScrollOffsets.last == 0)

        NotificationCenter.default.post(name: NSScrollView.didEndLiveScrollNotification, object: scrollView)
        scrollView.contentView.scroll(to: NSPoint(x: 0, y: 40))
        scrollView.reflectScrolledClipView(scrollView.contentView)
        #expect(manualScrollOffsets.count == 1, "Bounds changes after live scroll ends must not re-anchor")

        // Non-live-scroll wheel events do not post live-scroll notifications, so scrollWheel must re-anchor.
        let wheelWindow = NSWindow(
            contentRect: NSRect(x: -100_000, y: -100_000, width: 320, height: 140),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        wheelWindow.isReleasedWhenClosed = false
        wheelWindow.contentView = scrollView
        defer {
            wheelWindow.contentView = nil
            wheelWindow.close()
        }
        scrollView.layoutSubtreeIfNeeded()
        scrollView.tile()
        wheelWindow.displayIfNeeded()
        let wheelCGEvent = try #require(
            CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: -40, wheel2: 0, wheel3: 0)
        )
        let wheelEvent = try #require(NSEvent(cgEvent: wheelCGEvent))
        let countBeforeWheel = manualScrollOffsets.count
        scrollView.scrollWheel(with: wheelEvent)
        #expect(manualScrollOffsets.count > countBeforeWheel, "Non-live-scroll wheel event must trigger manual re-anchor")
        let lastWheelOffset = try #require(manualScrollOffsets.last)
        #expect(lastWheelOffset > 0)
    }

    private func pressAccessibilityButton(_ button: NSObject) {
        button.performSelector(
            onMainThread: NSSelectorFromString("accessibilityPerformPress"),
            with: nil,
            waitUntilDone: true
        )
    }

    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-teleprompter-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func waitForButton(
        withHelp help: String,
        in host: NSView,
        enabled: Bool? = nil,
        step: String
    ) async throws -> NSObject {
        for _ in 0..<60 {
            host.layoutSubtreeIfNeeded()
            if let button = findAccessibilityObject(withHelp: help, in: host, enabled: enabled) {
                return button
            }
            try await Task.sleep(for: .milliseconds(15))
        }
        throw TestError.accessibilityButtonNotFound(step: step, help: help)
    }

    private func findAccessibilityObject(
        withHelp help: String,
        in object: NSObject,
        enabled: Bool? = nil
    ) -> NSObject? {
        if object.responds(to: NSSelectorFromString("accessibilityHelp")),
           object.value(forKey: "accessibilityHelp") as? String == help {
            if let enabled {
                let isEnabled = (object.value(forKey: "accessibilityEnabled") as? NSNumber)?.boolValue ?? false
                if isEnabled == enabled {
                    return object
                }
            } else {
                return object
            }
        }
        guard object.responds(to: NSSelectorFromString("accessibilityChildren")) else { return nil }
        return (object.value(forKey: "accessibilityChildren") as? [NSObject] ?? [])
            .lazy.compactMap { findAccessibilityObject(withHelp: help, in: $0, enabled: enabled) }.first
    }

    private func waitForTextView(in view: NSView) async throws -> NSTextView {
        for _ in 0..<100 {
            view.layoutSubtreeIfNeeded()
            if let textView = findTextView(in: view) {
                return textView
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        throw TestError.textViewNotCreated
    }

    private func findTextView(in view: NSView) -> NSTextView? {
        if let textView = view as? NSTextView {
            return textView
        }
        for subview in view.subviews {
            if let textView = findTextView(in: subview) {
                return textView
            }
        }
        return nil
    }
}

private enum TestError: Error {
    case textViewNotCreated
    case accessibilityButtonNotFound(step: String, help: String)
}

@MainActor
private final class HostedMockSpeechBackend: TeleprompterSpeechRecognitionBackend {
    private let counter = StopCounter()

    var stopCount: Int { counter.count }

    func speechAuthorizationStatus() -> TeleprompterSpeechAuthorizationStatus { .authorized }
    func requestSpeechAuthorization(_ completion: @escaping @Sendable (TeleprompterSpeechAuthorizationStatus) -> Void) {
        completion(.authorized)
    }
    func microphoneAuthorizationStatus() -> TeleprompterSpeechAuthorizationStatus { .authorized }
    func requestMicrophoneAuthorization(_ completion: @escaping @Sendable (Bool) -> Void) {
        completion(true)
    }
    func startStreaming(
        locale: Locale,
        contextualStrings: [String],
        useAlternatives: Bool,
        onReady: @escaping @MainActor @Sendable () -> Void,
        onTranscript: @escaping @MainActor @Sendable ([String], Bool) -> Void,
        onFailure: @escaping @MainActor @Sendable (String) -> Void
    ) -> Result<any TeleprompterSpeechRecognizing, TeleprompterVoiceFollowStartError> {
        let counter = self.counter
        onReady()
        return .success(Session { counter.increment() })
    }

    private final class StopCounter: @unchecked Sendable {
        private let lock = NSLock()
        private var value = 0

        var count: Int {
            lock.lock()
            defer { lock.unlock() }
            return value
        }

        func increment() {
            lock.lock()
            value += 1
            lock.unlock()
        }
    }

    private final class Session: TeleprompterSpeechRecognizing, @unchecked Sendable {
        let onStop: @Sendable () -> Void
        init(onStop: @escaping @Sendable () -> Void) { self.onStop = onStop }
        func stop() { onStop() }
    }
}
