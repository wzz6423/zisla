import AppKit
import Testing
import ZislaKit

@testable import Zisla

@MainActor
struct DesktopPinEditorTests {
    @Test
    func editorUsesTheCardBackground() async throws {
        _ = NSApplication.shared
        let id = UUID()
        let suite = "DesktopPinEditorTests.\(id)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let window = DesktopPinWindow(
            id: id, sourceTitle: "剪贴板历史", sourceSymbol: "clipboard",
            languageStore: AppLanguageStore(defaults: defaults),
            initialFrame: CGRect(origin: CGPoint(x: 100, y: 100), size: DesktopPinWindow.size),
            focus: {}, edit: {}, save: {}, toggleAlwaysOnTop: {}, unpin: {}
        )
        defer {
            window.close()
            DesktopPinWindow.removeSavedFrame(for: id)
            defaults.removePersistentDomain(forName: suite)
        }
        window.panel.appearance = NSAppearance(named: .aqua)
        window.setFocus(.pin(id))
        window.draft = "Example"
        let host = try #require(window.panel.contentView)
        for _ in 0..<3 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let y = bitmap.pixelsHigh / 2
        let card = try #require(bitmap.colorAt(x: bitmap.pixelsWide / 50, y: y)?.usingColorSpace(.sRGB))
        let editor = try #require(bitmap.colorAt(x: bitmap.pixelsWide / 2, y: y)?.usingColorSpace(.sRGB))
        #expect(abs(card.redComponent - editor.redComponent) < 0.025)
    }
}
