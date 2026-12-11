#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h:h}"
CAPTURE_SOURCE="${1:-$ROOT/Sources/Zisla/ScreenshotCapture.swift}"
TEST_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/zisla-window-snapping.XXXXXX")"
trap 'find "$TEST_ROOT" -depth -delete' EXIT

# Exercise the selection controller's default query without displaying windows or reading screen contents.
python3 - "$CAPTURE_SOURCE" "$TEST_ROOT/Snapping.swift" <<'PYTHON'
from pathlib import Path
import re
import sys

source = Path(sys.argv[1]).read_text()
start = source.index('enum ScreenshotSnapTargetGeometry {')
end = source.index('@MainActor\nfinal class ScreenshotSelectionPanel:', start)
provider = source[start:end]
default_query = re.search(
    r'snapTargets: @escaping SnapTargets = (\{.*?\n        \})\n    \)', source, re.S
).group(1)

Path(sys.argv[2]).write_text(r'''
import AppKit

enum ScreenshotCaptureService {
    static func displayID(for screen: NSScreen) -> CGDirectDisplayID? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}

@MainActor
final class ScreenshotEditorWindowController: NSWindowController {
    var isPinnedPresentation = false
}

@MainActor
final class CommandPaletteWindow: NSPanel {}

nonisolated(unsafe) var windowInfo: [[String: Any]]?
nonisolated(unsafe) var accessibilityQueries = 0
func CGWindowListCopyWindowInfo(_ options: CGWindowListOption, _ relativeWindow: CGWindowID) -> CFArray? {
    windowInfo.map { $0 as CFArray }
}

func AXIsProcessTrusted() -> Bool { true }
@discardableResult
func AXUIElementSetMessagingTimeout(_ element: AXUIElement, _ seconds: Float) -> AXError { .success }
func AXUIElementCopyElementAtPosition(
    _ application: AXUIElement, _ x: Float, _ y: Float, _ element: UnsafeMutablePointer<AXUIElement?>
) -> AXError {
    accessibilityQueries += 1
    return .failure
}

func require(_ condition: Bool, _ message: String) {
    guard condition else {
        FileHandle.standardError.write(Data("FAIL: \(message)\n".utf8))
        exit(1)
    }
}

func window(_ rect: CGRect, layer: Int = 0, alpha: Double = 1, owner: pid_t?, number: Int? = nil) -> [String: Any] {
    var info: [String: Any] = [kCGWindowBounds as String: rect.dictionaryRepresentation,
                             kCGWindowLayer as String: layer,
                             kCGWindowAlpha as String: alpha]
    if let owner { info[kCGWindowOwnerPID as String] = owner }
    if let number { info[kCGWindowNumber as String] = number }
    return info
}
''' + provider + r'''
@main struct WindowSnappingTests {
    @MainActor static func main() {
        guard let screen = NSScreen.screens.first,
              let display = ScreenshotCaptureService.displayID(for: screen) else {
            fatalError("A display is required for the coordinate fixture")
        }
        let bounds = CGDisplayBounds(display)
        let settings = CGRect(x: bounds.minX + 100, y: bounds.minY + 100, width: 320, height: 200)
        let external = CGRect(x: bounds.minX + 500, y: bounds.minY + 400, width: 480, height: 320)
        let ownProcess = ProcessInfo.processInfo.processIdentifier
        let query: (NSScreen) -> [CGRect] = ''' + default_query + r'''
        let localSettings = ScreenshotSnapTargetGeometry.localRect(settings, in: bounds)!
        let localExternal = ScreenshotSnapTargetGeometry.localRect(external, in: bounds)!

        windowInfo = [window(settings, owner: ownProcess), window(external, owner: ownProcess + 1)]
        let rects = query(screen)
        require(ScreenshotSnapTargetGeometry.target(
            at: CGPoint(x: localSettings.midX, y: localSettings.midY), in: rects
        ) == localSettings, "Default selection must snap to its own settings window")
        require(ScreenshotSnapTargetGeometry.target(
            at: CGPoint(x: localExternal.midX, y: localExternal.midY), in: rects
        ) == localExternal, "An external regular window must remain selectable")
        require(rects == [localSettings, localExternal], "Both local and external regular windows must be selectable")
        print("PASS: default selection includes settings and external regular windows")

        let localPoint = CGPoint(x: localSettings.midX, y: localSettings.midY)
        let externalProcess = ownProcess + 1
        windowInfo = [window(settings, owner: ownProcess), window(settings.insetBy(dx: 80, dy: 60), owner: externalProcess)]
        require(ScreenshotSnapTargetGeometry.target(at: localPoint, in: query(screen)) == localSettings,
            "A larger foreground settings window must win over a smaller window behind it")
        let component = localSettings.insetBy(dx: 100, dy: 80)
        require(ScreenshotSnapTargetGeometry.target(at: localPoint, component: component, in: query(screen)) == component,
            "A verified foreground AX component must retain precedence over its window")
        print("PASS: foreground window order and component precedence are preserved")

        let pinWindow = NSWindow(contentRect: settings, styleMask: [.borderless], backing: .buffered, defer: false)
        pinWindow.isReleasedWhenClosed = false
        pinWindow.level = .screenSaver
        let pinController = ScreenshotEditorWindowController(window: pinWindow)
        pinController.isPinnedPresentation = true
        defer { pinController.close() }
        let pinnedRecord = window(settings, layer: pinWindow.level.rawValue, owner: ownProcess, number: pinWindow.windowNumber)
        windowInfo = [
            window(bounds, layer: NSWindow.Level.screenSaver.rawValue, owner: ownProcess),
            pinnedRecord,
            window(settings, owner: externalProcess),
        ]
        require(query(screen) == [localSettings, localSettings], "A pinned image must remain a whole-window target above the underlying app")
        accessibilityQueries = 0
        _ = ScreenshotSnapTargetProvider.accessibilityRect(
            at: localPoint, processIdentifier: externalProcess, displayBounds: bounds
        )
        require(accessibilityQueries == 0, "A pinned image must block AX snapping through to the application underneath")
        pinController.isPinnedPresentation = false
        require(query(screen) == [localSettings], "An unpinned editor overlay must not become a snap target")
        _ = ScreenshotSnapTargetProvider.accessibilityRect(
            at: localPoint, processIdentifier: externalProcess, displayBounds: bounds
        )
        require(accessibilityQueries == 1, "An unpinned overlay must not block the captured application")
        print("PASS: pinned image identity controls whole-window snapping and accessibility ownership")

        windowInfo = [window(settings, owner: ownProcess), window(settings, owner: externalProcess)]
        accessibilityQueries = 0
        _ = ScreenshotSnapTargetProvider.accessibilityRect(
            at: localPoint, processIdentifier: externalProcess, displayBounds: bounds
        )
        require(accessibilityQueries == 0, "Settings must block AX queries to the previous external application underneath")

        windowInfo = [window(settings, owner: externalProcess), window(settings, owner: ownProcess)]
        _ = ScreenshotSnapTargetProvider.accessibilityRect(
            at: localPoint, processIdentifier: externalProcess, displayBounds: bounds
        )
        require(accessibilityQueries == 1, "The actual frontmost external application must retain component snapping")
        print("PASS: accessibility queries follow the actual frontmost regular window")

        for fullDisplay in [bounds, bounds.insetBy(dx: bounds.width * 0.005, dy: bounds.height * 0.005)] {
            windowInfo = [window(fullDisplay, owner: externalProcess)]
            require(query(screen).isEmpty, "Full-display windows must remain excluded from whole-window snapping")
            accessibilityQueries = 0
            _ = ScreenshotSnapTargetProvider.accessibilityRect(
                at: localPoint, processIdentifier: externalProcess, displayBounds: bounds
            )
            require(accessibilityQueries == 1, "Full-display foreground windows must retain internal component snapping")

            windowInfo = [window(fullDisplay, owner: ownProcess), window(settings, owner: externalProcess)]
            accessibilityQueries = 0
            _ = ScreenshotSnapTargetProvider.accessibilityRect(
                at: localPoint, processIdentifier: externalProcess, displayBounds: bounds
            )
            require(accessibilityQueries == 0, "Full-display foreground windows must block AX queries to another application underneath")
        }
        print("PASS: full-display windows retain foreground ownership and component snapping")

        for level in [NSWindow.Level.floating, .modalPanel, .popUpMenu] {
            windowInfo = [
                window(bounds, layer: NSWindow.Level.screenSaver.rawValue, owner: ownProcess),
                window(settings, layer: level.rawValue, owner: externalProcess),
                window(settings, owner: ownProcess),
            ]
            accessibilityQueries = 0
            _ = ScreenshotSnapTargetProvider.accessibilityRect(
                at: localPoint, processIdentifier: externalProcess, displayBounds: bounds
            )
            require(accessibilityQueries == 1, "External floating and modal windows must retain component snapping above another application")
            _ = ScreenshotSnapTargetProvider.accessibilityRect(
                at: localPoint, processIdentifier: ownProcess, displayBounds: bounds
            )
            require(accessibilityQueries == 1, "External floating windows must block AX queries to an application underneath")
        }
        let smallWindow = CGRect(x: settings.midX - 10, y: settings.midY - 10, width: 20, height: 20)
        windowInfo = [window(smallWindow, layer: NSWindow.Level.floating.rawValue, owner: externalProcess)]
        require(query(screen).isEmpty, "Small floating windows must remain excluded from whole-window snapping")
        accessibilityQueries = 0
        _ = ScreenshotSnapTargetProvider.accessibilityRect(
            at: localPoint, processIdentifier: externalProcess, displayBounds: bounds
        )
        require(accessibilityQueries == 1, "Small visible windows must retain accessibility component snapping")
        print("PASS: external floating, modal and small windows retain component ownership")

        windowInfo = [window(settings, owner: nil), window(settings, owner: externalProcess)]
        require(query(screen) == [localSettings, localSettings], "An unknown window owner must not exclude a regular window by default")
        accessibilityQueries = 0
        _ = ScreenshotSnapTargetProvider.accessibilityRect(
            at: localPoint, processIdentifier: externalProcess, displayBounds: bounds
        )
        require(accessibilityQueries == 0, "An unknown frontmost window owner must block AX queries to a window underneath")
        print("PASS: unknown owners retain window snapping and block AX penetration")

        let ignoredWindows = [
            window(bounds, layer: NSWindow.Level.screenSaver.rawValue, owner: ownProcess),
            window(settings, layer: NSWindow.Level.statusBar.rawValue, owner: ownProcess),
            window(settings, layer: NSWindow.Level.floating.rawValue, owner: ownProcess),
            window(bounds, owner: ownProcess + 1),
            window(settings, alpha: 0.01, owner: ownProcess + 1),
            window(CGRect(x: bounds.minX + 10, y: bounds.minY + 10, width: 39, height: 30), owner: ownProcess + 1),
            window(CGRect(x: bounds.minX + 10, y: bounds.minY + 10, width: 40, height: 29), owner: ownProcess + 1),
        ]
        windowInfo = ignoredWindows + [
            window(settings, owner: ownProcess),
            window(external, owner: ownProcess + 1),
        ]
        require(query(screen) == [localSettings, localExternal], "Selection/island overlays, invisible, full-display and tiny windows must stay excluded")
        require(ScreenshotSnapTargetGeometry.target(at: .zero, in: query(screen)) == nil,
            "A point outside a regular window must not snap to an overlay")
        windowInfo = [window(settings, alpha: 0.01, owner: nil)] + ignoredWindows + [window(settings, owner: externalProcess)]
        accessibilityQueries = 0
        _ = ScreenshotSnapTargetProvider.accessibilityRect(
            at: localPoint, processIdentifier: externalProcess, displayBounds: bounds
        )
        require(accessibilityQueries == 1, "Excluded overlays and windows must not block the actual application's AX components")
        print("PASS: overlay and visibility filters remain effective")

        for displayBounds in [
            CGRect(x: -1_920, y: -1_080, width: 1_920, height: 1_080),
            CGRect(x: 1_440, y: -900, width: 1_920, height: 1_080),
        ] {
            let crossScreenWindow = CGRect(x: displayBounds.minX + 40, y: displayBounds.minY + 60, width: 400, height: 300)
            windowInfo = [window(crossScreenWindow, owner: externalProcess)]
            accessibilityQueries = 0
            _ = ScreenshotSnapTargetProvider.accessibilityRect(
                at: CGPoint(x: 120, y: 100), processIdentifier: externalProcess, displayBounds: displayBounds
            )
            require(accessibilityQueries == 1, "Frontmost process lookup must translate display-local coordinates")
            _ = ScreenshotSnapTargetProvider.accessibilityRect(
                at: .zero, processIdentifier: externalProcess, displayBounds: displayBounds
            )
            require(accessibilityQueries == 1, "A point outside regular windows must not query AX")
        }
        print("PASS: accessibility ownership respects negative and offset display origins")

        let candidates = [
            ScreenshotWindowCandidate(rect: settings, layer: 0, alpha: 1, ownerProcessIdentifier: ownProcess),
            ScreenshotWindowCandidate(rect: external, layer: 0, alpha: 1, ownerProcessIdentifier: ownProcess + 1),
        ]
        require(ScreenshotSnapTargetProvider.filteredWindowRects(
            candidates,
            excludingProcessIdentifier: ownProcess
        ) == [external], "Explicit process exclusion must remain available")
        print("PASS: explicit process exclusion is preserved")

        windowInfo = [[:], [kCGWindowBounds as String: "invalid"]]
        require(query(screen).isEmpty, "Malformed window records must not become snap targets")
        windowInfo = []
        require(query(screen).isEmpty, "An empty window list must produce no targets")
        windowInfo = nil
        require(query(screen).isEmpty, "An unavailable window list must produce no targets")
        accessibilityQueries = 0
        _ = ScreenshotSnapTargetProvider.accessibilityRect(
            at: localPoint, processIdentifier: externalProcess, displayBounds: bounds
        )
        require(accessibilityQueries == 0, "An unavailable window list must not query AX")
        print("PASS: malformed, empty and unavailable window lists fail safely")
    }
}
''')
PYTHON

xcrun swiftc -swift-version 6 -parse-as-library "$TEST_ROOT/Snapping.swift" -o "$TEST_ROOT/snapping-tests"
"$TEST_ROOT/snapping-tests"
