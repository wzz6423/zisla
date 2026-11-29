import AppKit
import Testing
import ZislaKit

@testable import Zisla

@MainActor
struct DesktopPinEditorTests {
    @Test
    func editorUsesTheCardBackground() async throws {
        try await withOffscreenEditor("Example") { _, host in
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let y = bitmap.pixelsHigh / 2
            let card = try #require(bitmap.colorAt(x: bitmap.pixelsWide / 50, y: y)?.usingColorSpace(.sRGB))
            let editor = try #require(bitmap.colorAt(x: bitmap.pixelsWide / 2, y: y)?.usingColorSpace(.sRGB))
            #expect(abs(card.redComponent - editor.redComponent) < 0.025)
        }
    }

    @Test
    func editorTightensLineHeightWithoutChangingNewlines() async throws {
        let text = "First line\nSecond line\n\nLast line"
        try await withOffscreenEditor(text) { window, host in
            let editor = try #require(textEditor(in: host))
            let font = try #require(editor.font)
            if #available(macOS 26.0, *) {
                let layout = try #require(editor.textLayoutManager)
                let range = try #require(editor.textContentStorage?.documentRange)
                layout.ensureLayout(for: range)
                var rowPositions: [CGFloat] = []
                _ = layout.enumerateTextLayoutFragments(from: range.location, options: [.ensuresLayout]) { fragment in
                    rowPositions.append(fragment.layoutFragmentFrame.minY)
                    return true
                }
                _ = try #require(rowPositions.count == 4)
                #expect(rowPositions[1] - rowPositions[0] <= font.pointSize + 0.25)
                #expect(rowPositions[3] - rowPositions[1] <= 2 * font.pointSize + 0.5)
            } else {
                #expect(font.pointSize < NSFont.systemFontSize)
            }
            #expect(editor.string == text)
            #expect(window.draft == text)
        }
    }

    @Test
    func undoAndRedoShortcutsUpdateTheDraft() async throws {
        let text = "Start 111"
        let editedText = "Start Edited 👩🏽‍💻\n222"
        try await withOffscreenEditor(text) { window, host in
            let panel = window.panel
            let editor = try #require(textEditor(in: host))
            #expect(panel.makeFirstResponder(editor))
            editor.insertText("Edited 👩🏽‍💻\n222", replacementRange: (text as NSString).range(of: "111"))
            editor.breakUndoCoalescing()
            await layout(host)
            #expect(window.draft == editedText)

            let undo = try key("z", in: panel)
            #expect(panel.performKeyEquivalent(with: undo))
            #expect(editor.string == text && window.draft == text)
            await layout(host)

            let redo = try key("Z", in: panel, modifiers: [.command, .shift])
            #expect(panel.performKeyEquivalent(with: redo))
            #expect(editor.string == editedText && window.draft == editedText)
            #expect(!panel.isVisible)
        }
    }

    @Test
    func commandWInvokesTheCardCloseAction() async throws {
        var closeCount = 0
        try await withOffscreenEditor("Example", unpin: { closeCount += 1 }) { window, _ in
            let panel = window.panel
            let menuItem = NSMenuItem(title: "", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
            #expect(panel.validateUserInterfaceItem(menuItem))
            let otherShortcut = try key("w", in: panel, modifiers: [.command, .shift])
            #expect(!panel.performKeyEquivalent(with: otherShortcut))
            #expect(closeCount == 0)
            let shortcut = try key("w", in: panel)
            #expect(panel.performKeyEquivalent(with: shortcut))
            #expect(closeCount == 1)
            panel.performClose(menuItem)
            #expect(closeCount == 2)
        }
    }

    private func withOffscreenEditor(
        _ text: String,
        unpin: @escaping () -> Void = {},
        run: (DesktopPinWindow, NSView) async throws -> Void
    ) async throws {
        _ = NSApplication.shared
        let id = UUID()
        let suite = "DesktopPinEditorTests.\(id)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let window = DesktopPinWindow(
            id: id, sourceTitle: "剪贴板历史", sourceSymbol: "clipboard",
            languageStore: AppLanguageStore(defaults: defaults),
            initialFrame: CGRect(origin: CGPoint(x: 100, y: 100), size: DesktopPinWindow.size),
            focus: {}, edit: {}, save: {}, toggleAlwaysOnTop: {}, unpin: unpin
        )
        defer {
            window.close()
            DesktopPinWindow.removeSavedFrame(for: id)
            defaults.removePersistentDomain(forName: suite)
        }
        window.panel.appearance = NSAppearance(named: .aqua)
        window.setFocus(.pin(id))
        window.draft = text
        let host = try #require(window.panel.contentView)
        await layout(host)
        try await run(window, host)
    }

    private func layout(_ host: NSView) async {
        for _ in 0..<3 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }
    }

    private func textEditor(in view: NSView) -> NSTextView? {
        if let text = view as? NSTextView { return text }
        return view.subviews.lazy.compactMap { textEditor(in: $0) }.first
    }

    private func key(_ value: String, in panel: NSPanel, modifiers: NSEvent.ModifierFlags = .command) throws -> NSEvent {
        try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers,
                                      timestamp: 0, windowNumber: panel.windowNumber, context: nil, characters: value,
                                      charactersIgnoringModifiers: value.lowercased(), isARepeat: false,
                                      keyCode: value == "w" ? 13 : 6))
    }
}
