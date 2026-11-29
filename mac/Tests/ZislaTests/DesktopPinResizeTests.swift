import AppKit
import Testing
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

    private func makeWindow(id: UUID) -> DesktopPinWindow {
        _ = NSApplication.shared
        return DesktopPinWindow(
            id: id, sourceTitle: "剪贴板历史", sourceSymbol: "clipboard", languageStore: AppLanguageStore(),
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

    private func name(for id: UUID) -> String { "DesktopPin-\(id.uuidString)" }
}
