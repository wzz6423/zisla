import AppKit
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

@MainActor
struct DesktopPinResizeTests {
    @Test(arguments: [false, true])
    func imageCardTracksItsImageRatioInBothResizeDirections(isPortrait: Bool) {
        let id = UUID()
        let window = makeWindow(id: id)
        defer {
            window.close()
            DesktopPinWindow.removeSavedFrame(for: id)
        }
        let imageSize = isPortrait ? CGSize(width: 100, height: 160) : CGSize(width: 240, height: 150)
        let name = isPortrait ? "portrait.png" : nil
        window.preview = .image(name, image: NSImage(size: imageSize))
        let verticalChrome: CGFloat = isPortrait ? 80 : 56
        let panel = window.panel
        setSize(CGSize(width: 264, height: 240 * imageSize.height / imageSize.width + verticalChrome), on: panel)
        let original = panel.frame.size
        expectImageRatio(original, verticalChrome: verticalChrome, imageSize: imageSize)

        panel.contentMaxSize = CGSize(width: 800, height: 700)
        let wider = window.windowWillResize(panel, to: CGSize(width: original.width + 80, height: original.height))
        expectImageRatio(wider, verticalChrome: verticalChrome, imageSize: imageSize)
        #expect(wider.width > original.width)
        #expect(wider.height > original.height)

        let taller = window.windowWillResize(panel, to: CGSize(width: original.width, height: original.height + 100))
        expectImageRatio(taller, verticalChrome: verticalChrome, imageSize: imageSize)
        #expect(taller.height > original.height)

        let smaller = window.windowWillResize(panel, to: CGSize(width: 32, height: original.height))
        #expect(smaller.width >= panel.contentMinSize.width)
        #expect(smaller.height >= panel.contentMinSize.height)
        #expect(smaller.width <= panel.contentMinSize.width + 1)
        #expect(smaller.height <= panel.contentMinSize.height + 1)

        let larger = window.windowWillResize(panel, to: CGSize(width: 2_000, height: 2_000))
        #expect(larger.width <= panel.contentMaxSize.width)
        #expect(larger.height <= panel.contentMaxSize.height)
        expectImageRatio(larger, verticalChrome: verticalChrome, imageSize: imageSize)
    }

    @Test(arguments: [false, true])
    func reversingAnEdgeDragShrinksTheImageInTheSameGesture(vertical: Bool) {
        let id = UUID()
        let window = makeWindow(id: id)
        defer {
            window.close()
            DesktopPinWindow.removeSavedFrame(for: id)
        }
        let panel = window.panel
        let imageSize = CGSize(width: 100, height: 200)
        window.preview = .image(nil, image: NSImage(size: imageSize))
        panel.contentMaxSize = CGSize(width: 800, height: 700)
        let start = CGSize(width: 264, height: 536)
        setSize(start, on: panel)
        window.windowWillStartLiveResize(Notification(name: NSWindow.willStartLiveResizeNotification, object: panel))

        let outward = vertical ? CGSize(width: start.width, height: 696) : CGSize(width: 344, height: start.height)
        let expanded = window.windowWillResize(panel, to: outward)
        #expect(expanded.width > start.width && expanded.height > start.height)
        setSize(expanded, on: panel)

        let inward = vertical ? CGSize(width: panel.frame.width, height: 596) : CGSize(width: 294, height: panel.frame.height)
        let reduced = window.windowWillResize(panel, to: inward)
        #expect(reduced.width < expanded.width && reduced.height < expanded.height)
        expectImageRatio(reduced, verticalChrome: 56, imageSize: imageSize)
        setSize(reduced, on: panel)
        let restored = window.windowWillResize(panel, to: start)
        #expect(restored == start)
        setSize(restored, on: panel)
        window.windowDidEndLiveResize(Notification(name: NSWindow.didEndLiveResizeNotification, object: panel))
        #expect(window.frame.height <= start.height + 1)
    }

