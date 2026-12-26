import AppKit
import CoreGraphics
import Testing
@testable import ZislaKit

struct OverlayCoordinatorTests {
    @Test @MainActor
    func systemFeedbackRestoresOnlyAStillCurrentCollapsedNoticeOnItsDisplay() throws {
        let content = NSView()
        let coordinator = OverlayCoordinator(contentView: content)
        let first = ScreenSnapshot(displayID: 101, frame: CGRect(x: -100_000, y: -100_000, width: 1_440, height: 900),
                                   visibleFrame: CGRect(x: -100_000, y: -100_000, width: 1_440, height: 875))
        let second = ScreenSnapshot(displayID: 102, frame: first.frame.offsetBy(dx: 2_000, dy: 0),
                                    visibleFrame: first.visibleFrame.offsetBy(dx: 2_000, dy: 0))
        coordinator.screenSnapshotProvider = { [first, second] }
        defer { coordinator.stop() }
        coordinator.updateScreens([first, second], repositionVisiblePanel: false)
        let point = CGPoint(x: first.frame.midX, y: first.frame.midY)
        coordinator.setTransientNoticePresented(true, at: point)
        let panel = try #require(content.window)
        panel.alphaValue = 0
        #expect(panel.isVisible && !coordinator.isVisible)
        coordinator.setSystemAVHUDDisplayID(first.displayID)
        #expect(!panel.isVisible, "The collapsed main notice must give way to volume feedback")
        coordinator.setTransientNoticePresented(true, at: point)
        #expect(!panel.isVisible, "Refreshing the main notice must preserve HUD ownership")
        coordinator.setSystemAVHUDDisplayID(second.displayID)
        #expect(panel.isVisible, "Feedback on another display must restore this display's notice")
        coordinator.setSystemAVHUDDisplayID(first.displayID)
        coordinator.setTransientNoticePresented(false)
        coordinator.setSystemAVHUDDisplayID(nil)
        #expect(!panel.isVisible, "An expired notice must not reappear after HUD expiry")
        coordinator.setTransientNoticePresented(true, at: point)
        coordinator.setSystemAVHUDDisplayID(first.displayID)
        coordinator.setSystemAVHUDDisplayID(nil)
        #expect(panel.isVisible && !coordinator.isVisible)
        coordinator.showExpanded(at: point)
        #expect(coordinator.activeDisplayID == first.displayID)
        coordinator.setSystemAVHUDDisplayID(first.displayID)
        #expect(panel.isVisible && coordinator.isVisible, "Volume feedback must preserve an expanded workspace")
        coordinator.collapseImmediately()
        #expect(!panel.isVisible, "Folding an expanded workspace must preserve HUD ownership")
        coordinator.setSystemAVHUDDisplayID(nil)
        #expect(panel.isVisible, "A still-current notice must return after the HUD")
        coordinator.setSystemAVHUDDisplayID(first.displayID)
        #expect(!panel.isVisible, "A previously expanded island must also yield when collapsed")
        coordinator.updateScreens([first, second])
        #expect(!panel.isVisible, "A screen refresh must not reveal collapsed content over feedback")
        coordinator.setTransientNoticePresented(false)
        coordinator.setSystemAVHUDDisplayID(nil)
        #expect(!panel.isVisible, "An expired notice must stay hidden after a prior expansion")
        coordinator.setTransientNoticePresented(true, at: point)
        coordinator.showExpanded(at: point)
        coordinator.setSystemAVHUDDisplayID(second.displayID)
        coordinator.collapseImmediately()
        #expect(panel.isVisible, "Feedback on another display must not hide this display's collapsed notice")
    }

    @Test @MainActor
    func systemFeedbackFoldsOnlyItsDisplaysPetAndRestoresItAfterExpiry() {
        let coordinator = OverlayCoordinator(contentView: NSView(), persistentContentViewProvider: { _ in NSView() },
                                             persistentPanelFrameProvider: { $0.collapsedFrame })
        defer { coordinator.stop() }
        let first = ScreenSnapshot(displayID: 101, frame: CGRect(x: -100_000, y: -100_000, width: 1_440, height: 900),
                                   visibleFrame: CGRect(x: -100_000, y: -100_000, width: 1_440, height: 875))
        let second = ScreenSnapshot(displayID: 102, frame: first.frame.offsetBy(dx: 2_000, dy: 0),
                                    visibleFrame: first.visibleFrame.offsetBy(dx: 2_000, dy: 0))
        coordinator.updateScreens([first, second], repositionVisiblePanel: false)
        #expect(coordinator.persistentPanelDisplayIDs == [101, 102])
        coordinator.setSystemAVHUDDisplayID(102)
        #expect(coordinator.persistentPanelDisplayIDs == [101])
        coordinator.refreshPersistentPanels()
        #expect(coordinator.persistentPanelDisplayIDs == [101])
        coordinator.setSystemAVHUDDisplayID(101)
        #expect(coordinator.persistentPanelDisplayIDs == [102])
        coordinator.setSystemAVHUDDisplayID(nil)
        #expect(coordinator.persistentPanelDisplayIDs == [101, 102])
        coordinator.setSystemAVHUDDisplayID(101)
        coordinator.setPersistentContentVisible(false)
        coordinator.setSystemAVHUDDisplayID(nil)
        #expect(coordinator.persistentPanelDisplayIDs.isEmpty)
    }

    @Test @MainActor
    func tutorialPresentsIdleIslandAndKeepsHoverInteractionWithTemporaryLevel() throws {
        let content = NSView()
        let screen = ScreenSnapshot(
            displayID: 101,
            frame: CGRect(x: -100_000, y: -100_000, width: 1440, height: 900),
            visibleFrame: CGRect(x: -100_000, y: -100_000, width: 1440, height: 875)
        )
        let coordinator = OverlayCoordinator(contentView: content)
        coordinator.screenSnapshotProvider = { [screen] }
        var presentations = 0
        var visibilityChanges: [Bool] = []
        coordinator.onCollapsedSizeChanged = { _ in presentations += 1 }
        coordinator.onVisibilityChanged = { visibilityChanges.append($0) }
        coordinator.start()
        defer { coordinator.stop() }
        coordinator.setCollapsedOnTop(false)
        coordinator.setOnboardingActive(true)

        let panel = try #require(content.window as? IslandPanel)
        #expect(panel.isVisible)
        #expect(coordinator.isVisible)
        #expect(panel.ignoresMouseEvents)
        #expect(!panel.isKeyWindow)
        #expect(panel.level == IslandPanel.onTopLevel)
        #expect(visibilityChanges.isEmpty)
        let initialPresentations = presentations
        coordinator.setOnboardingActive(true)
        #expect(presentations == initialPresentations)

        let trigger = ScreenLayoutEngine().layout(for: screen).triggerFrame
        coordinator.handlePointer(at: CGPoint(x: trigger.midX, y: trigger.midY))
        #expect(!panel.ignoresMouseEvents)
        #expect(visibilityChanges.last == true)
        coordinator.collapseImmediately()
        #expect(panel.ignoresMouseEvents)
        coordinator.setOnboardingActive(false)
        #expect(panel.level == IslandPanel.onBottomLevel)
        #expect(!panel.isKeyWindow)
    }

