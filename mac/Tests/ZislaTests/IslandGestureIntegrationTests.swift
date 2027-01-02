import AppKit
import CoreGraphics
import Foundation
import SwiftUI
import Testing
import ZislaCore
@testable import ZislaKit

@testable import Zisla

struct IslandGestureIntegrationTests {
    @Test(arguments: [false, true])
    func recognizerAndModuleNavigationAgreeWithoutDoubleFlippingRTL(isRightToLeft: Bool) throws {
        var settings = FeatureSettings.default
        settings.moduleOrder = [.dashboard, .shelf, .clipboard]
        settings.fileShelfEnabled = true
        settings.clipboardHistoryEnabled = true
        let order = IslandModule.enabledOrder(settings)
        #expect(order.prefix(3) == [.dashboard, .shelf, .clipboard])
        let last = try #require(order.last)

        var recognizer = IslandGestureRecognizer()
        let navigation = IslandModuleNavigation()

        // In LTR, swiping fingers left (-deltaX) advances to the next logical module.
        // In RTL, swiping fingers right (+deltaX) advances to the next logical module.
        let forwardDeltaX: CGFloat = isRightToLeft ? 40 : -40
        let forwardResult = recognizer.consume(
            deltaX: forwardDeltaX,
            deltaY: 0,
            phase: .began,
            isMomentum: false,
            isRightToLeft: isRightToLeft,
            timestamp: 1.0
        )
        let forwardGesture = try #require(forwardResult)
        #expect(forwardGesture == .next)
        _ = recognizer.consume(deltaX: 0, deltaY: 0, phase: .ended, isMomentum: false, timestamp: 1.02)
        // Because the recognizer already mapped RTL, navigation receives isRightToLeft: false.
        let forwardTarget = navigation.adjacentTarget(
            in: .next,
            selectedModule: .dashboard,
            settings: settings,
            isRightToLeft: false
        )
        #expect(forwardTarget == .shelf)

        let backwardResult = recognizer.consume(
            deltaX: -forwardDeltaX,
            deltaY: 0,
            phase: .began,
            isMomentum: false,
            isRightToLeft: isRightToLeft,
            timestamp: 1.5
        )
        let backwardGesture = try #require(backwardResult)
        #expect(backwardGesture == .previous)
        let wrappedTarget = navigation.adjacentTarget(
            in: .previous,
            selectedModule: .dashboard,
            settings: settings,
            isRightToLeft: false
        )
        #expect(wrappedTarget == last)
    }

    @Test @MainActor
    func gestureMonitorAttachesDetachesAndMapsPhases() {
        #expect(IslandGestureMonitor.scrollPhase(from: .began) == .began)
        #expect(IslandGestureMonitor.scrollPhase(from: .changed) == .changed)
        #expect(IslandGestureMonitor.scrollPhase(from: .ended) == .ended)
        #expect(IslandGestureMonitor.scrollPhase(from: .cancelled) == .cancelled)
        #expect(IslandGestureMonitor.scrollPhase(from: .mayBegin) == .none)
        #expect(IslandGestureMonitor.scrollPhase(from: .stationary) == .none)
        #expect(IslandGestureMonitor.scrollPhase(from: []) == .none)

        let monitor = IslandGestureMonitor(
            settingsProvider: { .default },
            isRightToLeftProvider: { false },
            canHandleGesture: { true },
            expandedWindowProvider: { nil },
            expandedHeaderHeightProvider: { 129 },
            isExpandedProvider: { false },
            compactWindowProvider: { _ in false },
            collapsedContextProvider: { _ in nil },
            onAction: { _, _ in }
        )
        #expect(!monitor.isRunning)
        monitor.setEnabled(true)
        #expect(monitor.isRunning)
        monitor.setEnabled(false)
        #expect(!monitor.isRunning)
    }

    @Test
    func expandedHitContextSeparatesHeaderFromBodyAndPreservesGuards() {
        let headerContext = IslandGestureHitContext.expandedContext(
            locationInWindow: CGPoint(x: 200, y: 310),
            contentSize: CGSize(width: 776, height: 344),
            headerHeight: 129,
            canScrollVertically: false,
            canScrollHorizontally: false,
            isInteractiveControl: false,
            pointerLocation: CGPoint(x: 500, y: 800)
        )
        #expect(headerContext.target.zone == .expandedHeader)

        let bodyContext = IslandGestureHitContext.expandedContext(
            locationInWindow: CGPoint(x: 200, y: 120),
            contentSize: CGSize(width: 776, height: 344),
            headerHeight: 129,
            canScrollVertically: true,
            canScrollHorizontally: false,
            isInteractiveControl: false,
            pointerLocation: CGPoint(x: 500, y: 610)
        )
        #expect(bodyContext.target.zone == .expandedBody)
        #expect(bodyContext.target.canScrollVertically)
        #expect(IslandGestureRouter.resolve(direction: .up, target: bodyContext.target, settings: .default) == nil)

        let controlContext = IslandGestureHitContext.expandedContext(
            locationInWindow: CGPoint(x: 200, y: 310),
            contentSize: CGSize(width: 776, height: 344),
            headerHeight: 129,
            canScrollVertically: false,
            canScrollHorizontally: false,
            isInteractiveControl: true,
            pointerLocation: CGPoint(x: 500, y: 800)
        )
        #expect(IslandGestureRouter.resolve(direction: .up, target: headerContext.target, settings: .default) == nil)
        #expect(IslandGestureRouter.resolve(direction: .next, target: headerContext.target, settings: .default) == .switchModule(.next))
        #expect(IslandGestureRouter.resolve(direction: .up, target: controlContext.target, settings: .default) == nil)
        #expect(IslandGestureRouter.resolve(direction: .next, target: controlContext.target, settings: .default) == nil)
    }

    @Test
    func collapsedTransientMessageFrameExpandsOnlyForNotchAndCameraPillLayouts() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let extra = VoiceRecordingIslandGeometry.transcriptRowHeight
        let expectedWidth = ScreenLayoutConfiguration.quickActionRowWidth

