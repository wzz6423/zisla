import AppKit
import CoreGraphics
import SwiftUI
import Testing
import ZislaKit

@testable import Zisla

@MainActor
struct DesktopPinScrollTests {
    @Test
    func selectedLongTextScrollsWithoutMovingThePin() async throws {
        _ = NSApplication.shared
        let id = UUID()
        let suite = "DesktopPinScrollTests.\(id)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        weak var clickedWindow: DesktopPinWindow?
        let window = DesktopPinWindow(
            id: id, sourceTitle: "剪贴板历史", sourceSymbol: "clipboard",
            languageStore: AppLanguageStore(defaults: defaults),
            initialFrame: CGRect(origin: CGPoint(x: 100, y: 100), size: DesktopPinWindow.size),
            focus: { clickedWindow?.setFocus(.pin(id)) },
            edit: {}, save: {}, toggleAlwaysOnTop: {}, unpin: {}
        )
        clickedWindow = window
        defer {
            window.close()
            DesktopPinWindow.removeSavedFrame(for: id)
            defaults.removePersistentDomain(forName: suite)
        }
        let host = try #require(window.panel.contentView)
        let frame = window.frame
        let fullText = (1...60).map { "Line \($0) of the desktop pin" }.joined(separator: "\n")
        window.preview = .text(fullText, editable: true)
        await settle(host)
        #expect(scrollView(in: host) == nil)

        let events = try [NSEvent.EventType.leftMouseDown, .leftMouseUp].map { type in
            try #require(NSEvent.mouseEvent(with: type, location: CGPoint(x: 80, y: 155), modifierFlags: [],
                                            timestamp: 0, windowNumber: window.panel.windowNumber, context: nil,
                                            eventNumber: 0, clickCount: 1, pressure: 1))
        }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            events.forEach { window.panel.sendEvent($0) }
        }
        await settle(host)
        let scroll = try #require(scrollView(in: host))
        let document = try #require(scroll.documentView)
        let viewportHeight = scroll.contentView.bounds.height
        #expect(viewportHeight > 0 && viewportHeight < frame.height)
        #expect(document.frame.height > 4 * viewportHeight)

        let wheel = try #require(CGEvent(scrollWheelEvent2Source: nil, units: .line,
                                         wheelCount: 1, wheel1: -8, wheel2: 0, wheel3: 0))
        let scrollEvent = try #require(NSEvent(cgEvent: wheel))
        #expect(!window.panel.handlePointerEvent(scrollEvent))
        let initialOffset = scroll.contentView.bounds.minY
        scroll.scrollWheel(with: scrollEvent)
        for _ in 0..<20 where scroll.contentView.bounds.minY <= initialOffset {
            try await Task.sleep(for: .milliseconds(25))
        }
        #expect(scroll.contentView.bounds.minY > initialOffset)
        #expect(window.frame == frame)

        scroll.scrollerStyle = .legacy
        scroll.contentView.scroll(to: CGPoint(x: 0, y: document.frame.height - viewportHeight))
        scroll.reflectScrolledClipView(scroll.contentView)
        await settle(host)
        let scroller = try #require(scroll.verticalScroller)
        let knob = scroller.rect(for: .knob)
        #expect(!knob.isEmpty)
        let knobCenter = scroller.convert(CGPoint(x: knob.midX, y: knob.midY), to: nil)
        let knobDown = try #require(NSEvent.mouseEvent(with: .leftMouseDown, location: knobCenter, modifierFlags: [],
                                                       timestamp: 0, windowNumber: window.panel.windowNumber, context: nil,
                                                       eventNumber: 0, clickCount: 1, pressure: 1))
        #expect(!window.panel.handlePointerEvent(knobDown))

        withTransaction(transaction) { window.setFocus(.application) }
        await settle(host)
        #expect(scrollView(in: host) == nil)
    }

    private func scrollView(in view: NSView) -> NSScrollView? {
        if let scroll = view as? NSScrollView { return scroll }
        return view.subviews.lazy.compactMap { scrollView(in: $0) }.first
    }

    private func settle(_ view: NSView) async {
        for _ in 0..<3 {
            view.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }
    }
}