    @Test @MainActor
    func onboardingLevelOverrideRestoresLatestPreferenceWithoutStartingServices() {
        let coordinator = OverlayCoordinator(contentView: NSView())
        coordinator.setCollapsedOnTop(false)
        #expect(coordinator.collapsedPanelLevel == IslandPanel.onBottomLevel)
        coordinator.setOnboardingActive(true)
        #expect(coordinator.collapsedPanelLevel == IslandPanel.onTopLevel)
        #expect(coordinator.collapsedPanelLevel.rawValue > NSWindow.Level.normal.rawValue)
        coordinator.setCollapsedOnTop(true)
        coordinator.setCollapsedOnTop(false)
        #expect(coordinator.collapsedPanelLevel == IslandPanel.onTopLevel)
        coordinator.setOnboardingActive(false)
        #expect(coordinator.collapsedPanelLevel == IslandPanel.onBottomLevel)
        coordinator.setOnboardingActive(true)
        coordinator.setCollapsedOnTop(true)
        coordinator.setOnboardingActive(false)
        #expect(coordinator.collapsedPanelLevel == IslandPanel.onTopLevel)
        #expect(!coordinator.isRunning)
        #expect(coordinator.layouts.isEmpty)
    }

    @Test @MainActor
    func compactNoticeMovesToItsOriginatingDisplayWithoutExpandingTheIsland() throws {
        let content = NSView()
        let coordinator = OverlayCoordinator(contentView: content)
        let screens = [
            ScreenSnapshot(displayID: 101, frame: CGRect(x: -100_000, y: -100_000, width: 1440, height: 900),
                           visibleFrame: CGRect(x: -100_000, y: -100_000, width: 1440, height: 875)),
            ScreenSnapshot(displayID: 102, frame: CGRect(x: -102_000, y: -101_000, width: 1920, height: 1080),
                           visibleFrame: CGRect(x: -102_000, y: -101_000, width: 1920, height: 1056)),
        ]
        coordinator.screenSnapshotProvider = { screens }
        coordinator.start()
        defer { coordinator.stop() }
        coordinator.selectActiveDisplay(at: CGPoint(x: screens[0].frame.midX, y: screens[0].frame.midY))
        coordinator.prewarmPanel()
        let panel = try #require(content.window)
        for screen in [screens[1], screens[0]] {
            coordinator.setTransientNoticePresented(true, at: CGPoint(x: screen.frame.midX, y: screen.frame.midY))
            #expect(panel.frame == ScreenLayoutEngine().layout(for: screen).expandedFrame)
            #expect(panel.isVisible)
            #expect(coordinator.activeDisplayID == screen.displayID)
            #expect(!coordinator.isVisible)
            #expect(!panel.isKeyWindow)
        }
        coordinator.setTransientNoticePresented(false)
        #expect(!coordinator.isVisible)
    }

    @Test @MainActor
    func compactNoticeCannotRevealAnIslandDuringLockOrScreenshot() throws {
        let content = NSView()
        let coordinator = OverlayCoordinator(contentView: content)
        let screen = ScreenSnapshot(displayID: 101, frame: CGRect(x: -100_000, y: -100_000, width: 1440, height: 900),
                                    visibleFrame: CGRect(x: -100_000, y: -100_000, width: 1440, height: 875))
        coordinator.screenSnapshotProvider = { [screen] }
        coordinator.start()
        defer { coordinator.stop() }
        coordinator.prewarmPanel()
        let panel = try #require(content.window)
        let point = CGPoint(x: screen.frame.midX, y: screen.frame.midY)
        coordinator.setScreenLocked(true)
        coordinator.setTransientNoticePresented(true, at: point)
        #expect(!panel.isVisible)
        coordinator.setTransientNoticePresented(false)
        coordinator.setScreenLocked(false)
        coordinator.setScreenshotActive(true)
        coordinator.setTransientNoticePresented(true, at: point)
        #expect(!panel.isVisible)
        #expect(!coordinator.isVisible)
    }

    @Test @MainActor
    func persistentContentRemainsOnEveryNonInteractiveDisplay() async {
        let coordinator = OverlayCoordinator(
            contentView: NSView(),
            collapseDelay: .zero,
            persistentContentViewProvider: { _ in NSView() },
            persistentPanelFrameProvider: { $0.collapsedFrame }
        )
        let firstScreen = ScreenSnapshot(
            displayID: 1,
            frame: CGRect(x: 0, y: 0, width: 1_440, height: 900),
            visibleFrame: CGRect(x: 0, y: 0, width: 1_440, height: 875)
        )
        let secondScreen = ScreenSnapshot(
            displayID: 2,
            frame: CGRect(x: 1_440, y: 0, width: 1_920, height: 1_080),
            visibleFrame: CGRect(x: 1_440, y: 0, width: 1_920, height: 1_056)
        )

        coordinator.updateScreens([firstScreen], repositionVisiblePanel: false)
        #expect(coordinator.persistentPanelDisplayIDs == [1])

        coordinator.updateScreens([
            firstScreen,
            secondScreen,
        ], repositionVisiblePanel: false)

        #expect(coordinator.persistentPanelDisplayIDs == [1, 2])

        coordinator.setPersistentContentVisible(false)
        #expect(coordinator.persistentPanelDisplayIDs.isEmpty)

        coordinator.setPersistentContentVisible(true)
        #expect(coordinator.persistentPanelDisplayIDs == [1, 2])

        coordinator.selectActiveDisplay(at: CGPoint(x: 720, y: 450))
        coordinator.setPinned(true)

        #expect(coordinator.persistentPanelDisplayIDs == [2])

        coordinator.setPinned(false)
        try? await Task.sleep(for: .milliseconds(20))

        #expect(coordinator.persistentPanelDisplayIDs == [1, 2])
        coordinator.stop()
    }

