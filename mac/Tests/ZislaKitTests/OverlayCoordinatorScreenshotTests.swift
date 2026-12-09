import AppKit
import Testing
@testable import ZislaKit

struct OverlayCoordinatorScreenshotTests {
    @Test @MainActor
    func capturePreservesVisibleCollapsedPanelsUntilCaptureCompletes() throws {
        let fixture = Fixture()
        defer { fixture.coordinator.stop() }
        fixture.coordinator.updateScreens([fixture.screen], repositionVisiblePanel: false)
        let panel = try #require(fixture.content.window)
        panel.alphaValue = 0

        fixture.coordinator.setScreenshotCaptureInProgress(true)
        fixture.coordinator.setPersistentContentVisible(false)
        fixture.coordinator.refreshPersistentPanels()
        #expect(panel.isVisible, "A collapsed island must remain in the frame while capture is pending")

        fixture.coordinator.setScreenshotCaptureInProgress(false)
        #expect(!panel.isVisible, "Ending capture must apply visibility changes deferred during capture")
    }

    @Test @MainActor
    func capturePreservesCollapsedPanelFramesAndReplaysDeferredLayout() throws {
        let fixture = Fixture()
        defer { fixture.coordinator.stop() }
        fixture.coordinator.updateScreens([fixture.screen], repositionVisiblePanel: false)
        let panel = try #require(fixture.content.window)
        panel.alphaValue = 0
        let originalFrame = panel.frame

        fixture.coordinator.setScreenshotCaptureInProgress(true)
        fixture.offset = 40
        fixture.coordinator.refreshPersistentPanels()
        #expect(panel.frame == originalFrame, "Capture must preserve the collapsed island's original position")

        fixture.coordinator.setScreenshotCaptureInProgress(false)
        #expect(panel.frame == originalFrame.offsetBy(dx: 40, dy: 0))
    }

    @Test @MainActor
    func captureDoesNotRevealPreviouslyHiddenCollapsedPanels() throws {
        let fixture = Fixture()
        defer { fixture.coordinator.stop() }
        fixture.coordinator.setPersistentContentVisible(false)
        fixture.coordinator.updateScreens([fixture.screen], repositionVisiblePanel: false)

        fixture.coordinator.setScreenshotCaptureInProgress(true)
        fixture.coordinator.setPersistentContentVisible(true)
        #expect(fixture.content.window == nil, "Capture must not add an island absent from the original frame")

        fixture.coordinator.setScreenshotCaptureInProgress(false)
        let panel = try #require(fixture.content.window)
        panel.alphaValue = 0
        #expect(panel.isVisible)
    }

    @Test @MainActor
    func frozenSelectionHidesLivePanelsBeforeTheCaptureHoldEnds() throws {
        let fixture = Fixture()
        defer { fixture.coordinator.stop() }
        fixture.coordinator.updateScreens([fixture.screen], repositionVisiblePanel: false)
        let panel = try #require(fixture.content.window)
        panel.alphaValue = 0

        fixture.coordinator.setScreenshotCaptureInProgress(true)
        fixture.coordinator.setScreenshotActive(true)
        #expect(!panel.isVisible, "The frozen frame must replace live panels before selection appears")
        fixture.coordinator.setScreenshotCaptureInProgress(false)
        fixture.coordinator.refreshPersistentPanels()
        #expect(!panel.isVisible, "Ending capture must not reveal panels over the frozen selection")

        fixture.coordinator.setScreenshotActive(false)
        #expect(panel.isVisible)
    }

    @Test @MainActor
    func screenLockStillHidesCollapsedPanelsDuringCapture() throws {
        let fixture = Fixture()
        defer { fixture.coordinator.stop() }
        fixture.coordinator.updateScreens([fixture.screen], repositionVisiblePanel: false)
        let panel = try #require(fixture.content.window)
        panel.alphaValue = 0

        fixture.coordinator.setScreenshotCaptureInProgress(true)
        fixture.coordinator.setScreenLocked(true)
        fixture.coordinator.setScreenshotCaptureInProgress(false)
        #expect(!panel.isVisible, "Capture must not override lock-screen suppression")
    }

    @MainActor
    private final class Fixture {
        let content = NSView()
        let screen = ScreenSnapshot(
            displayID: 101,
            frame: CGRect(x: -100_000, y: -100_000, width: 1_440, height: 900),
            visibleFrame: CGRect(x: -100_000, y: -100_000, width: 1_440, height: 875)
        )
        var offset: CGFloat = 0
        lazy var coordinator = OverlayCoordinator(
            contentView: NSView(),
            persistentContentViewProvider: { [unowned self] _ in content },
            persistentPanelFrameProvider: { [unowned self] in $0.collapsedFrame.offsetBy(dx: offset, dy: 0) }
        )
    }
}
