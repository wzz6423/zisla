import AppKit
import SwiftUI
import Testing
@testable import ZislaKit
@testable import Zisla

@Suite(.serialized)
@MainActor
struct ShelfSelectionMenuTests {
    @Test(arguments: [false, true], [false, true])
    func nativeButtonKeepsTheIslandOpenUntilSelectionOrCancel(selectsItem: Bool, pointerReturns: Bool) throws {
        let fixture = try Fixture()
        defer { fixture.coordinator.stop() }
        var invoked = 0
        var presentations = 0
        fixture.button.actions = [.init(title: "打开", isEnabled: false, action: { invoked += 100 }),
                                  .init(title: "复制", action: { invoked += 1 })]
        fixture.button.trackMenu = { menu, anchor, _ in
            fixture.coordinator.withAttachedMenuTracking(menu, from: anchor) {
                presentations += 1
                #expect(menu.items.map(\.isEnabled) == [false, true])
                for point in fixture.menuPoints {
                    fixture.pointer = point
                    fixture.coordinator.handlePointer(at: point)
                    #expect(!fixture.panel.ignoresMouseEvents)
                    #expect(!fixture.panel.isPinned)
                }
                if pointerReturns { fixture.pointer = fixture.trigger }
                if selectsItem { menu.performActionForItem(at: 1) }
            }
        }

        fixture.button.performClick(nil)
        #expect(presentations == 1)
        #expect(invoked == (selectsItem ? 1 : 0))
        #expect(fixture.panel.ignoresMouseEvents == !pointerReturns)
        fixture.coordinator.handlePointer(at: fixture.trigger)
        fixture.coordinator.handlePointer(at: fixture.menuPoints[0])
        #expect(fixture.panel.ignoresMouseEvents, "Closing this menu must restore normal pointer handling")

        fixture.button.isEnabled = false
        fixture.button.performClick(nil)
        #expect(presentations == 1)
    }

