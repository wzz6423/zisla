import AppKit
import Testing

@testable import Zisla
@testable import ZislaKit

@MainActor
@Suite(.serialized)
struct ShelfShareRegressionTests {
    @Test
    func sharingAnchorFallsBackToInteractivePanelAfterPointerMoves() {
        let persistent = makePanel(
            frame: CGRect(x: 0, y: 0, width: 320, height: 180),
            ignoresMouseEvents: true
        )
        let interactive = makePanel(
            frame: CGRect(x: 2_000, y: 400, width: 640, height: 360),
            ignoresMouseEvents: false
        )
        defer {
            persistent.panel.orderOut(nil)
            interactive.panel.orderOut(nil)
        }

        let anchor = AppModel.sharingPickerAnchor(
            from: nil,
            at: CGPoint(x: 10_000, y: 10_000),
            windows: [persistent.panel, interactive.panel]
        )

        #expect(anchor === interactive.contentView)
    }

    @Test
    func sharingAnchorUsesPanelOnTriggerScreenWhenMultipleAreInteractive() {
        let first = makePanel(
            frame: CGRect(x: -1_920, y: 0, width: 640, height: 360),
            ignoresMouseEvents: false
        )
        let second = makePanel(
            frame: CGRect(x: 1_440, y: 0, width: 640, height: 360),
            ignoresMouseEvents: false
        )
        defer {
            first.panel.orderOut(nil)
            second.panel.orderOut(nil)
        }

        let anchor = AppModel.sharingPickerAnchor(
            from: nil,
            at: CGPoint(x: 1_600, y: 180),
            windows: [first.panel, second.panel]
        )

        #expect(anchor === second.contentView)
    }

    @Test
    func explicitSharingAnchorTakesPriority() {
        let explicitView = NSView()

        let anchor = AppModel.sharingPickerAnchor(
            from: explicitView,
            at: .zero,
            windows: []
        )

        #expect(anchor === explicitView)
    }

    @Test
    func holdsDynamicIslandOnlyForDynamicIslandPanels() {
        let shakePanel = FileShelfShakeController.makeWindow(
            contentView: NSView(),
            frame: CGRect(x: 0, y: 0, width: 100, height: 100)
        )
        defer { shakePanel.close() }
        let shakeAnchor = NSView()
        shakePanel.contentView?.addSubview(shakeAnchor)
        #expect(!AppModel.holdsDynamicIslandForSharing(anchor: shakeAnchor, clipboardAssistantAnchor: nil))

        let islandPanel = IslandPanel(contentView: NSView(), frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        islandPanel.isDynamicIsland = true
        defer { islandPanel.close() }
        let islandAnchor = NSView()
        islandPanel.contentView?.addSubview(islandAnchor)
        #expect(AppModel.holdsDynamicIslandForSharing(anchor: islandAnchor, clipboardAssistantAnchor: nil))
        #expect(!AppModel.holdsDynamicIslandForSharing(anchor: islandAnchor, clipboardAssistantAnchor: islandAnchor))

        let regularWindow = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 100, height: 100),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        regularWindow.isReleasedWhenClosed = false
        defer { regularWindow.close() }
        let regularAnchor = NSView()
        regularWindow.contentView?.addSubview(regularAnchor)
        #expect(!AppModel.holdsDynamicIslandForSharing(anchor: regularAnchor, clipboardAssistantAnchor: nil))

        let detachedAnchor = NSView()
        #expect(!AppModel.holdsDynamicIslandForSharing(anchor: detachedAnchor, clipboardAssistantAnchor: nil))
    }

    @Test
    func sharingPickerLifecycleInvokesCompletionAndIgnoresStalePickers() {
        var lifecycle = SharingPickerLifecycle()
        let firstPicker = NSSharingServicePicker(items: ["first"])
        let secondPicker = NSSharingServicePicker(items: ["second"])
        var completions: [String] = []

        let initial = lifecycle.replace(with: firstPicker, dismissesClipboardAssistant: true) {
            completions.append("first")
        }
        #expect(initial.previousPicker == nil)
        #expect(initial.previousCompletion == nil)
        #expect(lifecycle.activePicker === firstPicker)

        let replaced = lifecycle.replace(with: secondPicker, dismissesClipboardAssistant: false) {
            completions.append("second")
        }
        #expect(replaced.previousPicker === firstPicker)
        replaced.previousCompletion?()
        #expect(completions == ["first"])
        #expect(lifecycle.activePicker === secondPicker)

        #expect(lifecycle.complete(firstPicker) == nil)
        #expect(lifecycle.activePicker === secondPicker)

        let completed = lifecycle.complete(secondPicker)
        #expect(completed?.dismissesClipboardAssistant == false)
        completed?.completion?()
        #expect(completions == ["first", "second"])
        #expect(lifecycle.activePicker == nil)
        #expect(lifecycle.complete(secondPicker) == nil)

        let thirdPicker = NSSharingServicePicker(items: ["third"])
        _ = lifecycle.replace(with: thirdPicker, dismissesClipboardAssistant: true) {
            completions.append("third")
        }
        let reset = lifecycle.reset()
        #expect(reset.picker === thirdPicker)
        reset.completion?()
        #expect(completions == ["first", "second", "third"])
        #expect(lifecycle.activePicker == nil)
        #expect(lifecycle.reset().picker == nil)
    }

    private func makePanel(
        frame: CGRect,
        ignoresMouseEvents: Bool
    ) -> (panel: IslandPanel, contentView: NSView) {
        let contentView = NSView()
        let panel = IslandPanel(contentView: contentView, frame: frame)
        panel.alphaValue = 0
        panel.ignoresMouseEvents = ignoresMouseEvents
        panel.orderFrontRegardless()
        return (panel, contentView)
    }
}