    @Test
    func tallImagesCanShrinkBelowTheHeightImpliedByTheMinimumCardWidth() {
        let id = UUID()
        let window = makeWindow(id: id)
        defer {
            window.close()
            DesktopPinWindow.removeSavedFrame(for: id)
        }
        let panel = window.panel
        window.preview = .image(nil, image: NSImage(size: CGSize(width: 100, height: 500)))
        panel.contentMaxSize = CGSize(width: 800, height: 700)
        setSize(CGSize(width: panel.contentMinSize.width, height: 700), on: panel)

        let proposed = CGSize(width: panel.frame.width, height: 350)
        let reduced = window.windowWillResize(panel, to: proposed)
        #expect(abs(reduced.height - proposed.height) <= 1)
        #expect(reduced.width == panel.contentMinSize.width)

        setSize(reduced, on: panel)
        let widened = CGSize(width: panel.frame.width + 8, height: panel.frame.height)
        let resized = window.windowWillResize(panel, to: widened)
        #expect(abs(resized.height - (panel.frame.height + 40)) <= 1)
        let compact = window.windowWillResize(panel, to: panel.contentMinSize)
        #expect(abs(compact.height - panel.contentMinSize.height) <= 1)
        #expect(compact.width == panel.contentMinSize.width)
    }

    @Test(arguments: [AppLanguage.english, .arabic])
    func cornerHandleResizesFromInsideTheWindowAndKeepsTheDragAfterLeavingIt(language: AppLanguage) async throws {
        let id = UUID()
        let suite = "DesktopPinResizeTests.\(id)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let languageStore = AppLanguageStore(defaults: defaults)
        languageStore.language = language
        let window = makeWindow(id: id, languageStore: languageStore)
        defer {
            window.close()
            DesktopPinWindow.removeSavedFrame(for: id)
            defaults.removePersistentDomain(forName: suite)
        }
        let panel = window.panel
        let fit = try #require((panel.screen ?? NSScreen.main)?.visibleFrame)
        let imageSize = CGSize(width: 100, height: 100)
        window.preview = .image(nil, image: NSImage(size: imageSize))
        let start = CGRect(x: fit.minX + 50, y: fit.minY + 100, width: 264, height: 296)
        panel.setFrame(start, display: false)
        try await layout(panel)

        let content = CGPoint(x: start.width - 48, y: 18)
        #expect(try !pointer(.leftMouseDown, at: content, in: panel))
        let grip = CGPoint(x: start.width - 30, y: 16)
        let origin = panel.convertPoint(toScreen: grip)
        let grabbed = try pointer(.leftMouseDown, at: grip, in: panel, screenPoint: origin)
        try #require(grabbed)
        #expect(window.frame == start)

        let outside = CGPoint(x: start.width + 10, y: -8)
        let expandedPointer = CGPoint(x: origin.x + 60, y: origin.y - 36)
        #expect(try pointer(.leftMouseDragged, at: outside, in: panel, screenPoint: expandedPointer))
        #expect(window.frame.width == start.width + 48)
        #expect(window.frame.minX == start.minX && window.frame.maxY == start.maxY)
        expectImageRatio(window.frame.size, verticalChrome: 56, imageSize: imageSize)

        let shrunkPointer = CGPoint(x: origin.x - 50, y: origin.y + 10)
        #expect(try pointer(.leftMouseDragged, at: content, in: panel, screenPoint: shrunkPointer))
        #expect(window.frame.width == start.width - 30)
        expectImageRatio(window.frame.size, verticalChrome: 56, imageSize: imageSize)
        #expect(try pointer(.leftMouseUp, at: content, in: panel))
        let released = window.frame
        #expect(try !pointer(.leftMouseDragged, at: outside, in: panel, screenPoint: expandedPointer))
        #expect(window.frame == released)
    }

