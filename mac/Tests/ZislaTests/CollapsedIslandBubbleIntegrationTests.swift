import AppKit
import SwiftUI
import Testing
import ZislaCore
@testable import ZislaKit
@testable import Zisla

@MainActor
struct CollapsedIslandBubbleIntegrationTests {
    @Test func physicalNotchPetClearsTheFinalMediaAndDownloadCapsuleHeight() throws {
        let screen = ScreenSnapshot(displayID: 1, frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
                                    visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 950),
                                    safeAreaInsets: ScreenInsets(top: 32),
                                    auxiliaryTopLeftArea: CGRect(x: 0, y: 950, width: 716, height: 32),
                                    auxiliaryTopRightArea: CGRect(x: 796, y: 950, width: 716, height: 32))
        let settings = FeatureSettings(collapsedIslandBubblesEnabled: true)
        let layout = ScreenLayoutEngine(configuration: settings.islandScreenConfiguration).layout(for: screen)
        let media = IslandNotice(id: "media-active-pet", title: "Music")
        let download = IslandNotice(id: "video-download-pet", title: "File", side: .right, progress: 0.5)
        let mainFrame = try #require(SideNoticeLayoutEngine().compactBarFrame(for: layout, notices: [media], settings: settings))
        let bubbles = CollapsedIslandBubbles(notices: [media, download], settings: settings)
        let occupied = bubbles.contentFrame(around: mainFrame)
        #expect(mainFrame.height == 34)
        #expect(abs(occupied.maxX - mainFrame.maxX - 50) < 0.001)
        let pet = try #require(CollapsedPetLayout.petFrame(for: layout, compactBarFrame: occupied, side: .right))
        #expect(pet.minX - occupied.maxX == CollapsedPetLayout.outerGap)
    }

    @Test(arguments: [NoticeSide.left, .right])
    func aBubbleStretchesThenDetachesCompletely(side: NoticeSide) {
        let size = CGSize(width: 240, height: 32)
        let edge = side == .left ? 0 : size.width
        let direction: CGFloat = side == .left ? -1 : 1
        let start = IslandBubbleMorph(side: side, mainSize: size, width: 44, progress: 0)
        let stretched = IslandBubbleMorph(side: side, mainSize: size, width: 44, progress: 0.72)
        let pinched = IslandBubbleMorph(side: side, mainSize: size, width: 44, progress: 0.86)
        let detached = IslandBubbleMorph(side: side, mainSize: size, width: 44, progress: 1)
        #expect(CGRect(origin: .zero, size: size).contains(start.capsule))
        #expect(start.contentOpacity == 0 && start.bridge.isEmpty)
        #expect(stretched.bridge.contains(CGPoint(x: edge - direction * 2, y: 16)))
        #expect(stretched.bridge.contains(CGPoint(x: edge + direction * 2, y: 16)))
        let innerEdge = side == .left ? stretched.capsule.maxX : stretched.capsule.minX
        #expect(stretched.bridge.contains(CGPoint(x: (edge + innerEdge) / 2, y: 19)),
                "The stretched connection should retain a three-point half-width before pinching off")
        #expect(pinched.bridge.boundingRect.height < stretched.bridge.boundingRect.height)
        #expect(detached.bridge.isEmpty && detached.contentOpacity == 1)
        #expect(detached.capsule.height == 24)
        #expect(side == .left ? detached.capsule.maxX == -6 : detached.capsule.minX == size.width + 6)
    }

    @Test(arguments: [NoticeSide.left, .right], [false, true])
    func anAnimatedSlotPaintsTheBridgeWhileSeparatingOrReturning(side: NoticeSide, returning: Bool) throws {
        let canvas = CGRect(x: 0, y: 0, width: 230, height: 32)
        let main = CGRect(x: 55, y: 0, width: 120, height: 32)
        let notice = IslandNotice(id: "video-download-motion", title: "Download", progress: 0.4)
        let presentation = CompactPillStatusPresentation(priority: .videoDownload, notice: notice, text: "")
        let bubble = CollapsedIslandBubbles.Item(id: notice.id, presentation: presentation, side: side, count: 3, width: 44)
        let queue = SideNoticeQueue()
        func makeSurface(progress: CGFloat, hasBubble: Bool) -> some View {
            CompactStatusBarSurface(frame: main, panelFrame: canvas) { size in
                ZStack {
                    CollapsedIslandBubbleSlot(progress: progress, side: side, mainSize: size,
                                              item: hasBubble ? bubble : nil, settings: .default, queue: queue)
                        .animation(Animation(SampledBubbleAnimation(fraction: returning ? 0.28 : 0.72)), value: progress)
                    Capsule().fill(.black).frame(width: size.width, height: size.height)
                }
            }
            .frame(width: canvas.width, height: canvas.height).background(.white)
        }

        let host = NSHostingView(rootView: makeSurface(progress: returning ? 1 : 0, hasBubble: returning))
        host.sizingOptions = []
        let window = NSWindow(contentRect: canvas, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        func bridgePixels() throws -> [CGFloat] {
            host.layoutSubtreeIfNeeded()
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let gap = side == .left ? (51...53) : (177...179)
            return try gap.map { point in
                let column = Int(CGFloat(point) * CGFloat(bitmap.pixelsWide) / canvas.width)
                return try #require(bitmap.colorAt(x: column, y: bitmap.pixelsHigh / 2)?.usingColorSpace(.sRGB)).redComponent
            }
        }

        #expect(try bridgePixels().allSatisfy { $0 > 0.9 })
        host.rootView = makeSurface(progress: returning ? 0 : 1, hasBubble: true)
        let deadline = Date().addingTimeInterval(1)
        var connected = false
        repeat {
            RunLoop.main.run(mode: .default, before: min(deadline, Date().addingTimeInterval(1.0 / 120)))
            connected = try bridgePixels().allSatisfy { $0 < 0.3 }
        } while !connected && Date() < deadline
        #expect(connected, "An intermediate frame must connect the capsule to the main island instead of snapping")
    }

    private struct SampledBubbleAnimation: CustomAnimation {
        let fraction: Double

        func animate<Value: VectorArithmetic>(value: Value, time: TimeInterval, context: inout AnimationContext<Value>) -> Value? {
            value.scaled(by: fraction)
        }
    }

    @Test func aDismissibleBubbleStaysInteractiveBesideTheSharedMuteSlot() throws {
        let fixture = try StatusIconDestinationIntegrationTests.IconFixture(edge: .top)
        defer { fixture.close() }
        fixture.reducesMotion = true
        fixture.settings.settings.islandPlacement = IslandPlacement(mode: .camera)
        fixture.settings.settings.sideNoticesEnabled = true
        fixture.settings.settings.collapsedIslandBubblesEnabled = true
        let notice = IslandNotice(id: "interactive-bubble", title: "Alert", side: .right)
        fixture.queue.enqueue(notice, expiresAfter: nil)
        fixture.presenter.setScreenLocked(false)
        fixture.presenter.setSystemAVHUDDisplayID(nil, microphoneMutedOn: fixture.screen.displayID)
        let host = try #require(NSApp.windows.compactMap {
            $0.contentView as? NSHostingView<AppLanguageEnvironment<CompactStatusBarView>>
        }.first { $0.rootView.content.settingsStore === fixture.settings })
        let state = host.rootView.content.displayState
        #expect(state.isIdleNotch)
        #expect(host.window?.ignoresMouseEvents == false)
        let frame = try #require(state.compactLayout?.frame)
        let bubble = try #require(state.bubbles.first { $0.id == notice.id })
        #expect(bubble.side == .left)
        #expect(state.bubbles.count == 2)
        let occupied = try #require(fixture.presenter.occupiedCompactFrame(on: fixture.screen.displayID))
        #expect(occupied.maxX == frame.maxX + 24 + 6)
        #expect(occupied.minX == frame.minX - bubble.width - 6)
    }

    @Test(arguments: [PetSide.left, .right])
    func petMovesByTheOccupiedBubbleWidth(side: PetSide) throws {
        let screen = ScreenSnapshot(displayID: 1, frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
                                    visibleFrame: CGRect(x: 0, y: 0, width: 1512, height: 950))
        let settings = FeatureSettings(collapsedIslandBubblesEnabled: true, islandLayoutStyle: .pill)
        let layout = ScreenLayoutEngine(configuration: settings.islandScreenConfiguration).layout(for: screen)
        let notices = [IslandNotice(id: "video-download-pet", title: "Download", side: side == .left ? .left : .right)]
        let bubbles = CollapsedIslandBubbles(notices: notices, settings: settings)
        let baseline = try #require(CollapsedPetLayout.petFrame(for: layout, side: side))
        let moved = try #require(CollapsedPetLayout.petFrame(for: layout,
                                                             compactBarFrame: bubbles.contentFrame(around: layout.collapsedFrame), side: side))
        #expect(moved.size == baseline.size)
        #expect(abs(moved.midX - baseline.midX) == bubbles.overflow(on: side == .left ? .left : .right))
    }

    @Test func downloadOutlineRendersIncreasingProgress() async throws {
        let fixture = try StatusIconDestinationIntegrationTests.IconFixture(edge: .top)
        defer { fixture.close() }
        let renderer = StatusIconDestinationIntegrationTests()
        func render(progress: Double) async throws -> Int {
            let notice = IslandNotice(id: "video-download-render", title: "Download", progress: progress)
            let presentation = CompactPillStatusPresentation(priority: .videoDownload, notice: notice, text: "")
            let item = CollapsedIslandBubbles.Item(id: notice.id, presentation: presentation,
                                                   side: .right, count: 3, width: 44)
            let bitmap = try await renderer.renderOffscreen(
                CollapsedIslandBubbleView(item: item, settings: .default, queue: fixture.queue),
                size: CGSize(width: 44, height: 24)
            )
            var pixels = 0
            for row in 0..<bitmap.pixelsHigh {
                for column in 0..<bitmap.pixelsWide {
                    let color = try #require(bitmap.colorAt(x: column, y: row)?.usingColorSpace(.sRGB))
                    if color.greenComponent > color.redComponent + 0.15,
                       color.greenComponent > color.blueComponent + 0.1 { pixels += 1 }
                }
            }
            return pixels
        }
        let empty = try await render(progress: 0)
        let half = try await render(progress: 0.5)
        let full = try await render(progress: 1)
        #expect(empty == 0)
        #expect(half > 10)
        #expect(full > half)
    }

    @Test func captureHoldKeepsVisibleBubblesUntilTheFrozenFrameExists() throws {
        let fixture = try StatusIconDestinationIntegrationTests.IconFixture(edge: .top)
        defer { fixture.close() }
        fixture.reducesMotion = true
        fixture.settings.settings.islandPlacement = IslandPlacement(mode: .camera)
        fixture.settings.settings.sideNoticesEnabled = true
        fixture.settings.settings.collapsedIslandBubblesEnabled = true
        fixture.queue.enqueue(IslandNotice(id: "capture-bubble", title: "Alert"), expiresAfter: nil)
        fixture.presenter.setScreenLocked(false)
        fixture.presenter.setSystemAVHUDDisplayID(nil, microphoneMutedOn: fixture.screen.displayID)
        let host = try #require(NSApp.windows.compactMap {
            $0.contentView as? NSHostingView<AppLanguageEnvironment<CompactStatusBarView>>
        }.first { $0.rootView.content.settingsStore === fixture.settings })
        let before = host.rootView.content.displayState.bubbles
        #expect(before.count == 2 && before.contains { $0.id == CollapsedIslandBubbles.microphoneMuteID })
        let frame = host.window?.frame
        fixture.presenter.setScreenshotCaptureInProgress(true)
        fixture.queue.removeAll()
        fixture.presenter.setSystemAVHUDDisplayID(nil)
        fixture.presenter.setExpandedIslandDisplayID(fixture.screen.displayID)
        fixture.presenter.setStatusIcons([])
        #expect(host.rootView.content.displayState.bubbles == before)
        #expect(host.window?.isVisible == true)
        #expect(host.window?.frame == frame)
        fixture.presenter.setScreenshotActive(true)
        #expect(host.window?.isVisible == false)
        fixture.presenter.setExpandedIslandDisplayID(nil)
        fixture.presenter.setScreenshotCaptureInProgress(false)
        fixture.presenter.setScreenshotActive(false)
        #expect(host.rootView.content.displayState.bubbles.isEmpty)
    }

    @Test(arguments: [IslandLayoutStyle.notch, .pill])
    func bubblesKeepAIOnTheMainIslandAndFitTheWindow(style: IslandLayoutStyle) throws {
        let fixture = try StatusIconDestinationIntegrationTests.IconFixture(edge: .top)
        defer { fixture.close() }
        fixture.reducesMotion = true
        fixture.settings.settings.islandLayoutStyle = style
        fixture.settings.settings.islandPlacement = IslandPlacement(mode: .camera)
        fixture.settings.settings.sideNoticesEnabled = true
        fixture.settings.settings.collapsedIslandBubblesEnabled = true
        let ai = IslandNotice(id: "ai-active-fixture", title: "AI")
        let download = IslandNotice(id: "browser-download-fixture", title: "Download", progress: 0.5)
        let quota = IslandNotice(id: AIAccountBalanceNoticeController.pinnedID, title: "Quota", side: .left,
                                 metadata: ["quotaRemainingFraction": "0.7", "quotaLine0": "5h 70%"])
        for notice in [ai, download, quota] { fixture.queue.enqueue(notice, expiresAfter: nil) }
        fixture.presenter.setScreenLocked(false)
        let host = try #require(NSApp.windows.compactMap {
            $0.contentView as? NSHostingView<AppLanguageEnvironment<CompactStatusBarView>>
        }.first { $0.rootView.content.settingsStore === fixture.settings })
        let view = host.rootView.content
        let layout = try #require(view.displayState.compactLayout)
        #expect(view.displayState.bubbles.count == 2)
        #expect(view.selectedCompactStatusPriority == .aiActivity)
        #expect(layout.panelFrame.minX < layout.frame.minX)
        #expect(layout.panelFrame.maxX > layout.frame.maxX)
        #expect(host.window?.frame == layout.panelFrame)
        let baseline = fixture.presenter.compactConfiguration(for: [ai], at: .now)
        #expect(fixture.presenter.compactConfiguration(for: [ai, download, quota], at: .now) == baseline,
                "Temporary bubbles must not replace or widen the persistent AI status")
        fixture.settings.settings.collapsedIslandBubblesEnabled = false
        fixture.presenter.setStatusIcons([])
        #expect(view.displayState.bubbles.isEmpty)
    }

    @Test(arguments: ["1", "detailed", "0", "", "invalid"])
    func debugModesRequireExplicitValuesAndADebugBuild(mode: String) {
        let environment = ["ZISLA_DEBUG_COLLAPSED_BUBBLES": mode]
        #expect(CollapsedIslandBubbleDebug.enabledMode(environment: environment, isDebugBuild: false) == nil)
        #expect(CollapsedIslandBubbleDebug.enabledMode(environment: environment, isDebugBuild: true)
            == (["1", "detailed"].contains(mode) ? mode : nil))
        #expect(CollapsedIslandBubbleDebug.enabledMode(environment: [:], isDebugBuild: true) == nil)
        let loopEnvironment = ["ZISLA_DEBUG_COLLAPSED_BUBBLES_LOOP": mode]
        #expect(!CollapsedIslandBubbleDebug.loopEnabled(environment: loopEnvironment, isDebugBuild: false))
        #expect(CollapsedIslandBubbleDebug.loopEnabled(environment: loopEnvironment, isDebugBuild: true) == (mode == "1"))
    }

    @Test func loopingPreviewWithdrawsOnlyTheBubblesAndKeepsItsMainAnchor() {
        let settings = FeatureSettings(collapsedIslandBubblesEnabled: true)
        let notices = [IslandNotice(id: "ordinary-real-alert", title: "Alert")]
        let on = CollapsedIslandBubbleDebug.notices(notices, settings: settings, showBubbles: true, mode: nil, loops: true)
        let off = CollapsedIslandBubbleDebug.notices(notices, settings: settings, showBubbles: false, mode: nil, loops: true)
        let shown = CollapsedIslandBubbles(notices: on, settings: settings)
        let hidden = CollapsedIslandBubbles(notices: off, settings: settings)
        #expect(shown.items.count == 2 && hidden.items.isEmpty)
        #expect(!shown.mainNotices.isEmpty && shown.mainNotices == hidden.mainNotices)
    }
}
