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
        let original = window.frame.size
        let verticalChrome: CGFloat = isPortrait ? 80 : 56
        expectImageRatio(original, verticalChrome: verticalChrome, imageSize: imageSize)

        let panel = window.panel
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
        expectImageRatio(smaller, verticalChrome: verticalChrome, imageSize: imageSize)

        let larger = window.windowWillResize(panel, to: CGSize(width: 2_000, height: 2_000))
        #expect(larger.width <= panel.contentMaxSize.width)
        #expect(larger.height <= panel.contentMaxSize.height)
        expectImageRatio(larger, verticalChrome: verticalChrome, imageSize: imageSize)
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

    private func name(for id: UUID) -> String { "DesktopPin-\(id.uuidString)" }
}
