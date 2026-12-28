#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h:h}"
EDITOR_SOURCE="${1:-$ROOT/Sources/Zisla/ScreenshotEditorView.swift}"
EXPORT_SOURCE="${2:-$ROOT/Sources/Zisla/ScreenshotExport.swift}"
TEST_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/zisla-screenshot-dialog-tests.XXXXXX")"
trap 'find "$TEST_ROOT" -depth -delete' EXIT

# Native modal loops alter process-wide AppKit state, so use a dedicated window-server host.
python3 - "$EXPORT_SOURCE" "$EDITOR_SOURCE" "$ROOT/Sources/ZislaKit/WindowPlacement.swift" "$TEST_ROOT/Dialogs.swift" \
  "$ROOT/Sources/Zisla/ScreenshotRecognition.swift" "$ROOT/Sources/ZislaKit/ThinScrollChrome.swift" \
  "$ROOT/Sources/Zisla/ZislaApp.swift" <<'PYTHON'
from pathlib import Path
import sys

export = Path(sys.argv[1]).read_text()
editor = Path(sys.argv[2]).read_text()
presentation = '@MainActor\nenum ScreenshotDialogPresentation' + export.split(
    '@MainActor\nenum ScreenshotDialogPresentation', 1
)[1].split('/// Presents the PNG save panel', 1)[0]
placement = Path(sys.argv[3]).read_text()
recognition = '@MainActor\nclass ScreenshotRecognitionResultPanel' + Path(sys.argv[5]).read_text().split(
    '@MainActor\nclass ScreenshotRecognitionResultPanel', 1
)[1].split('@MainActor\nfinal class ScreenshotRecognitionWarmUp', 1)[0]
chrome = Path(sys.argv[6]).read_text()
snapshot = 'enum ScreenshotModalSession' + Path(sys.argv[7]).read_text().split(
    'enum ScreenshotModalSession', 1
)[1].split('    func composited(', 1)[0] + '}\n'
window = editor.split('final class ScreenshotEditorWindow: NSWindow', 1)[1]
window_overrides = 'override var canBecomeKey' + window.split('override var canBecomeKey', 1)[1].split(
    'override func performKeyEquivalent', 1
)[0]