    @Test
    func cornerHandleResizesOtherCardsFreelyWithinTheDisplay() async throws {
        let id = UUID()
        let window = makeWindow(id: id)
        defer {
            window.close()
            DesktopPinWindow.removeSavedFrame(for: id)
        }
        let panel = window.panel
        let bounds = try #require((panel.screen ?? NSScreen.main)?.visibleFrame)
        window.preview = .file("document.pdf", image: nil)
        let start = CGRect(x: bounds.maxX - 280, y: bounds.minY + 100, width: 264, height: 180)
        panel.setFrame(start, display: false)
        try await layout(panel)

        let grip = CGPoint(x: start.width - 25, y: 18)
        let origin = panel.convertPoint(toScreen: grip)
        #expect(try pointer(.leftMouseDown, at: grip, in: panel, screenPoint: origin))
        let expanded = CGPoint(x: origin.x + 42, y: origin.y - 16)
        #expect(try pointer(.leftMouseDragged, at: grip, in: panel, screenPoint: expanded))
        #expect(window.frame.size == CGSize(width: 306, height: 196))
        #expect(window.frame.maxX == bounds.maxX && window.frame.maxY == start.maxY)

        let compact = CGPoint(x: origin.x - 400, y: origin.y + 300)
        #expect(try pointer(.leftMouseDragged, at: grip, in: panel, screenPoint: compact))
        #expect(window.frame.size == panel.contentMinSize)
        #expect(try pointer(.leftMouseUp, at: grip, in: panel))
    }

    @Test
    func standardCardsResizeFreelyAndRestoreTheirSavedSize() {
        let id = UUID()
        defer { DesktopPinWindow.removeSavedFrame(for: id) }
        let first = makeWindow(id: id)
        first.preview = .file("document.pdf", image: NSImage(size: CGSize(width: 128, height: 128)))
        #expect(first.panel.styleMask.contains(.resizable))
        let requested = CGSize(width: 350, height: 225)
        #expect(first.windowWillResize(first.panel, to: requested) == requested)
        first.panel.setContentSize(requested)
        let savedSize = first.frame.size
        first.panel.saveFrame(usingName: name(for: id))
        first.close()

        let restored = makeWindow(id: id)
        defer { restored.close() }
        #expect(savedSize != DesktopPinWindow.size)
        #expect(restored.frame.size == savedSize)
    }

    @Test
    func frameFitsWhenItsOriginalDisplayIsDisconnected() {
        let oldFrame = CGRect(x: 1_200, y: 640, width: 1_400, height: 1_100)
        let display = CGRect(x: -1_024, y: 40, width: 1_024, height: 720)
        #expect(DesktopPinWindow.clampedFrame(oldFrame, in: display) == display)
    }

    private func makeWindow(id: UUID, languageStore: AppLanguageStore = AppLanguageStore()) -> DesktopPinWindow {
        _ = NSApplication.shared
        return DesktopPinWindow(
            id: id, sourceTitle: "剪贴板历史", sourceSymbol: "clipboard", languageStore: languageStore,
            initialFrame: CGRect(origin: CGPoint(x: 100, y: 100), size: DesktopPinWindow.size),
            focus: {}, edit: {}, save: {}, toggleAlwaysOnTop: {}, unpin: {}
        )
    }

    private func expectImageRatio(_ size: CGSize, verticalChrome: CGFloat, imageSize: CGSize) {
        let width = size.width - 24
        let height = size.height - verticalChrome
        let ratio = imageSize.width / imageSize.height
        // AppKit aligns window frames to its backing pixels.
        #expect(abs(width - height * ratio) <= max(1, ratio))
    }

    private func setSize(_ size: CGSize, on panel: NSPanel) {
        panel.setFrame(CGRect(origin: panel.frame.origin, size: size), display: false)
    }

    private func layout(_ panel: NSPanel) async throws {
        let host = try #require(panel.contentView)
        for _ in 0..<3 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }
    }

    private func pointer(_ type: NSEvent.EventType, at point: CGPoint, in panel: DesktopPinPanel, screenPoint: CGPoint = .zero) throws -> Bool {
        let event = try #require(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                                                    timestamp: 0, windowNumber: panel.windowNumber, context: nil,
                                                    eventNumber: 0, clickCount: 1, pressure: 1))
        return panel.handlePointerEvent(event) { screenPoint }
    }

    private func name(for id: UUID) -> String { "DesktopPin-\(id.uuidString)" }
}