        let customTop = ScreenOverlayLayout(
            displayID: 1,
            screenFrame: screen,
            topBarHeight: 34,
            topology: .simulated(frame: CGRect(x: 600, y: 866, width: 240, height: 34)),
            triggerFrame: .zero,
            transferDragTriggerFrame: .zero,
            expandedFrame: CGRect(x: 332, y: 556, width: 776, height: 344),
            style: .pill,
            edge: .top,
            physicalOcclusionFrame: nil,
            placementMode: .custom
        )
        let customTopRect = IslandGestureHitContext.collapsedTransientMessageFrame(for: customTop)
        #expect(customTopRect == customTop.collapsedFrame)
        #expect(!customTopRect.contains(CGPoint(x: 500, y: 880)))

        let customVertical = ScreenOverlayLayout(
            displayID: 1,
            screenFrame: screen,
            topBarHeight: 25,
            topology: .simulated(frame: CGRect(x: 8, y: 400, width: 24, height: 120)),
            triggerFrame: .zero,
            transferDragTriggerFrame: .zero,
            expandedFrame: .zero,
            style: .pill,
            edge: .left,
            physicalOcclusionFrame: nil,
            placementMode: .custom
        )
        #expect(IslandGestureHitContext.collapsedTransientMessageFrame(for: customVertical) == customVertical.collapsedFrame)

        let notchTop = ScreenOverlayLayout(
            displayID: 1,
            screenFrame: screen,
            topBarHeight: 34,
            topology: .physicalNotch(frame: CGRect(x: 620, y: 866, width: 200, height: 34)),
            triggerFrame: .zero,
            transferDragTriggerFrame: .zero,
            expandedFrame: CGRect(x: 332, y: 556, width: 776, height: 344),
            style: .notch,
            edge: .top
        )
        let notchTopRect = IslandGestureHitContext.collapsedTransientMessageFrame(for: notchTop)
        #expect(notchTopRect.width == expectedWidth)
        #expect(notchTopRect.midX == notchTop.collapsedFrame.midX)
        #expect(notchTopRect.minY == notchTop.collapsedFrame.minY - extra)
        #expect(notchTopRect.maxY == notchTop.collapsedFrame.maxY)