    @Test @MainActor
    func persistentPetRemainsAboveAppsWhenIslandIsSetToBottom() throws {
        let probe = PersistentPetPanelProbe()
        let coordinator = OverlayCoordinator(
            contentView: NSView(),
            persistentContentViewProvider: { probe.contentView(for: $0) },
            persistentPanelFrameProvider: { probe.frame(for: $0) }
        )
        defer { coordinator.stop() }

        coordinator.updateScreens([Self.builtInScreen], repositionVisiblePanel: false)
        coordinator.setCollapsedOnTop(false)

        let petPanel = try #require(probe.panel(for: Self.builtInID))
        #expect(petPanel.level == IslandPanel.onTopLevel)

        coordinator.refreshPersistentPanels()
        #expect(petPanel.level == IslandPanel.onTopLevel)

        coordinator.setCollapsedOnTop(true)
        #expect(petPanel.level == IslandPanel.onTopLevel)
    }

    @Test @MainActor
    func persistentPetRemainsMountedWhileExpandedIslandRecycles() throws {
        let probe = PersistentPetPanelProbe()
        let content = NSView()
        let coordinator = OverlayCoordinator(
            contentView: content,
            persistentContentViewProvider: { probe.contentView(for: $0) },
            persistentPanelFrameProvider: { $0.collapsedFrame }
        )
        defer { coordinator.stop() }

        coordinator.screenSnapshotProvider = { [Self.builtInScreen] }
        coordinator.updateScreens([Self.builtInScreen], repositionVisiblePanel: false)
        let point = CGPoint(x: Self.builtInScreen.frame.midX, y: Self.builtInScreen.frame.midY)
        coordinator.showExpanded(at: point)
        let petPanel = try #require(probe.panel(for: Self.builtInID))
        #expect(!petPanel.isVisible, "The active display must hide the independent pet while expanded")

        coordinator.collapseImmediately()

        #expect(petPanel.isVisible, "The pet must return while the island recycle animation is visible")
        #expect(coordinator.persistentPanelDisplayIDs == [Self.builtInID])
    }

    @Test @MainActor
    func collapsedIslandAtBottomKeepsExpandedCanvasForCenteredReveal() throws {
        let contentView = NSView()
        let coordinator = OverlayCoordinator(contentView: contentView, collapseDelay: .zero)
        defer { coordinator.stop() }

        coordinator.updateScreens([Self.builtInScreen], repositionVisiblePanel: false)
        coordinator.selectActiveDisplay(at: CGPoint(x: 720, y: 450))
        coordinator.setCollapsedOnTop(false)
        coordinator.setPinned(true)

        let panel = try #require(contentView.window as? IslandPanel)
        let engine = ScreenLayoutEngine()
        let layout = engine.layout(for: Self.builtInScreen)

        #expect(panel.frame == layout.expandedFrame)

        coordinator.setPinned(false)

        #expect(panel.frame == layout.expandedFrame)
        #expect(panel.ignoresMouseEvents == true)
        #expect(panel.level == IslandPanel.onBottomLevel)
    }

    @Test @MainActor
    func collapsedIslandSwitchesBetweenTopAndBottomWindowLevels() throws {
        let contentView = NSView()
        let coordinator = OverlayCoordinator(contentView: contentView, collapseDelay: .zero)
        defer { coordinator.stop() }

        coordinator.updateScreens([Self.builtInScreen], repositionVisiblePanel: false)
        coordinator.selectActiveDisplay(at: CGPoint(x: 720, y: 450))
        coordinator.setCollapsedOnTop(false)
        coordinator.setPinned(true)

        let panel = try #require(contentView.window as? IslandPanel)
        #expect(panel.level == IslandPanel.onTopLevel)

        coordinator.setPinned(false)
        #expect(panel.level == IslandPanel.onBottomLevel)
        #expect(panel.level.rawValue < NSWindow.Level.normal.rawValue)

        let engine = ScreenLayoutEngine()
        let layout = engine.layout(for: Self.builtInScreen)
        #expect(panel.frame == layout.expandedFrame)

        coordinator.setCollapsedOnTop(true)
        #expect(panel.level == IslandPanel.onTopLevel)
        #expect(panel.frame == layout.expandedFrame)

        coordinator.setCollapsedOnTop(false)
        #expect(panel.level == IslandPanel.onBottomLevel)
        #expect(panel.frame == layout.expandedFrame)
    }

    @Test @MainActor
    func immediateCollapseOverridesPinnedAndTransientInteractionWithoutWaiting() throws {
        let contentView = NSView()
        let coordinator = OverlayCoordinator(
            contentView: contentView,
            collapseDelay: .seconds(10)
        )
        defer { coordinator.stop() }

        coordinator.updateScreens([Self.builtInScreen], repositionVisiblePanel: false)
        coordinator.selectActiveDisplay(at: CGPoint(x: 720, y: 450))
        coordinator.setKeepsNativeGlassActive(true)
        coordinator.setPinned(true)
        coordinator.setTransientInteractionVisible(true)

        let panel = try #require(contentView.window as? IslandPanel)
        #expect(!panel.ignoresMouseEvents)
        #expect(panel.keepsNativeGlassActive)
        #expect(panel.isPinned)

        coordinator.collapseImmediately()

        #expect(panel.ignoresMouseEvents)
        #expect(!panel.keepsNativeGlassActive)
        #expect(!panel.canBecomeKey)
        #expect(!panel.isPinned)
    }

    @Test @MainActor
    func transientInteractionKeepsIslandExpandedUntilPopoverCloses() throws {
        let contentView = NSView()
        let coordinator = OverlayCoordinator(
            contentView: contentView,
            collapseDelay: .zero
        )
        defer { coordinator.stop() }

        coordinator.updateScreens([Self.builtInScreen], repositionVisiblePanel: false)
        coordinator.selectActiveDisplay(at: CGPoint(x: 720, y: 450))
        coordinator.setDragging(true)
        let panel = try #require(contentView.window as? IslandPanel)

        coordinator.setTransientInteractionVisible(true)
        coordinator.setDragging(false)
        #expect(!panel.ignoresMouseEvents)

        coordinator.setTransientInteractionVisible(false)
        #expect(panel.ignoresMouseEvents)
    }

