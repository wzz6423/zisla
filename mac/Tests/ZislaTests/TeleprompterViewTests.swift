import AppKit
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
}
