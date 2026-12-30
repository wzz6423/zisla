import AppKit
import CoreGraphics
import Foundation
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
        #expect(IslandGestureRouter.resolve(direction: .up, target: controlContext.target, settings: .default) == nil)
        #expect(IslandGestureRouter.resolve(direction: .next, target: controlContext.target, settings: .default) == nil)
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