    @Test @MainActor
    func hoverActivationCanBeSuspendedWhileClipboardAssistantUsesTrigger() throws {
        let coordinator = OverlayCoordinator(contentView: NSView())
        defer { coordinator.stop() }

        coordinator.start()
        coordinator.updateScreens([Self.builtInScreen], repositionVisiblePanel: false)
        let trigger = try #require(coordinator.layouts.first?.triggerFrame)

        coordinator.setHoverActivationSuspended(true)
        coordinator.handlePointer(at: CGPoint(x: trigger.midX, y: trigger.midY))
        #expect(!coordinator.isVisible)

        coordinator.setHoverActivationSuspended(false)
        coordinator.handlePointer(at: CGPoint(x: trigger.midX, y: trigger.midY))
        #expect(coordinator.isVisible)
    }

    @Test @MainActor
    func showExpandedRevealsIslandWhileClipboardAssistantOwnsTrigger() throws {
        let coordinator = OverlayCoordinator(contentView: NSView(), collapseDelay: .zero)
        defer { coordinator.stop() }

        coordinator.start()
        coordinator.updateScreens([Self.builtInScreen], repositionVisiblePanel: false)

        // The assistant toast suspends hover activation while it owns the notch; an action that
        // routes into an island module still has to bring the island up by itself.
        coordinator.setHoverActivationSuspended(true)
        coordinator.showExpanded(at: CGPoint(x: 720, y: 450))
        #expect(coordinator.isVisible)

        coordinator.setHoverActivationSuspended(false)
        #expect(coordinator.isVisible)
    }

    @Test @MainActor
    func screenLockHidesAndRestoresInteractiveAndPersistentIslands() throws {
        let probe = PersistentPetPanelProbe()
        let contentView = NSView()
        let coordinator = OverlayCoordinator(
            contentView: contentView,
            persistentContentViewProvider: { probe.contentView(for: $0) },
            persistentPanelFrameProvider: { $0.collapsedFrame }
        )
        defer { coordinator.stop() }

        coordinator.start()
        coordinator.updateScreens(
            [Self.builtInScreen, Self.externalWindowedScreen],
            repositionVisiblePanel: false
        )
        coordinator.selectActiveDisplay(at: CGPoint(x: 720, y: 450))
        coordinator.setPinned(true)
        let panel = try #require(contentView.window as? IslandPanel)
        let petPanel = try #require(probe.panel(for: Self.externalID))
        #expect(panel.isVisible)
        #expect(petPanel.isVisible)

        coordinator.setScreenLocked(true)
        #expect(!panel.isVisible)
        #expect(!petPanel.isVisible)
        #expect(coordinator.persistentPanelDisplayIDs.isEmpty)
        #expect(coordinator.isRunning)

        coordinator.showExpanded(at: CGPoint(x: 21_000, y: 540))
        coordinator.refreshPersistentPanels()
        #expect(!panel.isVisible)
        #expect(!petPanel.isVisible)
        #expect(coordinator.activeDisplayID == Self.builtInID)

        coordinator.setScreenLocked(false)
        #expect(panel.isVisible)
        #expect(petPanel.isVisible)
        #expect(coordinator.persistentPanelDisplayIDs == [Self.externalID])

        coordinator.setScreenLocked(true)
        coordinator.setPersistentContentVisible(false)
        coordinator.setScreenLocked(false)
        #expect(panel.isVisible)
        #expect(!petPanel.isVisible)
        #expect(coordinator.persistentPanelDisplayIDs.isEmpty)
    }

    @Test @MainActor
    func screenUnlockRestoresCollapsedIslandWithoutExpandingIt() throws {
        let contentView = NSView()
        let coordinator = OverlayCoordinator(contentView: contentView, collapseDelay: .zero)
        var visibilityEvents: [Bool] = []
        coordinator.onVisibilityChanged = { visibilityEvents.append($0) }
        defer { coordinator.stop() }

        coordinator.start()
        coordinator.updateScreens([Self.builtInScreen], repositionVisiblePanel: false)
        coordinator.showExpanded(at: CGPoint(x: 720, y: 450))
        coordinator.collapseImmediately()
        let panel = try #require(contentView.window as? IslandPanel)
        #expect(panel.isVisible)
        #expect(panel.ignoresMouseEvents)
        visibilityEvents.removeAll()

        coordinator.setScreenLocked(true)
        #expect(!panel.isVisible)
        #expect(visibilityEvents == [false])

        coordinator.setScreenLocked(false)
        #expect(panel.isVisible)
        #expect(panel.ignoresMouseEvents)
        #expect(visibilityEvents == [false])
    }

    @Test @MainActor
    func screenUnlockRestoresAnIslandTheUserLeftUnfolded() throws {
        let contentView = NSView()
        let coordinator = OverlayCoordinator(contentView: contentView, collapseDelay: .zero)
        var visibilityEvents: [Bool] = []
        coordinator.onVisibilityChanged = { visibilityEvents.append($0) }
        defer { coordinator.stop() }

        coordinator.start()
        coordinator.updateScreens([Self.builtInScreen], repositionVisiblePanel: false)
        coordinator.selectActiveDisplay(at: CGPoint(x: 720, y: 450))
        coordinator.setPinned(true)
        let panel = try #require(contentView.window as? IslandPanel)
        visibilityEvents.removeAll()

        coordinator.setScreenLocked(true)
        #expect(!panel.isVisible)

        coordinator.setScreenLocked(false)
        #expect(panel.isVisible)
        #expect(!panel.ignoresMouseEvents)
        #expect(visibilityEvents == [false, true])
    }