        let cameraPillTop = ScreenOverlayLayout(
            displayID: 1,
            screenFrame: screen,
            topBarHeight: 34,
            topology: .simulated(frame: CGRect(x: 600, y: 866, width: 240, height: 34)),
            triggerFrame: .zero,
            transferDragTriggerFrame: .zero,
            expandedFrame: CGRect(x: 332, y: 556, width: 776, height: 344),
            style: .pill,
            edge: .top,
            physicalOcclusionFrame: nil,
            placementMode: .camera
        )
        let cameraTopRect = IslandGestureHitContext.collapsedTransientMessageFrame(for: cameraPillTop)
        #expect(cameraTopRect.width == expectedWidth)
        #expect(cameraTopRect.midX == cameraPillTop.collapsedFrame.midX)
        #expect(cameraTopRect.minY == cameraPillTop.collapsedFrame.minY - extra)
        #expect(cameraTopRect.maxY == cameraPillTop.collapsedFrame.maxY)
    }

    @Test
    func collapsedTransientMessageContextTargetsOnlyActiveDisplayLayout() {
        let layoutA = ScreenOverlayLayout(
            displayID: 1,
            screenFrame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            topBarHeight: 34,
            topology: .physicalNotch(frame: CGRect(x: 620, y: 866, width: 200, height: 34)),
            triggerFrame: .zero,
            transferDragTriggerFrame: .zero,
            expandedFrame: CGRect(x: 332, y: 556, width: 776, height: 344),
            style: .notch,
            edge: .top
        )
        let displayBPoint = CGPoint(x: 2160, y: 856)
        let displayAPoint = CGPoint(x: 720, y: 856)

        #expect(IslandGestureHitContext.collapsedTransientMessageContext(
            at: displayBPoint,
            activeLayout: layoutA,
            hasTransientMessage: true,
            isIslandVisible: false
        ) == nil)

        let activeHit = IslandGestureHitContext.collapsedTransientMessageContext(
            at: displayAPoint,
            activeLayout: layoutA,
            hasTransientMessage: true,
            isIslandVisible: false
        )
        #expect(activeHit?.target.hasDismissibleNotice == true)
        #expect(activeHit?.dismissesAppTransientMessage == true)
        #expect(IslandGestureHitContext.collapsedTransientMessageContext(
            at: displayAPoint,
            activeLayout: nil,
            hasTransientMessage: true,
            isIslandVisible: false
        ) == nil)
        #expect(IslandGestureHitContext.collapsedTransientMessageContext(
            at: displayAPoint,
            activeLayout: layoutA,
            hasTransientMessage: false,
            isIslandVisible: false
        ) == nil)
        #expect(IslandGestureHitContext.collapsedTransientMessageContext(
            at: displayAPoint,
            activeLayout: layoutA,
            hasTransientMessage: true,
            isIslandVisible: true
        ) == nil)
    }

    @Test @MainActor
    func handleLocalFallsBackToCollapsedContextForNilAndUnrelatedWindowAndRespectsExpandedState() throws {
        let unrelatedWindow = NSWindow(
            contentRect: CGRect(x: 100, y: 100, width: 400, height: 300),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        unrelatedWindow.orderBack(nil)
        defer { unrelatedWindow.orderOut(nil) }

        var isExpanded = false
        var pointer = CGPoint(x: 700, y: 880)
        let noticeFrame = CGRect(x: 600, y: 860, width: 200, height: 40)
        var actions: [(IslandGestureAction, IslandGestureHitContext)] = []

        let monitor = IslandGestureMonitor(
            settingsProvider: { .default },
            isRightToLeftProvider: { false },
            canHandleGesture: { true },
            expandedWindowProvider: { nil },
            expandedHeaderHeightProvider: { 129 },
            isExpandedProvider: { isExpanded },
            compactWindowProvider: { _ in false },
            collapsedContextProvider: { point in
                guard noticeFrame.contains(point) else { return nil }
                return IslandGestureHitContext(
                    target: IslandGestureTarget(zone: .collapsed, hasDismissibleNotice: true),
                    dismissalIDs: [],
                    dismissesAppTransientMessage: false,
                    dismissesSystemAVHUD: true,
                    pointerLocation: point
                )
            },
            onAction: { action, context in
                actions.append((action, context))
            }
        )
        monitor.mouseLocationProvider = { pointer }

        // .changed without .began with window == nil still hits collapsed notice and consumes the event.
        monitor.eventWindowProvider = { _ in nil }
        let nilWindowSwipe = try makeScrollEvent(deltaX: -40, deltaY: 0, phase: .changed, timestamp: 1.0)
        #expect(monitor.handleLocal(nilWindowSwipe))
        let firstAction = try #require(actions.first)
        #expect(actions.count == 1)
        #expect(firstAction.0 == .dismissNotice)
        #expect(firstAction.1.dismissesSystemAVHUD)
        #expect(monitor.handleLocal(try makeScrollEvent(deltaX: 0, deltaY: 0, phase: .ended, timestamp: 1.05)) == false)

        // When window is an unrelated Zisla window (e.g. Settings), handleLocal still falls back.
        monitor.eventWindowProvider = { _ in unrelatedWindow }
        let otherWindowSwipe = try makeScrollEvent(deltaX: -40, deltaY: 0, phase: .changed, timestamp: 2.0)
        #expect(monitor.handleLocal(otherWindowSwipe))
        #expect(actions.count == 2)
        if actions.count == 2 {
            #expect(actions[1].0 == .dismissNotice)
        }
        _ = monitor.handleLocal(try makeScrollEvent(deltaX: 0, deltaY: 0, phase: .ended, timestamp: 2.05))

        // Pointer outside collapsed notice does not trigger or consume.
        pointer = CGPoint(x: 200, y: 200)
        #expect(!monitor.handleLocal(try makeScrollEvent(deltaX: -40, deltaY: 0, phase: .changed, timestamp: 3.0)))
        #expect(actions.count == 2)
        _ = monitor.handleLocal(try makeScrollEvent(deltaX: 0, deltaY: 0, phase: .ended, timestamp: 3.05))

        // While expanded, unrelated windows never fall back to collapsed context.
        pointer = CGPoint(x: 700, y: 880)
        isExpanded = true
        #expect(!monitor.handleLocal(try makeScrollEvent(deltaX: -40, deltaY: 0, phase: .changed, timestamp: 4.0)))
        #expect(actions.count == 2)
    }

    @Test(arguments: [false, true], [NSEvent.Phase.ended, .cancelled]) @MainActor
    func phaseEndResetsRecognizerEvenWhenExpanded(isGlobal: Bool, endPhase: NSEvent.Phase) throws {
        var isExpanded = false
        let noticeFrame = CGRect(x: 600, y: 860, width: 200, height: 40)
        var actions: [IslandGestureAction] = []

        let monitor = IslandGestureMonitor(
            settingsProvider: { .default },
            isRightToLeftProvider: { false },
            canHandleGesture: { true },
            expandedWindowProvider: { nil },
            expandedHeaderHeightProvider: { 129 },
            isExpandedProvider: { isExpanded },
            compactWindowProvider: { _ in false },
            collapsedContextProvider: { point in
                guard noticeFrame.contains(point) else { return nil }
                return IslandGestureHitContext(
                    target: IslandGestureTarget(zone: .collapsed, hasDismissibleNotice: true),
                    dismissalIDs: [],
                    dismissesAppTransientMessage: false,
                    dismissesSystemAVHUD: true,
                    pointerLocation: point
                )
            },
            onAction: { action, _ in
                actions.append(action)
            }
        )
        monitor.mouseLocationProvider = { CGPoint(x: 700, y: 880) }
        monitor.eventWindowProvider = { _ in nil }

        func deliver(_ event: NSEvent) -> Bool {
            if isGlobal {
                monitor.handleGlobal(event)
                return false
            }
            return monitor.handleLocal(event)
        }

        // Trigger while collapsed, end while expanded, then confirm the next collapsed swipe triggers.
        let firstSwipe = try makeScrollEvent(deltaX: -40, deltaY: 0, phase: .began, timestamp: 1.0)
        #expect(deliver(firstSwipe) == !isGlobal)
        #expect(actions == [.dismissNotice])

        isExpanded = true
        let firstEnd = try makeScrollEvent(deltaX: 0, deltaY: 0, phase: endPhase, timestamp: 1.05)
        #expect(deliver(firstEnd) == false)

        isExpanded = false
        let nextSwipe = try makeScrollEvent(deltaX: -40, deltaY: 0, phase: .changed, timestamp: 1.5)
        #expect(deliver(nextSwipe) == !isGlobal)
        #expect(actions == [.dismissNotice, .dismissNotice])

        let resetEnd = try makeScrollEvent(deltaX: 0, deltaY: 0, phase: endPhase, timestamp: 1.55)
        #expect(deliver(resetEnd) == false)

        // Accumulate sub-threshold delta while collapsed, end while expanded, then confirm a small
        // delta in the next gesture does not combine with stale state to cross the threshold.
        let countBeforePartial = actions.count
        let partialSwipe = try makeScrollEvent(deltaX: -20, deltaY: 0, phase: .began, timestamp: 2.0)
        #expect(deliver(partialSwipe) == false)
        #expect(actions.count == countBeforePartial)

        isExpanded = true
        let partialEnd = try makeScrollEvent(deltaX: 0, deltaY: 0, phase: endPhase, timestamp: 2.05)
        #expect(deliver(partialEnd) == false)

        isExpanded = false
        let subThreshold = try makeScrollEvent(deltaX: -14, deltaY: 0, phase: .changed, timestamp: 2.5)
        #expect(deliver(subThreshold) == false)
        #expect(actions.count == countBeforePartial)
    }

    @Test @MainActor
    func momentumDiscreteAndPhaseEndEventsSkipHitTestProviders() throws {
        let expandedWindow = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: 400, height: 200),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        expandedWindow.isReleasedWhenClosed = false
        expandedWindow.orderBack(nil)
        defer { expandedWindow.close() }

        var isExpanded = false
        var collapsedContextCalls = 0
        var expandedHeaderHeightCalls = 0
        let monitor = IslandGestureMonitor(
            settingsProvider: { .default },
            isRightToLeftProvider: { false },
            canHandleGesture: { true },
            expandedWindowProvider: { expandedWindow },
            expandedHeaderHeightProvider: {
                expandedHeaderHeightCalls += 1
                return 129
            },
            isExpandedProvider: { isExpanded },
            compactWindowProvider: { _ in false },
            collapsedContextProvider: { point in
                collapsedContextCalls += 1
                return IslandGestureHitContext(
                    target: IslandGestureTarget(zone: .collapsed, hasDismissibleNotice: true),
                    dismissalIDs: [],
                    dismissesAppTransientMessage: false,
                    pointerLocation: point
                )
            },
            onAction: { _, _ in }
        )
        monitor.mouseLocationProvider = { CGPoint(x: 700, y: 880) }

        let mainMaxY = NSScreen.screens.first?.frame.maxY ?? 900
        let hitLocation = CGPoint(x: 100, y: mainMaxY - 100)
        // Use .changed with momentumPhase == .changed so the momentum guard is verified independently.
        let momentumEvents = [
            try makeScrollEvent(deltaX: -40, deltaY: 0, phase: [], momentumPhase: .changed, timestamp: 1.0, location: hitLocation),
            try makeScrollEvent(deltaX: -40, deltaY: 0, phase: .changed, momentumPhase: .changed, timestamp: 1.1, location: hitLocation),
        ]
        let discreteEvent = try makeScrollEvent(deltaX: -40, deltaY: 0, phase: [], isContinuous: false, timestamp: 2.0, location: hitLocation)
        let endedEvent = try makeScrollEvent(deltaX: 0, deltaY: 0, phase: .ended, timestamp: 3.0, location: hitLocation)
        let events = momentumEvents + [discreteEvent, endedEvent]

        // Ensure synthesized location lands inside expandedWindow so removing a fast-path triggers expandedHeaderHeightProvider.
        let contentView = try #require(expandedWindow.contentView)
        #expect(contentView.bounds.contains(contentView.convert(endedEvent.locationInWindow, from: nil)))

        isExpanded = false
        monitor.eventWindowProvider = { _ in nil }
        for event in events {
            #expect(!monitor.handleLocal(event))
            monitor.handleGlobal(event)
        }
        #expect(collapsedContextCalls == 0)
        #expect(expandedHeaderHeightCalls == 0)

        isExpanded = true
        monitor.eventWindowProvider = { _ in expandedWindow }
        for event in events {
            #expect(!monitor.handleLocal(event))
            monitor.handleGlobal(event)
        }
        #expect(collapsedContextCalls == 0)
        #expect(expandedHeaderHeightCalls == 0)
    }

    @Test @MainActor
    func compactGestureTargetReturnsNilForBubbleGapAndRetractedBubbleDuringSettleWindow() async throws {
        let suiteName = "IslandGestureIntegrationTests.BubbleBounds.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let queue = SideNoticeQueue()
        let sweep = AIResultSweepController()
        let media = NowPlayingService(loadLyrics: { _, _, _ in .init(lyrics: nil, artistName: nil) })
        let downloads = BrowserDownloadMonitor(directories: [], eventPaths: [])
        let settings = FeatureSettingsStore(defaults: defaults)
        settings.settings.islandLayoutStyle = .notch
        settings.settings.sideNoticesEnabled = true
        settings.settings.collapsedIslandBubblesEnabled = true

        let now = Date(timeIntervalSince1970: 1_000)
        media.publishSnapshot(NowPlayingSnapshot(
            title: "Song",
            artist: "Artist",
            album: nil,
            artworkData: nil,
            duration: 60,
            elapsedTime: 10,
            timestamp: now,
            isPlaying: true,
            supportsControls: true
        ))

        let snapshot = ScreenSnapshot(
            displayID: 7,
            frame: CGRect(x: 20_000, y: 0, width: 1512, height: 982),
            visibleFrame: CGRect(x: 20_000, y: 0, width: 1512, height: 950),
            safeAreaInsets: ScreenInsets(top: 32),
            auxiliaryTopLeftArea: CGRect(x: 20_000, y: 950, width: 716, height: 32),
            auxiliaryTopRightArea: CGRect(x: 20_796, y: 950, width: 716, height: 32)
        )

        var pendingResize: CheckedContinuation<Void, Never>?
        var recordedDelays: [Duration] = []
        let presenter = SideNoticePresenter(
            queue: queue,
            resultSweep: sweep,
            media: media,
            pomodoro: PomodoroService(notificationRequestHandler: { _ in }, defaults: defaults),
            browserDownloads: downloads,
            settingsStore: settings,
            languageStore: AppLanguageStore(defaults: defaults),
            displayIDs: [snapshot.displayID],
            isScreenLocked: true,
            now: { now },
            reduceMotion: { false },
            waitForCompactResize: { delay in
                recordedDelays.append(delay)
                await withCheckedContinuation { continuation in
                    pendingResize = continuation
                }
            },
            screenSnapshotProvider: { [snapshot] }
        )
        presenter.isCompactPanelOccluded = { _, _ in false }
        defer {
            pendingResize?.resume()
            pendingResize = nil
            presenter.stop()
            queue.removeAll()
            sweep.cancel()
            media.stop()
            downloads.stop()
            settings.flushPendingChanges()
            defaults.removePersistentDomain(forName: suiteName)
        }

        let mediaNotice = IslandNotice(id: "media-active-1", title: "Song", side: .left, createdAt: now)
        let bubbleNotice = IslandNotice(id: "ordinary-bubble-1", title: "Alert", side: .right, createdAt: now)
        queue.enqueue(mediaNotice, expiresAfter: nil)
        queue.enqueue(bubbleNotice, expiresAfter: nil)
        presenter.setScreenLocked(false)

        let host = try #require(NSApp.windows.compactMap {
            $0.contentView as? NSHostingView<AppLanguageEnvironment<CompactStatusBarView>>
        }.first { $0.rootView.content.settingsStore === settings })
        let state = host.rootView.content.displayState
        let mainFrame = try #require(state.compactLayout?.frame)
        let activeBubble = try #require(state.bubbles.first { $0.id == bubbleNotice.id })
        #expect(activeBubble.side == .right)

        let mainCenter = CGPoint(x: mainFrame.midX, y: mainFrame.midY)
        let gapPoint = CGPoint(x: mainFrame.maxX + CollapsedIslandBubbles.gap / 2, y: mainFrame.midY)
        let bubbleCenter = CGPoint(
            x: mainFrame.maxX + CollapsedIslandBubbles.gap + activeBubble.width / 2,
            y: mainFrame.midY
        )

        let mainHit = try #require(presenter.compactGestureTarget(at: mainCenter))
        #expect(mainHit.target.hasMediaControls)
        #expect(mainHit.dismissalIDs.isEmpty)

        let bubbleHit = try #require(presenter.compactGestureTarget(at: bubbleCenter))
        #expect(bubbleHit.dismissalIDs == [bubbleNotice.id])

        #expect(presenter.compactGestureTarget(at: gapPoint) == nil)

        // Dismiss the bubble and drive the panel update so the 440ms settle window stays open.
        presenter.dismissNotices(ids: [bubbleNotice.id])
        presenter.setStatusIcons([])
        #expect(state.bubbles.isEmpty)
        #expect(state.recyclingBubbles.map(\.id) == [bubbleNotice.id])
        let occupiedDuringSettle = try #require(presenter.occupiedCompactFrame(on: snapshot.displayID))
        #expect(occupiedDuringSettle.contains(bubbleCenter))

        await Task.yield()
        #expect(recordedDelays == [ZislaMotion.islandBubbleSettleDelay])

        #expect(presenter.compactGestureTarget(at: bubbleCenter) == nil)
        #expect(presenter.compactGestureTarget(at: gapPoint) == nil)
        let settledMainHit = try #require(presenter.compactGestureTarget(at: mainCenter))
        #expect(settledMainHit.target.hasMediaControls)

        pendingResize?.resume()
        pendingResize = nil
    }

    @Test @MainActor
    func systemAVHUDPresenterVisibleFrameTracksVisibility() throws {
        let suiteName = "IslandGestureIntegrationTests.HUD.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let presenter = SystemAVHUDPresenter()
        defer { presenter.hide() }
        #expect(presenter.visibleFrame == nil)

        let layout = ScreenOverlayLayout(
            displayID: 1,
            screenFrame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            topBarHeight: 34,
            topology: .simulated(frame: CGRect(x: 600, y: 866, width: 240, height: 34)),
            triggerFrame: .zero,
            transferDragTriggerFrame: .zero,
            expandedFrame: CGRect(x: 332, y: 556, width: 776, height: 344),
            style: .pill,
            edge: .top,
            physicalOcclusionFrame: nil,
            placementMode: .custom
        )
        let hud = SystemAVHUD(value: .outputVolume(0.5, muted: false), style: .collapsed, displayID: 1, createdAt: .now)
        presenter.show(hud, layout: layout, settings: .default, languageStore: AppLanguageStore(defaults: defaults))
        let visibleFrame = try #require(presenter.visibleFrame)
        #expect(visibleFrame.contains(CGPoint(x: visibleFrame.midX, y: visibleFrame.midY)))

        presenter.hide()
        #expect(presenter.visibleFrame == nil)
    }

    @Test @MainActor
    func gestureDismissalIDsCoversAllTransientAndPairedNoticeTypesAndPreservesPrivacyIndicator() throws {
        let now = Date(timeIntervalSince1970: 1_000)

        let ordinary = IslandNotice(id: "toast-1", title: "Saved", side: .left, createdAt: now)
        let ordinaryPresentation = try #require(SideNoticeLayoutEngine.transientCompactPresentation(for: [ordinary]))
        #expect(SideNoticePresenter.gestureDismissalIDs(for: ordinaryPresentation, in: [ordinary]) == ["toast-1"])

        let msgLeft = IslandNotice(id: "msg-1-left", title: "Alice", side: .left, createdAt: now, style: .message)
        let msgRight = IslandNotice(id: "msg-1-right", title: "Hi", side: .right, createdAt: now, style: .message)
        let msgPresentation = try #require(SideNoticeLayoutEngine.transientCompactPresentation(for: [msgLeft, msgRight]))
        #expect(Set(SideNoticePresenter.gestureDismissalIDs(for: msgPresentation, in: [msgLeft, msgRight]))
            == ["msg-1-left", "msg-1-right"])

        let headphone = IslandNotice(id: "headphone-connection-1", title: "AirPods", side: .right, createdAt: now, style: .headphone)
        let headphonePresentation = try #require(SideNoticeLayoutEngine.transientCompactPresentation(for: [headphone]))
        #expect(SideNoticePresenter.gestureDismissalIDs(for: headphonePresentation, in: [headphone]) == ["headphone-connection-1"])

        let focus = IslandNotice(id: "focus-transition", title: "Do Not Disturb", side: .left, createdAt: now)
        let focusPresentation = try #require(SideNoticeLayoutEngine.transientCompactPresentation(for: [focus]))
        #expect(SideNoticePresenter.gestureDismissalIDs(for: focusPresentation, in: [focus]) == ["focus-transition"])

        for batteryID in [LowBatteryNoticeController.noticeID, "\(LowBatteryNoticeController.noticeID):bt-device"] {
            let battery = IslandNotice(id: batteryID, title: "Low Battery", side: .left, createdAt: now)
            let batteryPresentation = try #require(SideNoticeLayoutEngine.transientCompactPresentation(for: [battery]))
            #expect(SideNoticePresenter.gestureDismissalIDs(for: batteryPresentation, in: [battery]) == [batteryID])
        }

        let mailA1 = IslandNotice(id: "mail-notification-a-left", title: "A", side: .left, createdAt: now)
        let mailA2 = IslandNotice(id: "mail-notification-a-right", title: "1", side: .right, createdAt: now)
        let mailB1 = IslandNotice(id: "mail-notification-b-left", title: "B", side: .left, createdAt: now.addingTimeInterval(-10))
        let mailPresentation = CompactPillStatusPresentation(priority: .mail, notice: mailA1, text: "A")
        #expect(Set(SideNoticePresenter.gestureDismissalIDs(for: mailPresentation, in: [mailA1, mailA2, mailB1]))
            == ["mail-notification-a-left", "mail-notification-a-right"])

        let toolboxLeft = IslandNotice(id: "toolbox-reminder-left", title: "Break", side: .left, createdAt: now)
        let toolboxRight = IslandNotice(id: "toolbox-reminder-right", title: "Now", side: .right, createdAt: now)
        let toolboxPresentation = CompactPillStatusPresentation(priority: .toolboxReminder, notice: toolboxLeft, text: "Break")
        #expect(Set(SideNoticePresenter.gestureDismissalIDs(for: toolboxPresentation, in: [toolboxLeft, toolboxRight]))
            == ["toolbox-reminder-left", "toolbox-reminder-right"])

        let updateLeft = IslandNotice(id: "update-available-app-1.2-left", title: "Update", side: .left, createdAt: now)
        let updateRight = IslandNotice(id: "update-available-app-1.2-right", title: "1.2", side: .right, createdAt: now)
        let updatePresentation = CompactPillStatusPresentation(priority: .updateAvailable, notice: updateLeft, text: "1.2")
        #expect(Set(SideNoticePresenter.gestureDismissalIDs(for: updatePresentation, in: [updateLeft, updateRight]))
            == ["update-available-app-1.2-left", "update-available-app-1.2-right"])

        let mic = IslandNotice(id: "system-av-microphone-in-use", title: "Mic", side: .right, createdAt: now)
        let micPresentation = try #require(SideNoticeLayoutEngine.transientCompactPresentation(for: [mic]))
        #expect(SideNoticePresenter.gestureDismissalIDs(for: micPresentation, in: [mic]).isEmpty)

        let lowBalance = IslandNotice(id: "ai-balance-low-codex", title: "Codex", detail: "$0.50", side: .left, createdAt: now)
        let lowBalancePresentation = try #require(SideNoticeLayoutEngine.transientCompactPresentation(for: [lowBalance]))
        #expect(SideNoticePresenter.gestureDismissalIDs(for: lowBalancePresentation, in: [lowBalance]) == ["ai-balance-low-codex"])

        let pinnedBalance = IslandNotice(id: AIAccountBalanceNoticeController.pinnedID, title: "Codex", detail: "$9.00", side: .left, createdAt: now)
        let pinnedPresentation = CompactPillStatusPresentation(priority: .aiAccountBalance, notice: pinnedBalance, text: "$9.00")
        #expect(SideNoticePresenter.gestureDismissalIDs(for: pinnedPresentation, in: [pinnedBalance]).isEmpty)
    }

    @Test @MainActor
    func compactGestureTargetExcludesOccludedNonOnTopPanelsAndPreservesOnTopPanels() throws {
        let coveringBounds = CGRect(x: 600, y: 0, width: 200, height: 60).dictionaryRepresentation as? [String: Any]
        let nonCoveringBounds = CGRect(x: 0, y: 0, width: 200, height: 60).dictionaryRepresentation as? [String: Any]
        let point = CGPoint(x: 700, y: 880)
        #expect(SideNoticePresenter.isWindowOccluded(windowNumber: 42, at: point, mainScreenMaxY: 900) { _ in
            [[
                kCGWindowAlpha as String: 1.0,
                kCGWindowLayer as String: 0,
                kCGWindowBounds as String: coveringBounds ?? [:],
            ]]
        })
        #expect(!SideNoticePresenter.isWindowOccluded(windowNumber: 42, at: point, mainScreenMaxY: 900) { _ in
            [
                [
                    kCGWindowAlpha as String: 0.0,
                    kCGWindowLayer as String: 0,
                    kCGWindowBounds as String: coveringBounds ?? [:],
                ],
                [
                    kCGWindowAlpha as String: 1.0,
                    kCGWindowLayer as String: -1,
                    kCGWindowBounds as String: coveringBounds ?? [:],
                ],
                [
                    kCGWindowAlpha as String: 1.0,
                    kCGWindowLayer as String: 0,
                    kCGWindowBounds as String: nonCoveringBounds ?? [:],
                ],
            ]
        })
        #expect(!SideNoticePresenter.isWindowOccluded(windowNumber: 0, at: point, mainScreenMaxY: 900) { _ in
            [[
                kCGWindowAlpha as String: 1.0,
                kCGWindowLayer as String: 0,
                kCGWindowBounds as String: coveringBounds ?? [:],
            ]]
        })

        let suiteName = "IslandGestureIntegrationTests.Occlusion.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let queue = SideNoticeQueue()
        let sweep = AIResultSweepController()
        let media = NowPlayingService(loadLyrics: { _, _, _ in .init(lyrics: nil, artistName: nil) })
        let downloads = BrowserDownloadMonitor(directories: [], eventPaths: [])
        let settings = FeatureSettingsStore(defaults: defaults)
        settings.settings.islandLayoutStyle = .pill
        settings.settings.islandPlacement = IslandPlacement(mode: .custom, edge: .top, offset: 0.5)
        settings.settings.islandCollapsedOnTop = false
        let snapshot = ScreenSnapshot(
            displayID: 7,
            frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 866),
            safeAreaInsets: ScreenInsets(top: 34)
        )
        let presenter = SideNoticePresenter(
            queue: queue,
            resultSweep: sweep,
            media: media,
            pomodoro: PomodoroService(notificationRequestHandler: { _ in }, defaults: defaults),
            browserDownloads: downloads,
            settingsStore: settings,
            languageStore: AppLanguageStore(defaults: defaults),
            displayIDs: [snapshot.displayID],
            isScreenLocked: true,
            reduceMotion: { true },
            screenSnapshotProvider: { [snapshot] }
        )
        defer {
            presenter.stop()
            queue.removeAll()
            sweep.cancel()
            media.stop()
            downloads.stop()
            settings.flushPendingChanges()
            defaults.removePersistentDomain(forName: suiteName)
        }

        queue.enqueue(IslandNotice(id: "focus-transition", title: "Focus", detail: "On", side: .left), expiresAfter: nil)
        presenter.setScreenLocked(false)
        let frame = try #require(presenter.occupiedCompactFrame(on: snapshot.displayID))
        let center = CGPoint(x: frame.midX, y: frame.midY)

        var occlusionChecks = 0
        var occluded = true
        presenter.isCompactPanelOccluded = { _, _ in
            occlusionChecks += 1
            return occluded
        }

        #expect(presenter.compactGestureTarget(at: center) == nil)
        #expect(occlusionChecks == 1)

        occluded = false
        let unobstructed = try #require(presenter.compactGestureTarget(at: center))
        #expect(unobstructed.dismissalIDs == ["focus-transition"])
        #expect(occlusionChecks == 2)

        settings.settings.islandCollapsedOnTop = true
        presenter.setScreenLocked(true)
        presenter.setScreenLocked(false)
        occluded = true
        let onTopHit = try #require(presenter.compactGestureTarget(at: center))
        #expect(onTopHit.dismissalIDs == ["focus-transition"])
        #expect(occlusionChecks == 2)
    }

    @Test @MainActor
    func floatingIslandInformationHitTestingSeparatesMailAndMediaRegions() throws {
        let suiteName = "IslandGestureIntegrationTests.Info.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let queue = SideNoticeQueue()
        let sweep = AIResultSweepController()
        let media = NowPlayingService(loadLyrics: { _, _, _ in .init(lyrics: nil, artistName: nil) })
        let downloads = BrowserDownloadMonitor(directories: [], eventPaths: [])
        let settings = FeatureSettingsStore(defaults: defaults)
        settings.settings.islandLayoutStyle = .pill
        settings.settings.islandPlacement = IslandPlacement(mode: .custom, edge: .top, offset: 0.5)
        settings.settings.islandShowMoreInformation = true
        settings.settings.mediaCompactStyle = .detailed
        settings.settings.mediaShowLyricsAndInfo = true
        settings.settings.mailCompactStyle = .detailed

        let now = Date(timeIntervalSince1970: 1_000)
        media.publishSnapshot(NowPlayingSnapshot(
            title: "Song",
            artist: "Artist",
            album: nil,
            artworkData: nil,
            duration: 60,
            elapsedTime: 10,
            timestamp: now,
            isPlaying: true,
            lyrics: SyncedLyrics(lines: [.init(time: 0, text: "Verse 1")])
        ))
        let mailLeft = IslandNotice(id: "mail-notification-p1-left", title: "Subject", detail: "Alice", side: .left, createdAt: now)
        let mailRight = IslandNotice(id: "mail-notification-p1-right", title: "1", side: .right, createdAt: now)
        let mediaNotice = IslandNotice(
            id: "media-active-1",
            title: "Song",
            side: .left,
            createdAt: now,
            metadata: [SideNoticeLayoutEngine.mediaSyncedLyricsMetadataKey: "1"]
        )

        let snapshot = ScreenSnapshot(
            displayID: 7,
            frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 866),
            safeAreaInsets: ScreenInsets(top: 34)
        )
        let presenter = SideNoticePresenter(
            queue: queue,
            resultSweep: sweep,
            media: media,
            pomodoro: PomodoroService(notificationRequestHandler: { _ in }, defaults: defaults),
            browserDownloads: downloads,
            settingsStore: settings,
            languageStore: AppLanguageStore(defaults: defaults),
            displayIDs: [snapshot.displayID],
            isScreenLocked: true,
            now: { now },
            reduceMotion: { true },
            screenSnapshotProvider: { [snapshot] }
        )
        defer {
            presenter.stop()
            queue.removeAll()
            sweep.cancel()
            media.stop()
            downloads.stop()
            settings.flushPendingChanges()
            defaults.removePersistentDomain(forName: suiteName)
        }

        queue.enqueue(mailLeft, expiresAfter: nil)
        queue.enqueue(mailRight, expiresAfter: nil)
        queue.enqueue(mediaNotice, expiresAfter: nil)
        presenter.setScreenLocked(false)

        let frame = try #require(presenter.occupiedCompactFrame(on: snapshot.displayID))
        let info = try #require(FloatingIslandInformationLayout(
            notices: [mailLeft, mailRight, mediaNotice],
            icons: [],
            settings: settings.settings,
            item: media.snapshot,
            at: now
        ))
        let mailStatus = try #require(info.primary.first { $0.presentation.priority == .mail })
        let mediaStatus = try #require(info.secondary)
        #expect(mediaStatus.presentation.isMedia)

        let mailPoint = CGPoint(x: frame.minX + mailStatus.length / 2, y: frame.maxY - info.primaryThickness / 2)
        let mediaPoint = CGPoint(
            x: frame.minX + min(frame.width, mediaStatus.length) / 2,
            y: frame.maxY - info.primaryThickness - CompactPillStatusPresentation.minimumThickness / 2
        )

        let mailHit = try #require(presenter.compactGestureTarget(at: mailPoint))
        #expect(mailHit.target.hasDismissibleNotice)
        #expect(!mailHit.target.hasMediaControls)
        #expect(Set(mailHit.dismissalIDs) == ["mail-notification-p1-left", "mail-notification-p1-right"])
        #expect(IslandGestureRouter.resolve(direction: .next, target: mailHit.target, settings: settings.settings) == .dismissNotice)

        let mediaHit = try #require(presenter.compactGestureTarget(at: mediaPoint))
        #expect(!mediaHit.target.hasDismissibleNotice)
        #expect(mediaHit.dismissalIDs.isEmpty)
        #expect(mediaHit.target.hasMediaControls)
        #expect(IslandGestureRouter.resolve(direction: .next, target: mediaHit.target, settings: settings.settings) == .mediaTrack(.next))

        if frame.width > info.primaryLength + 4 {
            let emptyPrimaryPoint = CGPoint(
                x: frame.minX + info.primaryLength + 2,
                y: frame.maxY - info.primaryThickness / 2
            )
            let emptyHit = try #require(presenter.compactGestureTarget(at: emptyPrimaryPoint))
            #expect(!emptyHit.target.hasDismissibleNotice)
            #expect(!emptyHit.target.hasMediaControls)
            #expect(emptyHit.dismissalIDs.isEmpty)
        }
    }

    @Test @MainActor
    func compactGestureTargetDismissesTransientAndPairedNoticesOnLivePanel() throws {
        let suiteName = "IslandGestureIntegrationTests.Live.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let queue = SideNoticeQueue()
        let sweep = AIResultSweepController()
        let media = NowPlayingService(loadLyrics: { _, _, _ in .init(lyrics: nil, artistName: nil) })
        let downloads = BrowserDownloadMonitor(directories: [], eventPaths: [])
        let settings = FeatureSettingsStore(defaults: defaults)
        let snapshot = ScreenSnapshot(
            displayID: 7,
            frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 866),
            safeAreaInsets: ScreenInsets(top: 34)
        )
        let presenter = SideNoticePresenter(
            queue: queue,
            resultSweep: sweep,
            media: media,
            pomodoro: PomodoroService(notificationRequestHandler: { _ in }, defaults: defaults),
            browserDownloads: downloads,
            settingsStore: settings,
            languageStore: AppLanguageStore(defaults: defaults),
            displayIDs: [snapshot.displayID],
            isScreenLocked: true,
            reduceMotion: { true },
            screenSnapshotProvider: { [snapshot] }
        )
        defer {
            presenter.stop()
            queue.removeAll()
            sweep.cancel()
            media.stop()
            downloads.stop()
            settings.flushPendingChanges()
            defaults.removePersistentDomain(forName: suiteName)
        }

        let cases: [([IslandNotice], Set<String>)] = [
            ([IslandNotice(id: "headphone-connection-1", title: "AirPods", detail: "Connected", side: .right, style: .headphone)],
             ["headphone-connection-1"]),
            ([IslandNotice(id: "focus-transition", title: "Focus", detail: "On", side: .left)],
             ["focus-transition"]),
            ([IslandNotice(id: "\(LowBatteryNoticeController.noticeID):bt-1", title: "Mouse", detail: "10%", side: .left)],
             ["\(LowBatteryNoticeController.noticeID):bt-1"]),
            ([IslandNotice(id: "mail-notification-p1-left", title: "Hi", side: .left),
              IslandNotice(id: "mail-notification-p1-right", title: "1", side: .right)],
             ["mail-notification-p1-left", "mail-notification-p1-right"]),
            ([IslandNotice(id: "toolbox-reminder-left", title: "Rest", side: .left),
              IslandNotice(id: "toolbox-reminder-right", title: "Now", side: .right)],
             ["toolbox-reminder-left", "toolbox-reminder-right"]),
            ([IslandNotice(id: "update-available-app-1-left", title: "Update", side: .left),
              IslandNotice(id: "update-available-app-1-right", title: "1.0", side: .right)],
             ["update-available-app-1-left", "update-available-app-1-right"]),
            ([IslandNotice(id: "ai-balance-low-codex", title: "Codex", detail: "$0.50", side: .left)],
             ["ai-balance-low-codex"]),
        ]

        for (notices, expectedIDs) in cases {
            queue.removeAll()
            for notice in notices {
                queue.enqueue(notice, expiresAfter: nil)
            }
            presenter.setScreenLocked(true)
            presenter.setScreenLocked(false)
            let frame = try #require(presenter.occupiedCompactFrame(on: snapshot.displayID))
            let hit = try #require(presenter.compactGestureTarget(at: CGPoint(x: frame.midX, y: frame.midY)))
            #expect(hit.target.hasDismissibleNotice)
            #expect(Set(hit.dismissalIDs) == expectedIDs)
            presenter.dismissNotices(ids: hit.dismissalIDs)
            #expect(queue.left.isEmpty && queue.right.isEmpty)
        }
    }

    private func makeScrollEvent(
        deltaX: Int32,
        deltaY: Int32,
        phase: NSEvent.Phase,
        momentumPhase: NSEvent.Phase = [],
        isContinuous: Bool = true,
        timestamp: TimeInterval,
        location: CGPoint? = nil
    ) throws -> NSEvent {
        let cgEvent = try #require(CGEvent(
            scrollWheelEvent2Source: nil,
            units: .pixel,
            wheelCount: 2,
            wheel1: deltaY,
            wheel2: deltaX,
            wheel3: 0
        ))
        cgEvent.timestamp = CGEventTimestamp(timestamp * 1_000_000_000)
        if let location {
            cgEvent.location = location
        }
        cgEvent.setIntegerValueField(.scrollWheelEventIsContinuous, value: isContinuous ? 1 : 0)
        let cgPhase: Int64 = switch phase {
        case .began: 1
        case .changed: 2
        case .ended: 4
        case .cancelled: 8
        default: 0
        }
        let cgMomentumPhase: Int64 = switch momentumPhase {
        case .began: 1
        case .changed: 2
        case .ended: 3
        default: 0
        }
        // CoreGraphics kCGScrollWheelEventScrollPhase (99) uses CGScrollPhase bitmask values.
        cgEvent.setIntegerValueField(CGEventField(rawValue: 99)!, value: cgPhase)
        // CoreGraphics kCGScrollWheelEventMomentumPhase (123) uses CGMomentumScrollPhase enum values.
        cgEvent.setIntegerValueField(CGEventField(rawValue: 123)!, value: cgMomentumPhase)
        let event = try #require(NSEvent(cgEvent: cgEvent))
        #expect(event.phase == phase)
        #expect(event.momentumPhase == momentumPhase)
        return event
    }

    @Test @MainActor
    func presenterDismissesOnlyRequestedNoticeIDs() throws {
        let suiteName = "IslandGestureIntegrationTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let queue = SideNoticeQueue()
        let sweep = AIResultSweepController()
        let media = NowPlayingService(loadLyrics: { _, _, _ in .init(lyrics: nil, artistName: nil) })
        let downloads = BrowserDownloadMonitor(directories: [], eventPaths: [])
        let settings = FeatureSettingsStore(defaults: defaults)
        let presenter = SideNoticePresenter(
            queue: queue,
            resultSweep: sweep,
            media: media,
            pomodoro: PomodoroService(notificationRequestHandler: { _ in }, defaults: defaults),
            browserDownloads: downloads,
            settingsStore: settings,
            languageStore: AppLanguageStore(defaults: defaults),
            isScreenLocked: true,
            screenSnapshotProvider: { [] }
        )
        defer {
            presenter.stop()
            queue.removeAll()
            sweep.cancel()
            media.stop()
            downloads.stop()
            settings.flushPendingChanges()
            defaults.removePersistentDomain(forName: suiteName)
        }
        queue.enqueue(IslandNotice(id: "toast-1", title: "One", side: .left, createdAt: .now), expiresAfter: nil)
        queue.enqueue(IslandNotice(id: "toast-2", title: "Two", side: .right, createdAt: .now), expiresAfter: nil)

        presenter.dismissNotices(ids: ["toast-1"])
        #expect(queue.left.isEmpty)
        #expect(queue.right.map(\.id) == ["toast-2"])
    }
}