Path(sys.argv[4]).write_text(r'''
import AppKit
import CoreGraphics
import ObjectiveC.runtime

final class IslandPanel: NSPanel {}
enum AppLocalization {
    struct Language { var isRightToLeft = false }
    @MainActor static let currentLanguage = Language()
    static func text(_ value: String) -> String { value }
}
''' + 'final class ScreenshotEditorWindow: NSWindow {\n' + window_overrides + '}\n'
    + placement + recognition + chrome + snapshot + presentation + r'''

@MainActor final class ModalProgress {
    var observedModal = false
    var mainQueueRan = false
    var mainQueueRanBeforeCompletion = false
    var alertLayer: Int?
    var screenshotLayer: Int?
    var response: NSApplication.ModalResponse?
    var copies: [String] = []
    var snapshot: ScreenshotModalWindowSnapshot?
    var restoredActionRan = false
    var otherModalSurvived = false
    var watchdog: Timer?
}

func require(_ condition: Bool, _ message: String) {
    if !condition {
        FileHandle.standardError.write(Data("FAIL: \(message)\n".utf8))
        exit(1)
    }
}

@MainActor func windowServerLayer(_ window: NSWindow) -> Int? {
    let id = window.windowNumber
    if let windows = CGWindowListCopyWindowInfo(.optionIncludingWindow, CGWindowID(id)) as? [[String: Any]],
       let layer = (windows.first?[kCGWindowLayer as String] as? NSNumber)?.intValue {
        return layer
    }
    let all = CGWindowListCopyWindowInfo(.optionAll, kCGNullWindowID) as? [[String: Any]] ?? []
    return all.first { ($0[kCGWindowNumber as String] as? NSNumber)?.intValue == id }
        .flatMap { ($0[kCGWindowLayer as String] as? NSNumber)?.intValue }
}

@MainActor func wakeModalLoop() {
    let wake = NSEvent.otherEvent(
        with: .applicationDefined, location: .zero, modifierFlags: [], timestamp: 0,
        windowNumber: 0, context: nil, subtype: 0, data1: 0, data2: 0
    )!
    NSApp.postEvent(wake, atStart: true)
}

@MainActor func checkCenteredResult(text: String) {
    let screenFrame = WindowPlacement.screenUnderMouse()!.visibleFrame
    let panel = ScreenshotRecognitionResultPanel(
        text: text, title: "Synthetic OCR", viewport: screenFrame.size
    )
    panel.alphaValue = 0
    let progress = ModalProgress()
    let probe = Timer(timeInterval: 0.01, repeats: true) { timer in
        let observed = MainActor.assumeIsolated {
            guard NSApp.modalWindow === panel, panel.isVisible else { return false }
            progress.observedModal = true
            require(abs(panel.frame.midX - screenFrame.midX) <= 1
                && abs(panel.frame.midY - screenFrame.midY) <= 1,
                "The visible OCR result must remain centered after its first native layout: panel=\(panel.frame), screen=\(screenFrame)")
            require(screenFrame.contains(panel.frame), "The centered OCR panel must fit its screen")
            panel.close()
            wakeModalLoop()
            return true
        }
        if observed { timer.invalidate() }
    }
    defer { probe.invalidate(); progress.watchdog?.invalidate(); panel.close() }
    DispatchQueue.main.async {
        RunLoop.main.add(probe, forMode: .modalPanel)
        ScreenshotDialogPresentation.present(panel, onPresent: {
            let watchdog = Timer(timeInterval: 5, repeats: false) { _ in
                MainActor.assumeIsolated {
                    NSApp.stopModal(withCode: .abort)
                    wakeModalLoop()
                }
            }
            progress.watchdog = watchdog
            RunLoop.main.add(watchdog, forMode: .modalPanel)
        }, completionHandler: { progress.response = $0 })
    }
    let deadline = Date(timeIntervalSinceNow: 10)
    while progress.response == nil, Date() < deadline {
        RunLoop.main.run(mode: .default, before: deadline)
    }
    require(progress.observedModal, "Centering must be checked after the real OCR modal becomes visible")
    require(progress.response == .alertSecondButtonReturn && !panel.isVisible,
            "The centered OCR panel must close without the watchdog")
}

@MainActor func checkResult(dismissal: String) {
    let screenshot = ScreenshotEditorWindow(
        contentRect: CGRect(x: 0, y: 0, width: 320, height: 200),
        styleMask: .borderless, backing: .buffered, defer: false
    )
    screenshot.isReleasedWhenClosed = false
    screenshot.alphaValue = 0
    screenshot.level = .screenSaver
    screenshot.makeKeyAndOrderFront(nil)
    let alert = NSAlert()
    alert.messageText = "Synthetic OCR result"
    let resultText = NSTextView(frame: CGRect(x: 0, y: 0, width: 320, height: 100))
    resultText.string = "Synthetic recognized text"
    resultText.isEditable = false
    alert.accessoryView = resultText
    alert.window.isReleasedWhenClosed = false
    alert.window.alphaValue = 0
    let progress = ModalProgress()
    let probe = Timer(timeInterval: 0.01, repeats: true) { timer in
        let observed = MainActor.assumeIsolated {
            guard NSApp.modalWindow === alert.window,
                  alert.window.isVisible, alert.window.isKeyWindow else { return false }
            progress.observedModal = true
            require(alert.window.level.rawValue > screenshot.level.rawValue,
                    "Visible OCR level \(alert.window.level.rawValue) must exceed screenshot level \(screenshot.level.rawValue)")
            let alertLayer = windowServerLayer(alert.window)
            let screenshotLayer = windowServerLayer(screenshot)
            progress.alertLayer = alertLayer
            progress.screenshotLayer = screenshotLayer
            // AppKit can report a key window before WindowServer exposes its record or updated level.
            guard let alertLayer, let screenshotLayer,
                  alertLayer > screenshotLayer else { return false }

            let movedFrame = alert.window.frame.offsetBy(dx: 20, dy: 20)
            alert.window.setFrame(movedFrame, display: false)
            alert.window.level = .modalPanel
            require(alert.window.level.rawValue > screenshot.level.rawValue,
                    "Resetting modal level without refocusing must immediately restore the result level")
            alert.window.resignKey()
            alert.window.level = .modalPanel
            alert.window.becomeKey()
            require(alert.window.level.rawValue > screenshot.level.rawValue, "Refocusing must restore the result level")
            require(alert.window.frame == movedFrame, "Refocusing must not recenter the result")
            alert.window.makeFirstResponder(resultText)
            DispatchQueue.main.async {
                progress.mainQueueRan = true
                if dismissal == "escape" {
                    let escape = NSEvent.keyEvent(
                        with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                        windowNumber: alert.window.windowNumber, context: nil,
                        characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}",
                        isARepeat: false, keyCode: 53
                    )!
                    NSApp.postEvent(escape, atStart: true)
                } else {
                    alert.buttons[dismissal == "copy" ? 0 : 1].performClick(nil)
                }
            }
            return true
        }
        if observed { timer.invalidate() }
    }
    defer {
        probe.invalidate()
        progress.watchdog?.invalidate()
        alert.window.close()
        screenshot.close()
    }
    DispatchQueue.main.async {
        RunLoop.main.add(probe, forMode: .modalPanel)
        ScreenshotDialogPresentation.present(alert, onPresent: {
            let watchdog = Timer(timeInterval: 5, repeats: false) { _ in
                MainActor.assumeIsolated {
                    NSApp.stopModal(withCode: .abort)
                    wakeModalLoop()
                }
            }
            progress.watchdog = watchdog
            RunLoop.main.add(watchdog, forMode: .modalPanel)
        }) {
            progress.mainQueueRanBeforeCompletion = progress.mainQueueRan
            progress.response = $0
        }
    }
    let deadline = Date(timeIntervalSinceNow: 10)
    while progress.response == nil, Date() < deadline {
        RunLoop.main.run(mode: .default, before: deadline)
    }
    require(progress.observedModal, "The probe must reach the visible native modal")
    require(progress.alertLayer != nil && progress.screenshotLayer != nil, "Both windows must exist in WindowServer")
    require(progress.alertLayer! > progress.screenshotLayer!,
            "WindowServer must display OCR above the screenshot: OCR=\(progress.alertLayer!), screenshot=\(progress.screenshotLayer!)")
    require(progress.mainQueueRanBeforeCompletion,
            "The visible modal must allow main-queue work before its completion handler runs")
    require(progress.response == (dismissal == "copy" ? .alertFirstButtonReturn : .alertSecondButtonReturn),
            "\(dismissal) must finish the modal without the watchdog")
    require(NSApp.modalWindow == nil && !alert.window.isVisible, "The OCR modal must be dismissed")
    require(screenshot.isVisible, "Dismissing OCR must keep the screenshot open")
    screenshot.makeKeyAndOrderFront(nil)
    require(screenshot.isKeyWindow, "The screenshot must regain focus after OCR closes")
    alert.window.level = .normal
    NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: alert.window)
    require(alert.window.level == WindowPlacement.modalWindowLevel, "A completed result must release its level observer")
    screenshot.performClose(nil)
    require(!screenshot.isVisible, "The screenshot must close after OCR is dismissed")
}

@MainActor func checkOwnedResult(dismissal: String) {
    let screenshot = ScreenshotEditorWindow(
        contentRect: CGRect(x: 0, y: 0, width: 320, height: 200),
        styleMask: .borderless, backing: .buffered, defer: false
    )
    screenshot.isReleasedWhenClosed = false
    screenshot.alphaValue = 0
    screenshot.level = .screenSaver
    screenshot.makeKeyAndOrderFront(nil)
    let viewport = NSSize(width: 640, height: 480)
    let text = "  Full result\n" + String(repeating: "识图结果 👨‍👩‍👧‍👦 /directory/abc 1234567890\n", count: 120) + "last line  "
    let panel = ScreenshotRecognitionResultPanel(text: text, title: "Synthetic OCR", viewport: viewport)
    panel.alphaValue = 0
    require(panel.collectionBehavior.contains([.moveToActiveSpace, .fullScreenAuxiliary]),
            "The result panel must follow the active Space and full-screen overlays")
    let body = panel.resultView
    let scroll = body.scrollView
    let textView = scroll.documentView as! NSTextView
    let progress = ModalProgress()
    panel.onCopy = { progress.copies.append(textView.string) }
    let restores = dismissal.hasPrefix("panel-restore-")
    let action = dismissal.replacingOccurrences(of: "panel-restore-", with: "")
        .replacingOccurrences(of: "panel-", with: "").replacingOccurrences(of: "other-", with: "")

    let checkGeometry: @MainActor @Sendable () -> Void = {
        let frame = body.convert(scroll.bounds, from: scroll)
        require(scroll.isDescendant(of: body), "The result body must own its scroll view")
        require(abs(frame.minX - 20) <= 0.5 && abs(body.bounds.maxX - frame.maxX - 20) <= 0.5,
                "The visible result must have symmetric 20 pt margins: \(frame), root=\(body.bounds)")
        let icon = body.convert(body.iconView.bounds, from: body.iconView)
        require(icon.minY - frame.maxY >= 16, "The result must leave space below its header")
        require(panel.frame.height <= min(640, viewport.height * 0.8), "The entire panel must fit the viewport cap")
        require(scroll.frame.height <= 400, "The result body must respect its height cap")
        let manager = textView.layoutManager!
        let container = textView.textContainer!
        manager.ensureLayout(for: container)
        let glyphs = manager.glyphRange(for: container)
        require(manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
            == NSRange(location: 0, length: text.utf16.count), "Every character must remain laid out")
        manager.enumerateLineFragments(forGlyphRange: glyphs) { _, used, _, _, _ in
            require(used.maxX + textView.textContainerOrigin.x <= scroll.contentSize.width + 0.5,
                    "Every result line must wrap within the visible width")
        }
        textView.scrollRangeToVisible(NSRange(location: text.utf16.count - 1, length: 1))
        require(scroll.contentView.bounds.maxY >= textView.frame.height - 1, "The final line must remain reachable")
    }

    let dismiss: @MainActor @Sendable () -> Void = {
        if action == "return" || action == "escape" {
            panel.makeFirstResponder(textView)
            let escape = action == "escape"
            let key = escape ? "\u{1b}" : "\r"
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                        windowNumber: panel.windowNumber, context: nil, characters: key,
                                        charactersIgnoringModifiers: key, isARepeat: false, keyCode: escape ? 53 : 36)!
            if restores {
                NSApp.sendEvent(event)
            } else {
                NSApp.postEvent(event, atStart: true)
            }
        } else {
            (action == "copy" ? body.copyButton : body.closeButton).performClick(nil)
        }
    }

    let probe = Timer(timeInterval: 0.01, repeats: true) { timer in
        let observed = MainActor.assumeIsolated {
            guard NSApp.modalWindow === panel, panel.isVisible, panel.isKeyWindow else { return false }
            progress.observedModal = true
            require(panel.level.rawValue > screenshot.level.rawValue,
                    "Visible OCR panel level \(panel.level.rawValue) must exceed screenshot level \(screenshot.level.rawValue)")
            let panelLayer = windowServerLayer(panel)
            let screenshotLayer = windowServerLayer(screenshot)
            progress.alertLayer = panelLayer
            progress.screenshotLayer = screenshotLayer
            guard let panelLayer, let screenshotLayer,
                  panelLayer > screenshotLayer else { return false }
            let movedFrame = panel.frame.offsetBy(dx: 20, dy: 20)
            panel.setFrame(movedFrame, display: false)
            panel.level = .modalPanel
            require(panel.level.rawValue > screenshot.level.rawValue,
                    "Resetting OCR panel level without refocusing must immediately keep it above the screenshot")
            require(panel.frame == movedFrame, "Restoring OCR panel level must not recenter the panel")
            checkGeometry()
            DispatchQueue.main.async {
                progress.mainQueueRan = true
                checkGeometry()
                if restores {
                    progress.snapshot = ScreenshotModalWindowSnapshot.capture()
                    require(progress.snapshot != nil, "The visible result must support screenshot capture")
                    ScreenshotModalSession.dismissForSelectionPresentation()
                    progress.snapshot?.restoreAfterModalDismissal()
                } else {
                    dismiss()
                }
            }
            return true
        }
        if observed { timer.invalidate() }
    }
    defer {
        probe.invalidate()
        progress.watchdog?.invalidate()
        panel.close()
        screenshot.close()
    }
    DispatchQueue.main.async {
        RunLoop.main.add(probe, forMode: .modalPanel)
        ScreenshotDialogPresentation.present(panel, onPresent: {
            let watchdog = Timer(timeInterval: 5, repeats: false) { _ in
                MainActor.assumeIsolated {
                    NSApp.stopModal(withCode: .abort)
                    wakeModalLoop()
                }
            }
            progress.watchdog = watchdog
            RunLoop.main.add(watchdog, forMode: .modalPanel)
        }, completionHandler: { progress.response = $0 })
    }
    let deadline = Date(timeIntervalSinceNow: 10)
    while progress.response == nil, Date() < deadline {
        RunLoop.main.run(mode: .default, before: deadline)
    }
    require(progress.observedModal && progress.mainQueueRan, "The actual native panel must allow main-queue work while modal")
    require(progress.alertLayer != nil && progress.screenshotLayer != nil, "Both windows must exist in WindowServer")
    require(progress.alertLayer! > progress.screenshotLayer!,
            "WindowServer must display OCR panel above the screenshot: panel=\(progress.alertLayer!), screenshot=\(progress.screenshotLayer!)")
    if restores {
        require(progress.response == .abort, "Capture must abort the original modal session")
        RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.05))
        require(panel.isVisible && NSApp.modalWindow == nil, "Capture must restore the same result after its modal loop ends")
        checkGeometry()
        if dismissal.contains("other-") {
            let other = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 200, height: 100),
                                styleMask: [.titled], backing: .buffered, defer: false)
            other.isReleasedWhenClosed = false
            other.alphaValue = 0
            other.makeKeyAndOrderFront(nil)
            let interaction = Timer(timeInterval: 0.02, repeats: true) { _ in
                MainActor.assumeIsolated {
                    if !progress.restoredActionRan {
                        progress.restoredActionRan = true
                        panel.close()
                        let wake = NSEvent.otherEvent(with: .applicationDefined, location: .zero,
                            modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
                            subtype: 0, data1: 0, data2: 0)!
                        NSApp.postEvent(wake, atStart: true)
                    } else {
                        progress.otherModalSurvived = NSApp.modalWindow === other
                        NSApp.stopModal(withCode: .OK)
                    }
                }
            }
            RunLoop.main.add(interaction, forMode: .modalPanel)
            let otherResponse = NSApp.runModal(for: other)
            interaction.invalidate()
            other.close()
            require(otherResponse == .OK && progress.otherModalSurvived,
                    "Closing a restored result must not stop another window's modal session")
        } else {
            dismiss()
        }
    } else {
        require(progress.response == (action == "copy" || action == "return" ? .alertFirstButtonReturn : .alertSecondButtonReturn),
                "\(action) must complete the native modal without the watchdog")
    }
    require(!panel.isVisible && NSApp.modalWindow == nil, "The result action must close the panel")
    let expectedCopies = action == "copy" || action == "return" ? [text] : []
    require(progress.copies == expectedCopies, "Copy/Return must write the entire result, and Close/Escape must not copy")
    if restores {
        progress.snapshot?.restore()
        progress.snapshot?.restoreAfterModalDismissal()
        RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.05))
        require(!panel.isVisible, "Closing the next screenshot must not reopen a finished result")
        require(progress.copies == expectedCopies, "Restoring a finished result must not copy again")
    }
    body.copyButton.performClick(nil)
    panel.performClose(nil)
    require(progress.copies == expectedCopies, "A restored or finished result must respond only once")
    require(panel.onCopy == nil, "A finished panel must release its copy action")
    panel.level = .normal
    require(panel.level == .normal, "A finished result panel must release its level observer")
}

@main struct DialogTests {
    @MainActor static func main() {
        alarm(30)
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory)
        WindowPlacement.installTransientWindowPromotion()
        let dismissal = CommandLine.arguments[1]
        for _ in 0..<2 {
            if dismissal == "panel-center" {
                for text in ["", String(repeating: "Synthetic OCR line\n", count: 120)] {
                    checkCenteredResult(text: text)
                }
            } else if dismissal.hasPrefix("panel-") { checkOwnedResult(dismissal: dismissal) }
            else { checkResult(dismissal: dismissal) }
        }
        print("PASS: native OCR \(dismissal)")
    }
}
''')
PYTHON

SDK_VERSION="$(xcrun --sdk macosx --show-sdk-version)"
xcrun swiftc -parse-as-library -swift-version 6 -target "$(uname -m)-apple-macosx14.0" \
  -Xlinker -platform_version -Xlinker macos -Xlinker 14.0 -Xlinker "$SDK_VERSION" \
  -module-cache-path "$TEST_ROOT/ModuleCache" \
  "$TEST_ROOT/Dialogs.swift" -o "$TEST_ROOT/Dialogs"

DISMISSALS=("${@:3}")
if (( ${#DISMISSALS} == 0 )); then
  DISMISSALS=(copy close escape)
  if [[ "${ZISLA_NATIVE_DIALOG_CENTERING_TESTS:-0}" == 1 ]]; then
    DISMISSALS+=(panel-center)
  else
    print -r -- 'SKIP: set ZISLA_NATIVE_DIALOG_CENTERING_TESTS=1 to test native panel centering.'
  fi
  DISMISSALS+=(panel-copy panel-close panel-return panel-escape \
    panel-restore-copy panel-restore-close panel-restore-return panel-restore-escape panel-restore-other-close)
fi
for dismissal in "${DISMISSALS[@]}"; do
  "$TEST_ROOT/Dialogs" "$dismissal"
done