    @Test @MainActor
    func screenLockRejectsNewInteractivePresentationState() {
        let contentView = NSView()
        let coordinator = OverlayCoordinator(contentView: contentView, collapseDelay: .zero)
        var visibilityEvents: [Bool] = []
        var draggingEvents: [Bool] = []
        coordinator.onVisibilityChanged = { visibilityEvents.append($0) }
        coordinator.onDraggingChanged = { draggingEvents.append($0) }
        defer { coordinator.stop() }

        coordinator.start()
        coordinator.updateScreens(
            [Self.builtInScreen, Self.externalWindowedScreen],
            repositionVisiblePanel: false
        )
        let activeDisplayID = coordinator.activeDisplayID
        coordinator.setScreenLocked(true)

        coordinator.setPinned(true)
        coordinator.setDragging(true)
        coordinator.setTransientInteractionVisible(true)
        coordinator.setVoiceRecording(true, at: CGPoint(x: 21_000, y: 540))
        coordinator.showExpanded(at: CGPoint(x: 21_000, y: 540))

        #expect(!coordinator.isVisible)
        #expect(coordinator.activeDisplayID == activeDisplayID)
        #expect(!visibilityEvents.contains(true))
        #expect(draggingEvents.isEmpty)
        #expect(contentView.window?.isVisible != true)

        coordinator.setScreenLocked(false)
        #expect(!coordinator.isVisible)
        #expect(!visibilityEvents.contains(true))

        coordinator.setPinned(true)
        #expect(coordinator.isVisible)
        #expect(visibilityEvents.contains(true))

        coordinator.setDragging(true)
        #expect(draggingEvents == [true])
        coordinator.setDragging(false)
        #expect(draggingEvents == [true, false])
    }

    @Test @MainActor
    func screenshotFrozenPresentationHidesAndRestoresLiveIslandWindows() throws {
        let probe = PersistentPetPanelProbe()
        let contentView = NSView()
        let coordinator = OverlayCoordinator(
            contentView: contentView,
            persistentContentViewProvider: { probe.contentView(for: $0) },
            persistentPanelFrameProvider: { $0.collapsedFrame }
        )
        defer { coordinator.stop() }

        coordinator.updateScreens(
            [Self.builtInScreen, Self.externalWindowedScreen],
            repositionVisiblePanel: false
        )
        let petPanel = try #require(probe.panel(for: Self.externalID))
        coordinator.selectActiveDisplay(at: CGPoint(x: 720, y: 450))
        coordinator.setPinned(true)
        let panel = try #require(contentView.window as? IslandPanel)

        coordinator.setScreenshotActive(true)
        #expect(!panel.isVisible)
        #expect(!petPanel.isVisible)
        #expect(coordinator.persistentPanelDisplayIDs.isEmpty)

        coordinator.refreshPersistentPanels()
        coordinator.updateScreens(
            [Self.builtInScreen, Self.externalWindowedScreen],
            repositionVisiblePanel: true
        )
        #expect(!panel.isVisible)
        #expect(!petPanel.isVisible)

        coordinator.setScreenshotActive(false)
        #expect(panel.isVisible)
        #expect(petPanel.isVisible)
        #expect(panel.level == IslandPanel.onTopLevel)
        #expect(petPanel.level == IslandPanel.onTopLevel)
    }

    @Test @MainActor
    func screenshotCaptureKeepsTheCurrentIslandVisibleUntilTheFrozenFrameIsReady() throws {
        let contentView = NSView()
        let coordinator = OverlayCoordinator(contentView: contentView, collapseDelay: .zero)
        defer { coordinator.stop() }

        coordinator.start()
        coordinator.updateScreens([Self.builtInScreen], repositionVisiblePanel: false)
        let trigger = try #require(coordinator.layouts.first?.triggerFrame)
        coordinator.showExpanded(at: CGPoint(x: trigger.midX, y: trigger.midY))
        let panel = try #require(contentView.window as? IslandPanel)

        coordinator.setScreenshotCaptureInProgress(true)
        coordinator.handlePointer(at: CGPoint(
            x: Self.builtInScreen.frame.midX,
            y: Self.builtInScreen.frame.minY
        ))

        #expect(coordinator.isVisible)
        #expect(panel.level == IslandPanel.onTopLevel)
        coordinator.setScreenshotCaptureInProgress(false)
    }

    @Test @MainActor
    func selectingDisplayReportsWhetherItHasAPhysicalNotch() {
        let coordinator = OverlayCoordinator(contentView: NSView())
        coordinator.updateScreens([
            ScreenSnapshot(
                displayID: 1,
                frame: CGRect(x: 0, y: 0, width: 1_512, height: 982),
                visibleFrame: CGRect(x: 0, y: 0, width: 1_512, height: 950),
                safeAreaInsets: ScreenInsets(top: 32),
                auxiliaryTopLeftArea: CGRect(x: 0, y: 950, width: 716, height: 32),
                auxiliaryTopRightArea: CGRect(x: 796, y: 950, width: 716, height: 32)
            ),
            ScreenSnapshot(
                displayID: 2,
                frame: CGRect(x: 1_512, y: 0, width: 1_440, height: 900),
                visibleFrame: CGRect(x: 1_512, y: 0, width: 1_440, height: 875)
            ),
        ], repositionVisiblePanel: false)
        var reportedValues: [Bool] = []
        coordinator.onActiveDisplayHasPhysicalNotchChanged = { reportedValues.append($0) }

        coordinator.selectActiveDisplay(at: CGPoint(x: 756, y: 960))
        coordinator.selectActiveDisplay(at: CGPoint(x: 2_232, y: 450))

        #expect(reportedValues == [true, false])
    }

    @Test @MainActor
    func selectingScreenUnderMenuBarClickReplacesPreviousActiveDisplay() {
        let coordinator = OverlayCoordinator(contentView: NSView())
        coordinator.updateScreens([
            ScreenSnapshot(
                displayID: 1,
                frame: CGRect(x: 0, y: 0, width: 1_440, height: 900),
                visibleFrame: CGRect(x: 0, y: 0, width: 1_440, height: 875)
            ),
            ScreenSnapshot(
                displayID: 2,
                frame: CGRect(x: 1_440, y: 0, width: 1_920, height: 1_080),
                visibleFrame: CGRect(x: 1_440, y: 0, width: 1_920, height: 1_056)
            ),
        ], repositionVisiblePanel: false)

        coordinator.selectActiveDisplay(at: CGPoint(x: 720, y: 450))
        coordinator.selectActiveDisplay(at: CGPoint(x: 2_400, y: 540))

        #expect(coordinator.activeDisplayID == 2)
    }

