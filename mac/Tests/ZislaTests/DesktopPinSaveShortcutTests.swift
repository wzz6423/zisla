import AppKit
import Testing
import ZislaKit

@testable import Zisla

@MainActor
struct DesktopPinSaveShortcutTests {
    @Test
    func commandSSavesOnlyAValidDraftInEditMode() throws {
        _ = NSApplication.shared
        let id = UUID()
        let suite = "DesktopPinSaveShortcutTests.\(id)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        var saveCount = 0
        let window = DesktopPinWindow(
            id: id, sourceTitle: "剪贴板历史", sourceSymbol: "clipboard",
            languageStore: AppLanguageStore(defaults: defaults),
            initialFrame: CGRect(origin: CGPoint(x: 100, y: 100), size: DesktopPinWindow.size),
            focus: {}, edit: {}, save: { saveCount += 1 }, toggleAlwaysOnTop: {}, unpin: {}
        )
        defer {
            window.close()
            DesktopPinWindow.removeSavedFrame(for: id)
            defaults.removePersistentDomain(forName: suite)
        }
        let panel = window.panel
        let save = try key(in: panel, modifiers: .command)
        let other = try key(in: panel, modifiers: [.command, .option])

        window.draft = "Desktop pin edit"
        #expect(!panel.performKeyEquivalent(with: save))
        #expect(saveCount == 0)

        panel.isEditing = true
        window.draft = " \n\t"
        #expect(panel.performKeyEquivalent(with: save))
        #expect(saveCount == 0)

        window.draft = "Desktop pin edit"
        #expect(!panel.performKeyEquivalent(with: other))
        #expect(saveCount == 0)
        #expect(panel.performKeyEquivalent(with: save))
        #expect(saveCount == 1)
        #expect(!panel.isVisible)
    }

    private func key(in panel: NSPanel, modifiers: NSEvent.ModifierFlags) throws -> NSEvent {
        try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers,
                                      timestamp: 0, windowNumber: panel.windowNumber, context: nil, characters: "s",
                                      charactersIgnoringModifiers: "s", isARepeat: false, keyCode: 1))
    }
}