    @Test(arguments: [false, true], [false, true])
    func shelfItemRightClickMenuKeepsTheIslandOpenUntilSelectionOrCancel(selectsItem: Bool, pointerReturns: Bool) throws {
        let fixture = try Fixture()
        defer { fixture.coordinator.stop() }
        let dragging = FileShelfDraggingView(frame: NSRect(x: 0, y: 0, width: 66, height: 50))
        fixture.content.addSubview(dragging)
        var invoked = 0
        var presentations = 0
        dragging.makeContextMenu = {
            ShelfMenuAction.nativeMenu(for: [
                .init(title: "打开", isEnabled: false, action: { invoked += 100 }),
                .init(title: "局域网快传", action: { invoked += 1 }),
            ])
        }
        dragging.presentContextMenu = { menu, anchor, _ in
            fixture.coordinator.withAttachedMenuTracking(menu, from: anchor) {
                presentations += 1
                #expect(menu.items.map(\.isEnabled) == [false, true])
                for point in fixture.menuPoints {
                    fixture.pointer = point
                    fixture.coordinator.handlePointer(at: point)
                    #expect(!fixture.panel.ignoresMouseEvents)
                    #expect(!fixture.panel.isPinned)
                }
                if pointerReturns { fixture.pointer = fixture.trigger }
                if selectsItem { menu.performActionForItem(at: 1) }
            }
        }
        let event = try #require(NSEvent.mouseEvent(
            with: .rightMouseDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: fixture.panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ))
        dragging.rightMouseDown(with: event)
        #expect(presentations == 1)
        #expect(invoked == (selectsItem ? 1 : 0))
        #expect(fixture.panel.ignoresMouseEvents == !pointerReturns)
        fixture.coordinator.handlePointer(at: fixture.trigger)
        fixture.coordinator.handlePointer(at: fixture.menuPoints[0])
        #expect(fixture.panel.ignoresMouseEvents, "Closing the right-click menu must restore normal pointer handling")
    }

    @Test(arguments: [false, true])
    func hostingViewContextMenuLifecycleHoldsAndReleasesTheIsland(pointerReturns: Bool) throws {
        let fixture = try Fixture(usesHostingContent: true)
        defer { fixture.coordinator.stop() }
        let menu = CancelRecordingMenu(title: "")
        let event = try #require(NSEvent.mouseEvent(
            with: .rightMouseDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: fixture.panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
        ))
        fixture.content.willOpenMenu(menu, with: event)
        for point in fixture.menuPoints {
            fixture.pointer = point
            fixture.coordinator.handlePointer(at: point)
            #expect(!fixture.panel.ignoresMouseEvents)
            #expect(!fixture.panel.isPinned)
        }
        if pointerReturns { fixture.pointer = fixture.trigger }
        fixture.content.didCloseMenu(menu, with: event)
        #expect(fixture.panel.ignoresMouseEvents == !pointerReturns)

        fixture.coordinator.handlePointer(at: fixture.trigger)
        fixture.content.willOpenMenu(menu, with: event)
        fixture.coordinator.collapseImmediately()
        #expect(menu.cancellations == 1)
        #expect(fixture.panel.ignoresMouseEvents)
        fixture.content.didCloseMenu(menu, with: event)
        fixture.coordinator.handlePointer(at: fixture.trigger)
        fixture.coordinator.handlePointer(at: fixture.menuPoints[0])
        #expect(fixture.panel.ignoresMouseEvents)
    }

    @Test
    func otherWindowsAndUnrelatedNativeTrackingDoNotHoldTheIsland() throws {
        let fixture = try Fixture()
        defer { fixture.coordinator.stop() }
        let otherWindow = NSWindow(contentRect: fixture.panel.frame, styleMask: .borderless, backing: .buffered, defer: true)
        otherWindow.isReleasedWhenClosed = false
        let outsideAnchor = NSView()
        otherWindow.contentView = outsideAnchor
        defer { otherWindow.close() }
        let unrelatedMenu = NSMenu()
        fixture.coordinator.withAttachedMenuTracking(unrelatedMenu, from: outsideAnchor) {
            fixture.coordinator.handlePointer(at: fixture.menuPoints[0])
            #expect(fixture.panel.ignoresMouseEvents)
        }
        fixture.coordinator.handlePointer(at: fixture.trigger)
        NotificationCenter.default.post(name: NSMenu.didBeginTrackingNotification, object: unrelatedMenu)
        defer { NotificationCenter.default.post(name: NSMenu.didEndTrackingNotification, object: unrelatedMenu) }
        fixture.coordinator.handlePointer(at: fixture.menuPoints[0])
        #expect(fixture.panel.ignoresMouseEvents)
    }

    @Test
    func forcedCollapseCancelsTheAttachedMenuAndReleasesPointerHandling() throws {
        let fixture = try Fixture()
        defer { fixture.coordinator.stop() }
        let menu = CancelRecordingMenu(title: "")
        fixture.coordinator.withAttachedMenuTracking(menu, from: fixture.button) {
            fixture.coordinator.collapseImmediately()
            #expect(menu.cancellations == 1)
            #expect(fixture.panel.ignoresMouseEvents)
        }
        fixture.coordinator.handlePointer(at: fixture.menuPoints[0])
        fixture.coordinator.handlePointer(at: fixture.trigger)
        fixture.coordinator.handlePointer(at: fixture.menuPoints[0])
        #expect(fixture.panel.ignoresMouseEvents)
    }

    private final class CancelRecordingMenu: NSMenu {
        var cancellations = 0
        override func cancelTracking() { cancellations += 1 }
    }

    @MainActor
    private final class Fixture {
        let coordinator: OverlayCoordinator
        let content: NSView
        let button = ShelfSelectionMenuButton(frame: NSRect(x: 0, y: 0, width: 75, height: 18))
        let panel: IslandPanel
        let trigger: CGPoint
        let menuPoints: [CGPoint]
        var pointer: CGPoint

        init(usesHostingContent: Bool = false) throws {
            _ = NSApplication.shared
            let screen = ScreenSnapshot(displayID: 701, frame: CGRect(x: -100_000, y: -100_000, width: 1440, height: 900),
                                        visibleFrame: CGRect(x: -100_000, y: -100_000, width: 1440, height: 875))
            if usesHostingContent {
                let hosting = IslandMenuTrackingHostingView(rootView: EmptyView())
                content = hosting
                coordinator = OverlayCoordinator(contentView: hosting)
                hosting.onWillOpenMenu = { [weak coordinator] menu, anchor in
                    coordinator?.beginAttachedMenuTracking(menu, from: anchor)
                }
                hosting.onDidCloseMenu = { [weak coordinator] menu in
                    coordinator?.endAttachedMenuTracking(menu)
                }
            } else {
                let plain = NSView()
                plain.addSubview(button)
                content = plain
                coordinator = OverlayCoordinator(contentView: plain)
            }
            coordinator.screenSnapshotProvider = { [screen] }
            coordinator.start()
            let layout = try #require(coordinator.layouts.first)
            trigger = CGPoint(x: layout.triggerFrame.midX, y: layout.triggerFrame.midY)
            menuPoints = [14.0, 68.0, 130.0].map {
                CGPoint(x: layout.expandedFrame.midX, y: layout.expandedFrame.minY - $0)
            }
            pointer = trigger
            coordinator.handlePointer(at: trigger)
            panel = try #require(content.window as? IslandPanel)
            coordinator.pointerLocationProvider = { [weak self] in self?.pointer ?? .zero }
        }
    }
}