    @Test @MainActor
    func petPanelStaysVisibleWhenItsDisplayEntersAnotherAppsFullScreenSpace() throws {
        let probe = PersistentPetPanelProbe()
        let coordinator = OverlayCoordinator(
            contentView: NSView(),
            collapseDelay: .zero,
            persistentContentViewProvider: { probe.contentView(for: $0) },
            persistentPanelFrameProvider: { probe.frame(for: $0) }
        )
        defer { coordinator.stop() }
        let engine = ScreenLayoutEngine()

        coordinator.updateScreens(
            [Self.builtInScreen, Self.externalWindowedScreen],
            repositionVisiblePanel: false
        )

        #expect(coordinator.persistentPanelDisplayIDs == [Self.builtInID, Self.externalID])
        let externalPanel = try #require(probe.panel(for: Self.externalID))
        #expect(externalPanel.isVisible)
        #expect(externalPanel.frame == engine.layout(for: Self.externalWindowedScreen).collapsedFrame)
        // A full-screen Space is owned by the other app, so the pet panel only reaches it when it
        // may join every Space and every application's full-screen window.
        #expect(externalPanel.collectionBehavior.contains(.canJoinAllSpaces))
        #expect(externalPanel.collectionBehavior.contains(.fullScreenAuxiliary))
        #expect(externalPanel.collectionBehavior.contains(.canJoinAllApplications))
        #expect(externalPanel.collectionBehavior.contains(.stationary))
        #expect(!externalPanel.collectionBehavior.contains(.transient))

        coordinator.updateScreens(
            [Self.builtInScreen, Self.externalFullScreenScreen],
            repositionVisiblePanel: false
        )

        #expect(coordinator.persistentPanelDisplayIDs == [Self.builtInID, Self.externalID])
        #expect(externalPanel.isVisible)
        #expect(
            externalPanel.frame == engine.layout(for: Self.externalFullScreenScreen).collapsedFrame
        )

        // Expanding the island on the built-in display must not drop the pet on the display that
        // is showing another app's full-screen Space.
        coordinator.selectActiveDisplay(at: CGPoint(x: 720, y: 450))
        coordinator.setPinned(true)

        #expect(coordinator.persistentPanelDisplayIDs == [Self.externalID])
        #expect(try #require(probe.panel(for: Self.externalID)).isVisible)
    }

    @Test @MainActor
    func switchingIntoAnotherAppsFullScreenSpaceReordersPetPanels() throws {
        let probe = PersistentPetPanelProbe()
        let coordinator = OverlayCoordinator(
            contentView: NSView(),
            collapseDelay: .zero,
            persistentContentViewProvider: { probe.contentView(for: $0) },
            persistentPanelFrameProvider: { probe.frame(for: $0) }
        )
        defer { coordinator.stop() }

        coordinator.start()
        coordinator.updateScreens(
            [Self.builtInScreen, Self.externalWindowedScreen],
            repositionVisiblePanel: false
        )
        let baseline = probe.frameRequestCount

        // Entering another app's full-screen Space emits no screen-parameter change, so the pet
        // panels are only re-ordered into the new Space if the active-Space notification is heard.
        NSWorkspace.shared.notificationCenter.post(
            name: NSWorkspace.activeSpaceDidChangeNotification,
            object: NSWorkspace.shared
        )

        #expect(probe.frameRequestCount > baseline)
    }

    @Test @MainActor
    func persistentPetPanelsAppearOnAllScreensWhenEnabled() throws {
        let probe = PersistentPetPanelProbe()
        let coordinator = OverlayCoordinator(
            contentView: NSView(),
            collapseDelay: .zero,
            persistentContentViewProvider: { probe.contentView(for: $0) },
            persistentPanelFrameProvider: { probe.frame(for: $0) }
        )
        defer { coordinator.stop() }

        // Initially disable persistent content
        coordinator.setPersistentContentVisible(false)
        coordinator.updateScreens(
            [Self.builtInScreen, Self.externalWindowedScreen],
            repositionVisiblePanel: false
        )

        #expect(coordinator.persistentPanelDisplayIDs.isEmpty)

        // Enable persistent content - should show on all screens
        coordinator.setPersistentContentVisible(true)

        #expect(coordinator.persistentPanelDisplayIDs == [Self.builtInID, Self.externalID])

        coordinator.setCollapsedOnTop(false)

        let builtInPanel = try #require(probe.panel(for: Self.builtInID))
        let externalPanel = try #require(probe.panel(for: Self.externalID))
        #expect(builtInPanel.isVisible)
        #expect(externalPanel.isVisible)
        #expect(builtInPanel.level == IslandPanel.onTopLevel)
        #expect(externalPanel.level == IslandPanel.onTopLevel)
    }

    /// The island belongs to the pointer: leaving it folds it on the same turn, with no delay for
    /// the fold animation to fight against.
    @Test @MainActor
    func pointerLeavingTheIslandFoldsItOnTheSameTurn() throws {
        let contentView = NSView()
        let coordinator = OverlayCoordinator(contentView: contentView)
        defer { coordinator.stop() }

        coordinator.start()
        coordinator.updateScreens([Self.externalWindowedScreen], repositionVisiblePanel: false)
        let layout = try #require(coordinator.layouts.first)
        coordinator.handlePointer(
            at: CGPoint(x: layout.triggerFrame.midX, y: layout.triggerFrame.midY)
        )

        let panel = try #require(contentView.window as? IslandPanel)
        #expect(coordinator.isVisible)
        #expect(!panel.ignoresMouseEvents)

        coordinator.handlePointer(at: Self.pointBesideIsland(layout))

        #expect(panel.ignoresMouseEvents)
    }

    /// A menu-bar reveal starts with the pointer parked on the status item, so the click's own
    /// mouse-up samples it outside the island. That sample must not fold what it just opened.
    @Test @MainActor
    func externalRevealHoldsUntilThePointerReachesTheIsland() throws {
        let contentView = NSView()
        let coordinator = OverlayCoordinator(contentView: contentView)
        defer { coordinator.stop() }

        coordinator.start()
        coordinator.updateScreens([Self.externalWindowedScreen], repositionVisiblePanel: false)
        let layout = try #require(coordinator.layouts.first)
        let statusItemPoint = Self.pointBesideIsland(layout)
        coordinator.showExpanded(at: statusItemPoint)

        let panel = try #require(contentView.window as? IslandPanel)
        #expect(!panel.ignoresMouseEvents)

        coordinator.handlePointer(at: statusItemPoint)
        #expect(!panel.ignoresMouseEvents)

        coordinator.handlePointer(
            at: CGPoint(x: layout.expandedFrame.midX, y: layout.expandedFrame.midY)
        )
        #expect(!panel.ignoresMouseEvents)

        // Once the pointer has been inside, the grace is spent and the next exit folds immediately.
        coordinator.handlePointer(at: statusItemPoint)
        #expect(panel.ignoresMouseEvents)
    }

    @Test @MainActor
    func externalRevealFoldsWhenThePointerNeverArrives() async throws {
        let contentView = NSView()
        let coordinator = OverlayCoordinator(
            contentView: contentView,
            pointerEntryGrace: .milliseconds(40)
        )
        defer { coordinator.stop() }

        coordinator.start()
        coordinator.updateScreens([Self.externalWindowedScreen], repositionVisiblePanel: false)
        let layout = try #require(coordinator.layouts.first)
        let statusItemPoint = Self.pointBesideIsland(layout)
        coordinator.showExpanded(at: statusItemPoint)

        let panel = try #require(contentView.window as? IslandPanel)
        coordinator.handlePointer(at: statusItemPoint)
        #expect(!panel.ignoresMouseEvents)

        // Polled rather than slept through: the fold rides a 40ms timer that a parallel suite can
        // push past any single fixed deadline.
        var attempts = 0
        while !panel.ignoresMouseEvents, attempts < 40 {
            attempts += 1
            try await Task.sleep(for: .milliseconds(25))
        }

        #expect(panel.ignoresMouseEvents)
    }

    /// A menu-bar-height point on the same screen that clears both the trigger and the expanded
    /// panel, standing in for a status item parked beside the island.
    private static func pointBesideIsland(_ layout: ScreenOverlayLayout) -> CGPoint {
        CGPoint(x: layout.expandedFrame.maxX + 60, y: layout.screenFrame.maxY - 8)
    }

    private static let builtInID: CGDirectDisplayID = 9_001
    private static let externalID: CGDirectDisplayID = 9_002

    private static let builtInScreen = ScreenSnapshot(
        displayID: builtInID,
        frame: CGRect(x: 0, y: 0, width: 1_440, height: 900),
        visibleFrame: CGRect(x: 0, y: 0, width: 1_440, height: 876)
    )

    /// Placed far outside any physical display so the panels created here cannot be mistaken for
    /// panels belonging to tests running in parallel.
    private static let externalWindowedScreen = ScreenSnapshot(
        displayID: externalID,
        frame: CGRect(x: 20_000, y: 0, width: 1_920, height: 1_080),
        visibleFrame: CGRect(x: 20_000, y: 0, width: 1_920, height: 1_056)
    )

    /// Another app going full screen on that display hands the menu bar strip back to the app, so
    /// the snapshot reports a visibleFrame that covers the whole screen.
    private static let externalFullScreenScreen = ScreenSnapshot(
        displayID: externalID,
        frame: externalWindowedScreen.frame,
        visibleFrame: externalWindowedScreen.frame
    )
}

@MainActor
private final class PersistentPetPanelProbe {
    private var contentViews: [CGDirectDisplayID: NSView] = [:]
    private(set) var frameRequestCount = 0

    func contentView(for layout: ScreenOverlayLayout) -> NSView? {
        if let existing = contentViews[layout.displayID] { return existing }
        let view = NSView(frame: CGRect(origin: .zero, size: layout.collapsedFrame.size))
        contentViews[layout.displayID] = view
        return view
    }

    func frame(for layout: ScreenOverlayLayout) -> CGRect {
        frameRequestCount += 1
        return layout.collapsedFrame
    }

    /// The coordinator keeps its persistent panels private; the injected content view is the only
    /// handle the test has on the panel that actually hosts the pet.
    func panel(for displayID: CGDirectDisplayID) -> IslandPanel? {
        contentViews[displayID]?.window as? IslandPanel
    }
}

extension OverlayCoordinatorTests {
    @Test @MainActor
    func pinningKeepsGlassWithoutEnablingKeyboardInput() async throws {
        let contentView = NSView()
        let coordinator = OverlayCoordinator(contentView: contentView, collapseDelay: .zero)
        defer { coordinator.stop() }

        coordinator.updateScreens([Self.builtInScreen], repositionVisiblePanel: false)
        coordinator.selectActiveDisplay(at: CGPoint(x: 720, y: 450))
        coordinator.setKeepsNativeGlassActive(true)
        coordinator.setDragging(true)

        let panel = try #require(contentView.window as? IslandPanel)
        coordinator.setPinned(true)

        try await Task.sleep(for: .milliseconds(10))

        #expect(panel.keepsNativeGlassActive)
        #expect(!panel.allowsKeyWindow)
        #expect(!panel.canBecomeKey)
        #expect(panel.isPinned)
    }

    @Test @MainActor
    func pinnedPanelKeepsKeyboardEligibilityWhenItsSizeChanges() throws {
        let contentView = NSView()
        let coordinator = OverlayCoordinator(contentView: contentView, collapseDelay: .zero)
        defer { coordinator.stop() }

        coordinator.updateScreens([Self.builtInScreen], repositionVisiblePanel: false)
        coordinator.selectActiveDisplay(at: CGPoint(x: 720, y: 450))
        coordinator.setKeepsNativeGlassActive(true)
        coordinator.setDragging(true)
        coordinator.setPinned(true)
        coordinator.setAllowsKeyWindow(true)

        let panel = try #require(contentView.window as? IslandPanel)
        coordinator.updateExpandedSize(CGSize(width: 900, height: 360))

        #expect(panel.keepsNativeGlassActive)
        #expect(panel.allowsKeyWindow)
        #expect(panel.canBecomeKey)
        #expect(panel.isPinned)
    }

    @Test @MainActor
    func reexpandingTextInputSurfaceRestoresKeyboardEligibility() throws {
        let contentView = NSView()
        let coordinator = OverlayCoordinator(contentView: contentView, collapseDelay: .zero)
        defer { coordinator.stop() }

        coordinator.updateScreens([Self.builtInScreen], repositionVisiblePanel: false)
        coordinator.selectActiveDisplay(at: CGPoint(x: 720, y: 450))
        coordinator.setDragging(true)

        let panel = try #require(contentView.window as? IslandPanel)
        coordinator.setAllowsKeyWindow(true)
        #expect(!panel.ignoresMouseEvents)
        #expect(panel.canBecomeKey)

        coordinator.setDragging(false)
        coordinator.setAllowsKeyWindow(false)
        #expect(panel.ignoresMouseEvents)
        #expect(!panel.canBecomeKey)

        coordinator.setDragging(true)
        coordinator.setAllowsKeyWindow(true)
        #expect(!panel.ignoresMouseEvents)
        #expect(panel.canBecomeKey)
    }

    @Test @MainActor
    func pinningExpandedGlassPanelNeverTakesFocus() async throws {
        let contentView = NSView()
        let coordinator = OverlayCoordinator(contentView: contentView, collapseDelay: .zero)
        defer { coordinator.stop() }

        coordinator.updateScreens([Self.builtInScreen], repositionVisiblePanel: false)
        coordinator.selectActiveDisplay(at: CGPoint(x: 720, y: 450))
        coordinator.setKeepsNativeGlassActive(true)
        coordinator.setDragging(true)

        let panel = try #require(contentView.window as? IslandPanel)
        try await Task.sleep(for: .milliseconds(10))
        #expect(panel.keepsNativeGlassActive)
        #expect(!panel.canBecomeKey)
        #expect(!panel.isPinned)

        coordinator.setPinned(true)
        #expect(panel.keepsNativeGlassActive)
        #expect(!panel.allowsKeyWindow)
        #expect(!panel.canBecomeKey)
        #expect(panel.isPinned)

        try await Task.sleep(for: .milliseconds(50))

        #expect(!panel.isKeyWindow)
    }

    @Test @MainActor
    func reexpandingVisiblePanelRestoresGlassBeforeItsFirstFrame() async throws {
        let contentView = NSView()
        let coordinator = OverlayCoordinator(contentView: contentView, collapseDelay: .zero)
        defer { coordinator.stop() }

        coordinator.updateScreens([Self.builtInScreen], repositionVisiblePanel: false)
        coordinator.selectActiveDisplay(at: CGPoint(x: 720, y: 450))
        coordinator.setKeepsNativeGlassActive(true)
        coordinator.setDragging(true)

        let panel = try #require(contentView.window as? IslandPanel)
        try await Task.sleep(for: .milliseconds(10))
        #expect(panel.keepsNativeGlassActive)

        coordinator.setDragging(false)
        #expect(!panel.keepsNativeGlassActive)

        coordinator.setDragging(true)
        #expect(panel.keepsNativeGlassActive)
    }

    @Test @MainActor
    func firstShowActivatesGlassAndReportsVisibilityOnce() async throws {
        let contentView = NSView()
        var visibilityEvents: [Bool] = []
        let coordinator = OverlayCoordinator(contentView: contentView, collapseDelay: .zero)
        coordinator.onVisibilityChanged = { visibilityEvents.append($0) }
        defer { coordinator.stop() }

        coordinator.updateScreens([Self.builtInScreen], repositionVisiblePanel: false)
        coordinator.selectActiveDisplay(at: CGPoint(x: 720, y: 450))
        coordinator.setKeepsNativeGlassActive(true)
        coordinator.setDragging(true)

        let panel = try #require(contentView.window as? IslandPanel)
        #expect(visibilityEvents == [true])
        #expect(panel.keepsNativeGlassActive == true)
        panel.orderOut(nil)

        try await Task.sleep(for: .milliseconds(10))
        #expect(panel.keepsNativeGlassActive == true)
    }

    @Test @MainActor
    func collapseTurnsOffNativeGlass() async throws {
        let contentView = NSView()
        let coordinator = OverlayCoordinator(contentView: contentView, collapseDelay: .zero)
        defer { coordinator.stop() }

        coordinator.updateScreens([Self.builtInScreen], repositionVisiblePanel: false)
        coordinator.selectActiveDisplay(at: CGPoint(x: 720, y: 450))
        coordinator.setKeepsNativeGlassActive(true)
        coordinator.setDragging(true)

        let panel = try #require(contentView.window as? IslandPanel)
        coordinator.setDragging(false)

        try await Task.sleep(for: .milliseconds(10))
        #expect(panel.keepsNativeGlassActive == false)
    }

    @Test @MainActor
    func stoppingClearsNativeGlassBeforeNextShow() async throws {
        let contentView = NSView()
        let coordinator = OverlayCoordinator(contentView: contentView, collapseDelay: .zero)
        defer { coordinator.stop() }

        coordinator.updateScreens([Self.builtInScreen], repositionVisiblePanel: false)
        coordinator.selectActiveDisplay(at: CGPoint(x: 720, y: 450))
        coordinator.setKeepsNativeGlassActive(true)
        coordinator.setDragging(true)

        let panel = try #require(contentView.window as? IslandPanel)
        panel.orderOut(nil)
        try await Task.sleep(for: .milliseconds(10))
        #expect(panel.keepsNativeGlassActive == true)

        coordinator.stop()
        #expect(panel.keepsNativeGlassActive == false)

        coordinator.updateScreens([Self.builtInScreen], repositionVisiblePanel: false)
        coordinator.selectActiveDisplay(at: CGPoint(x: 720, y: 450))
        coordinator.setDragging(true)

        #expect(panel.keepsNativeGlassActive == true)
        panel.orderOut(nil)
        try await Task.sleep(for: .milliseconds(10))
        #expect(panel.keepsNativeGlassActive == true)
    }

    @Test @MainActor
    func releaseKeyboardFocusKeepsPanelOrderedWithoutCallingOrderOutHandler() throws {
        let contentView = NSView()
        let coordinator = OverlayCoordinator(contentView: contentView, collapseDelay: .zero)
        defer { coordinator.stop() }

        coordinator.updateScreens([Self.builtInScreen], repositionVisiblePanel: false)
        coordinator.selectActiveDisplay(at: CGPoint(x: 720, y: 450))
        coordinator.setDragging(true)
        coordinator.setAllowsKeyWindow(true)

        let panel = try #require(contentView.window as? IslandPanel)
        var orderOutCount = 0
        panel.panelOrderOutHandler = { _ in orderOutCount += 1 }
        panel.makeKey()
        let wasKey = panel.isKeyWindow

        coordinator.releaseKeyboardFocus()

        #expect(orderOutCount == 0)
        #expect(panel.isVisible)
        if wasKey {
            #expect(!panel.allowsKeyWindow)
            #expect(!panel.isKeyWindow)
        }
    }
}
