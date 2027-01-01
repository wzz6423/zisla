import AppKit
import SwiftUI
import Testing
import ZislaCore
@testable import ZislaKit
@testable import Zisla

@MainActor
struct CollapsedPetFollowTests {
    private static let notchedScreen = ScreenSnapshot(
        displayID: 41,
        frame: CGRect(x: 20_000, y: 0, width: 1_512, height: 982),
        visibleFrame: CGRect(x: 20_000, y: 0, width: 1_512, height: 950),
        safeAreaInsets: ScreenInsets(top: 32),
        auxiliaryTopLeftArea: CGRect(x: 20_000, y: 950, width: 716, height: 32),
        auxiliaryTopRightArea: CGRect(x: 20_796, y: 950, width: 716, height: 32)
    )

    @Test(arguments: [IslandLayoutStyle.notch, .pill])
    func shrinkingWithoutBubblesUpdatesPetAnchorImmediatelyAndSettlesAfterResize(
        style: IslandLayoutStyle
    ) async throws {
        let fixture = try Fixture(screen: Self.notchedScreen, style: style, placement: IslandPlacement(mode: .camera))
        defer { fixture.close() }
        fixture.reducesMotion = true
        fixture.settings.settings.collapsedIslandBubblesEnabled = true
        fixture.settings.settings.mediaCompactStyle = .detailed
        fixture.publishDetailedMedia()
        fixture.queue.enqueue(IslandNotice(id: "media-active-pet-shrink", title: "Music"), expiresAfter: nil)
        fixture.presenter.setScreenLocked(false)
        let displayID = fixture.screen.displayID
        let wide = try #require(fixture.presenter.occupiedCompactFrame(on: displayID))
        let config = fixture.settings.settings.islandScreenConfiguration
        let layout = ScreenLayoutEngine(configuration: config).layout(for: fixture.screen)

        var observedAnchors: [CollapsedPetAnchor] = []
        fixture.presenter.onBubbleLayoutChanged = {
            if let anchor = fixture.presenter.petAnchor(on: displayID, for: layout, configuration: config) {
                observedAnchors.append(anchor)
            }
        }
        fixture.reducesMotion = false
        fixture.settings.settings.mediaCompactStyle = .compact
        fixture.presenter.setStatusIcons([])

        let midFlight = try #require(fixture.presenter.petAnchor(on: displayID, for: layout, configuration: config))
        #expect(midFlight.targetCompactFrame.width < wide.width,
                "The pet target must start following the shrunk bar immediately instead of waiting for settle")
        #expect(midFlight.panelCompactFrame.contains(wide) && midFlight.panelCompactFrame.contains(midFlight.targetCompactFrame),
                "The pet canvas must span both old and new bar frames while animating")
        #expect(midFlight.animation == ZislaMotion.islandRecycle)
        #expect(observedAnchors.last == midFlight)

        try await fixture.resizeClock.finishPendingResize()
        let settled = try #require(fixture.presenter.petAnchor(on: displayID, for: layout, configuration: config))
        #expect(settled.targetCompactFrame == midFlight.targetCompactFrame)
        #expect(settled.panelCompactFrame == settled.targetCompactFrame)
        #expect(settled.animation == nil)
        #expect(observedAnchors.last == settled,
                "Settling a non-bubble shrink must refresh the pet panel to tighten its canvas")
    }

    @Test
    func compactLayoutCallbackSeesUpdatedPetAnchorAndOccupiedFrameWhenGrowing() throws {
        let fixture = try Fixture(screen: Self.notchedScreen, style: .pill, placement: IslandPlacement(mode: .camera))
        defer { fixture.close() }
        fixture.reducesMotion = true
        fixture.settings.settings.collapsedIslandBubblesEnabled = true
        fixture.settings.settings.mediaCompactStyle = .compact
        fixture.publishDetailedMedia()
        fixture.queue.enqueue(IslandNotice(id: "media-active-order", title: "Music"), expiresAfter: nil)
        fixture.presenter.setScreenLocked(false)
        let displayID = fixture.screen.displayID
        let config = fixture.settings.settings.islandScreenConfiguration
        let layout = ScreenLayoutEngine(configuration: config).layout(for: fixture.screen)
        let short = try #require(fixture.presenter.occupiedCompactFrame(on: displayID))

        fixture.reducesMotion = false
        var observedOccupied: CGRect?
        var observedAnchor: CollapsedPetAnchor?
        fixture.presenter.onCompactLayoutChanged = { id, _, _, _, _ in
            guard id == displayID else { return }
            observedOccupied = fixture.presenter.occupiedCompactFrame(on: id)
            observedAnchor = fixture.presenter.petAnchor(on: id, for: layout, configuration: config)
        }
        fixture.settings.settings.mediaCompactStyle = .detailed
        fixture.presenter.setStatusIcons([])
        let wide = try #require(fixture.presenter.occupiedCompactFrame(on: displayID))
        #expect(wide.width > short.width)
        #expect(observedOccupied == wide,
                "onCompactLayoutChanged must observe the updated compact bar frame instead of the stale previous frame")
        #expect(observedAnchor?.targetCompactFrame.width == wide.width)
        #expect(observedAnchor?.animation == ZislaMotion.islandReveal)
    }

    @Test(arguments: [true, false])
    func swipingCompactStatusAwayReturnsPetAnchorToIdleNotch(idleIslandVisible: Bool) async throws {
        let fixture = try Fixture(screen: Self.notchedScreen, style: .notch, placement: IslandPlacement(mode: .camera))
        defer { fixture.close() }
        fixture.reducesMotion = true
        fixture.settings.settings.collapsedIslandBubblesEnabled = true
        fixture.settings.settings.idleIslandVisible = idleIslandVisible
        fixture.queue.enqueue(IslandNotice(id: "ai-active-swipe-pet", title: "Codex"), expiresAfter: nil)
        fixture.presenter.setScreenLocked(false)
        let host = try fixture.activeHost()
        let displayID = fixture.screen.displayID
        let config = fixture.settings.settings.islandScreenConfiguration
        let layout = ScreenLayoutEngine(configuration: config).layout(for: fixture.screen)
        let active = try #require(fixture.presenter.occupiedCompactFrame(on: displayID))

        var refreshes = 0
        fixture.presenter.onBubbleLayoutChanged = { refreshes += 1 }
        fixture.reducesMotion = false
        host.rootView.content.displayState.compactStatusHidden = true
        host.rootView.content.onStatusHidden()

        let midFlight = try #require(fixture.presenter.petAnchor(on: displayID, for: layout, configuration: config))
        #expect(midFlight.targetCompactFrame == layout.collapsedFrame)
        #expect(midFlight.panelCompactFrame.contains(active) && midFlight.panelCompactFrame.contains(layout.collapsedFrame))
        #expect(midFlight.animation == ZislaMotion.islandRecycle)
        #expect(refreshes >= 1)

        let refreshesBeforeSettle = refreshes
        try await fixture.resizeClock.finishPendingResize()
        let settled = try #require(fixture.presenter.petAnchor(on: displayID, for: layout, configuration: config))
        #expect(settled == CollapsedPetAnchor(
            targetCompactFrame: layout.collapsedFrame,
            panelCompactFrame: layout.collapsedFrame,
            animation: nil
        ))
        #expect(refreshes > refreshesBeforeSettle)
    }

    @Test
    func bubbleAppearingAndDisappearingSynchronizesPetAnchorWithBubbleMotion() async throws {
        let fixture = try Fixture(screen: Self.notchedScreen, style: .notch, placement: IslandPlacement(mode: .camera))
        defer { fixture.close() }
        fixture.reducesMotion = true
        fixture.settings.settings.collapsedIslandBubblesEnabled = true
        fixture.settings.settings.idleIslandVisible = true
        fixture.presenter.setScreenLocked(false)
        let displayID = fixture.screen.displayID
        let config = fixture.settings.settings.islandScreenConfiguration
        let layout = ScreenLayoutEngine(configuration: config).layout(for: fixture.screen)
        let idle = layout.collapsedFrame

        fixture.reducesMotion = false
        var bubble = IslandNotice(id: "alert-pet-sync", title: "A longer temporary alert", side: .right)
        fixture.queue.enqueue(bubble, expiresAfter: nil)
        fixture.presenter.setStatusIcons([])
        let expanded = try #require(fixture.presenter.petAnchor(on: displayID, for: layout, configuration: config))
        #expect(expanded.targetCompactFrame.maxX > idle.maxX)
        #expect(expanded.animation == ZislaMotion.islandBubble)

        bubble.title = "Hi"
        fixture.queue.updateIfPresent(bubble)
        fixture.presenter.setStatusIcons([])
        let narrowed = try #require(fixture.presenter.petAnchor(on: displayID, for: layout, configuration: config))
        #expect(narrowed.targetCompactFrame.maxX < expanded.targetCompactFrame.maxX)
        #expect(narrowed.animation == ZislaMotion.islandRecycle)
        try await fixture.resizeClock.finishPendingResize()

        fixture.resizeClock.expectedDelay = ZislaMotion.islandBubbleSettleDelay
        fixture.queue.remove(id: bubble.id)
        fixture.presenter.setStatusIcons([])
        let retracting = try #require(fixture.presenter.petAnchor(on: displayID, for: layout, configuration: config))
        #expect(retracting.targetCompactFrame == idle,
                "When a bubble disappears, the pet must immediately start returning instead of waiting 440ms")
        #expect(retracting.panelCompactFrame.contains(narrowed.targetCompactFrame))
        #expect(retracting.animation == ZislaMotion.islandBubble)

        try await fixture.resizeClock.finishPendingResize()
        let settled = try #require(fixture.presenter.petAnchor(on: displayID, for: layout, configuration: config))
        #expect(settled == CollapsedPetAnchor(targetCompactFrame: idle, panelCompactFrame: idle, animation: nil))
    }

    @Test
    func reducedMotionSnapsPetAnchorWithoutUnionCanvasAndMismatchedConfigReturnsNil() throws {
        let fixture = try Fixture(screen: Self.notchedScreen, style: .notch, placement: IslandPlacement(mode: .camera))
        defer { fixture.close() }
        fixture.reducesMotion = true
        fixture.settings.settings.idleIslandVisible = true
        fixture.settings.settings.mediaCompactStyle = .detailed
        fixture.publishDetailedMedia()
        fixture.queue.enqueue(IslandNotice(id: "media-active-reduced", title: "Music"), expiresAfter: nil)
        fixture.presenter.setScreenLocked(false)
        let displayID = fixture.screen.displayID
        let config = fixture.settings.settings.islandScreenConfiguration
        let layout = ScreenLayoutEngine(configuration: config).layout(for: fixture.screen)

        fixture.settings.settings.mediaCompactStyle = .compact
        fixture.presenter.setStatusIcons([])
        let snapped = try #require(fixture.presenter.petAnchor(on: displayID, for: layout, configuration: config))
        #expect(snapped.panelCompactFrame == snapped.targetCompactFrame)
        #expect(snapped.animation == nil)
        #expect(fixture.resizeClock.waiters.isEmpty)

        var differentConfig = config
        differentConfig.layoutStyle = .pill
        #expect(fixture.presenter.petAnchor(on: displayID, for: layout, configuration: differentConfig) == nil)

        // With reduceMotion on and idle island hidden, dismissing the last notice must immediately refresh the pet back to idle.
        fixture.settings.settings.idleIslandVisible = false
        fixture.presenter.setStatusIcons([])
        var hideRefreshes = 0
        fixture.presenter.onBubbleLayoutChanged = { hideRefreshes += 1 }
        fixture.queue.removeAll()
        fixture.presenter.setStatusIcons([])
        #expect(hideRefreshes == 1)
        #expect(fixture.presenter.petAnchor(on: displayID, for: layout, configuration: config) == CollapsedPetAnchor(
            targetCompactFrame: layout.collapsedFrame,
            panelCompactFrame: layout.collapsedFrame,
            animation: nil
        ))

        var disabledSettings = FeatureSettings()
        disabledSettings.sideNoticesEnabled = false
        let fallback = PersistentPetNoticePolicy.compactFrame(
            for: layout,
            notices: [IslandNotice(id: "ai-active-disabled", title: "Codex")],
            settings: disabledSettings,
            browserDownloadCount: 0
        )
        #expect(fallback == layout.collapsedFrame)
    }

    @Test
    func interruptingShrinkWithGrowRetargetsPetAnchorWithoutStaleSettle() async throws {
        let fixture = try Fixture(screen: Self.notchedScreen, style: .notch, placement: IslandPlacement(mode: .camera))
        defer { fixture.close() }
        fixture.reducesMotion = true
        fixture.settings.settings.idleIslandVisible = true
        fixture.settings.settings.mediaCompactStyle = .detailed
        fixture.publishDetailedMedia()
        fixture.queue.enqueue(IslandNotice(id: "media-active-interrupt", title: "Music"), expiresAfter: nil)
        fixture.presenter.setScreenLocked(false)
        let displayID = fixture.screen.displayID
        let config = fixture.settings.settings.islandScreenConfiguration
        let layout = ScreenLayoutEngine(configuration: config).layout(for: fixture.screen)
        let wide = try #require(fixture.presenter.occupiedCompactFrame(on: displayID))

        fixture.reducesMotion = false
        fixture.settings.settings.mediaCompactStyle = .compact
        fixture.presenter.setStatusIcons([])
        try await fixture.resizeClock.waitForPendingResize()
        let shrinking = try #require(fixture.presenter.petAnchor(on: displayID, for: layout, configuration: config))
        #expect(shrinking.animation == ZislaMotion.islandRecycle)

        fixture.settings.settings.mediaCompactStyle = .detailed
        fixture.presenter.setStatusIcons([])
        fixture.resizeClock.advance()
        for _ in 0..<10 { await Task.yield() }
        let regrown = try #require(fixture.presenter.petAnchor(on: displayID, for: layout, configuration: config))
        #expect(regrown.targetCompactFrame.width == wide.width)
        #expect(regrown.animation == ZislaMotion.islandReveal)
    }

    @Test(arguments: [
        (IslandLayoutStyle.notch, IslandEdge.top, LayoutDirection.leftToRight),
        (.notch, .top, .rightToLeft),
        (.pill, .top, .leftToRight),
        (.pill, .left, .leftToRight),
    ] as [(IslandLayoutStyle, IslandEdge, LayoutDirection)])
    func collapsedPetFollowsIntermediateBarFrameInsideUnionPanelAndHoldsPositionOnTighten(
        configuration: (IslandLayoutStyle, IslandEdge, LayoutDirection)
    ) throws {
        let (style, edge, direction) = configuration
        let sprite = PetSprite(image: try Self.solidSpriteImage(size: CGSize(width: 24, height: 24)))
        let screen = ScreenSnapshot(
            displayID: 42,
            frame: CGRect(x: 0, y: 0, width: 1_512, height: 982),
            visibleFrame: CGRect(x: 0, y: 0, width: 1_512, height: 950),
            safeAreaInsets: style == .notch ? ScreenInsets(top: 32) : ScreenInsets(),
            auxiliaryTopLeftArea: style == .notch ? CGRect(x: 0, y: 950, width: 716, height: 32) : nil,
            auxiliaryTopRightArea: style == .notch ? CGRect(x: 796, y: 950, width: 716, height: 32) : nil
        )
        let layout = ScreenLayoutEngine(configuration: ScreenLayoutConfiguration(
            layoutStyle: style,
            placement: IslandPlacement(mode: style == .pill ? .custom : .camera, edge: edge),
            pillSize: CGSize(width: 80, height: 32)
        )).layout(for: screen)
        let shortBar = layout.collapsedFrame
        let longBar: CGRect = if edge.isVertical {
            CGRect(x: shortBar.minX, y: shortBar.midY - 120, width: shortBar.width, height: 240)
        } else {
            CGRect(x: shortBar.midX - 180, y: shortBar.minY, width: 360, height: shortBar.height)
        }
        let unionBar = shortBar.union(longBar)
        let unionPanel = CollapsedPetLayout.frame(for: layout, compactBarFrame: unionBar)
        let shortPanel = CollapsedPetLayout.frame(for: layout, compactBarFrame: shortBar)
        let shortPet = try #require(CollapsedPetLayout.petFrame(for: layout, compactBarFrame: shortBar, side: .right))
        let longPet = try #require(CollapsedPetLayout.petFrame(for: layout, compactBarFrame: longBar, side: .right))

        func makeView(bar: CGRect, panel: CGRect, side: PetSide = .right, animation: Animation?) -> some View {
            CollapsedPetView.petContent(
                sprite: sprite,
                behavior: PetBehaviorController(),
                layout: layout,
                compactBarFrame: bar,
                panelFrame: panel,
                side: side,
                frameAnimation: animation
            )
            .frame(width: panel.width, height: panel.height)
            .background(.white)
            .environment(\.layoutDirection, direction)
            .environment(\._accessibilityReduceMotion, true)
        }

        let window = NSWindow(contentRect: unionPanel, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.contentView = nil; window.close() }
        let host = NSHostingView(rootView: makeView(bar: longBar, panel: unionPanel, animation: nil))
        host.sizingOptions = []
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        let initialBitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: initialBitmap)

        // Animate shrink from longBar to shortBar inside the union canvas using a deterministic half-way curve.
        host.rootView = makeView(bar: shortBar, panel: unionPanel, animation: Animation(FrozenHalfProgress()))
        let expectedMid = CGRect(
            x: (longPet.minX + shortPet.minX) / 2,
            y: (longPet.minY + shortPet.minY) / 2,
            width: shortPet.width,
            height: shortPet.height
        )
        var rendered = CGRect.null
        let deadline = Date().addingTimeInterval(1)
        repeat {
            RunLoop.main.run(mode: .default, before: min(deadline, Date().addingTimeInterval(1.0 / 120)))
            host.layoutSubtreeIfNeeded()
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            rendered = try Self.redBounds(in: bitmap, panel: unionPanel)
        } while (abs(rendered.midX - expectedMid.midX) > 1.5 || abs(rendered.midY - expectedMid.midY) > 1.5)
            && Date() < deadline

        #expect(abs(rendered.midX - expectedMid.midX) <= 1.5 && abs(rendered.midY - expectedMid.midY) <= 1.5,
                "The pet must animate smoothly through the midpoint beside the resizing island instead of snapping")
        #expect(!window.isVisible)

        // Start a fresh settled host inside unionPanel, tighten to shortPanel, and verify physical position stays fixed.
        let settleWindow = NSWindow(contentRect: unionPanel, styleMask: [.borderless], backing: .buffered, defer: false)
        settleWindow.isReleasedWhenClosed = false
        defer { settleWindow.contentView = nil; settleWindow.close() }
        let settleHost = NSHostingView(rootView: makeView(bar: shortBar, panel: unionPanel, animation: nil))
        settleHost.sizingOptions = []
        settleWindow.contentView = settleHost
        settleHost.layoutSubtreeIfNeeded()
        settleWindow.setFrame(shortPanel, display: true)
        settleHost.rootView = makeView(bar: shortBar, panel: shortPanel, animation: nil)
        settleHost.layoutSubtreeIfNeeded()
        let settledBitmap = try #require(settleHost.bitmapImageRepForCachingDisplay(in: settleHost.bounds))
        settleHost.cacheDisplay(in: settleHost.bounds, to: settledBitmap)
        let settledBounds = try Self.redBounds(in: settledBitmap, panel: shortPanel)
        #expect(abs(settledBounds.midX - shortPet.midX) <= 1.5 && abs(settledBounds.midY - shortPet.midY) <= 1.5,
                "Tightening the pet panel must preserve the pet's physical screen position")

        // Switching petSide without changing compactBarFrame must not trigger the resize animation.
        let leftPet = try #require(CollapsedPetLayout.petFrame(for: layout, compactBarFrame: shortBar, side: .left))
        settleHost.rootView = makeView(bar: shortBar, panel: shortPanel, side: .left, animation: Animation(FrozenHalfProgress()))
        RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.05))
        settleHost.layoutSubtreeIfNeeded()
        let flippedBitmap = try #require(settleHost.bitmapImageRepForCachingDisplay(in: settleHost.bounds))
        settleHost.cacheDisplay(in: settleHost.bounds, to: flippedBitmap)
        let flippedBounds = try Self.redBounds(in: flippedBitmap, panel: shortPanel)
        #expect(abs(flippedBounds.midX - leftPet.midX) <= 1.5 && abs(flippedBounds.midY - leftPet.midY) <= 1.5,
                "Changing petSide must snap directly to the opposite end instead of sliding through the island")
        #expect(!settleWindow.isVisible)
    }

    private static func solidSpriteImage(size: CGSize) throws -> NSImage {
        let context = try #require(CGContext(
            data: nil,
            width: Int(size.width),
            height: Int(size.height),
            bitsPerComponent: 8,
            bytesPerRow: Int(size.width) * 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(NSColor.red.cgColor)
        context.fill(CGRect(origin: .zero, size: size))
        return NSImage(cgImage: try #require(context.makeImage()), size: size)
    }

    private static func redBounds(in bitmap: NSBitmapImageRep, panel: CGRect) throws -> CGRect {
        let pixelWidth = panel.width / CGFloat(bitmap.pixelsWide)
        let pixelHeight = panel.height / CGFloat(bitmap.pixelsHigh)
        var bounds = CGRect.null
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                let color = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                if color.redComponent > 0.7 && color.greenComponent < 0.3 && color.blueComponent < 0.3 {
                    bounds = bounds.union(CGRect(
                        x: panel.minX + CGFloat(x) * pixelWidth,
                        y: panel.minY + panel.height - CGFloat(y + 1) * pixelHeight,
                        width: pixelWidth,
                        height: pixelHeight
                    ))
                }
            }
        }
        return bounds
    }

    private struct FrozenHalfProgress: CustomAnimation {
        func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
            value.scaled(by: 0.5)
        }
    }

    @MainActor
    private final class Fixture {
        let suiteName = "Zisla.CollapsedPetFollowTests.\(UUID().uuidString)"
        let defaults: UserDefaults
        let queue = SideNoticeQueue()
        let sweep = AIResultSweepController()
        let media = NowPlayingService()
        let downloads = BrowserDownloadMonitor()
        let settings: FeatureSettingsStore
        let language: AppLanguageStore
        let resizeClock = ResizeClock()
        var reducesMotion = false
        var date = Date(timeIntervalSince1970: 1_700_000_000)
        var screen: ScreenSnapshot
        lazy var presenter = SideNoticePresenter(
            queue: queue,
            resultSweep: sweep,
            media: media,
            pomodoro: PomodoroService(notificationRequestHandler: { _ in }, defaults: defaults),
            browserDownloads: downloads,
            settingsStore: settings,
            languageStore: language,
            isScreenLocked: true,
            now: { [unowned self] in date },
            reduceMotion: { [unowned self] in reducesMotion },
            waitForCompactResize: { [resizeClock] in try await resizeClock.wait(for: $0) },
            screenSnapshotProvider: { [unowned self] in [screen] }
        )

        init(screen: ScreenSnapshot, style: IslandLayoutStyle, placement: IslandPlacement) throws {
            self.screen = screen
            defaults = try #require(UserDefaults(suiteName: suiteName))
            settings = FeatureSettingsStore(defaults: defaults)
            language = AppLanguageStore(defaults: defaults)
            settings.settings.islandLayoutStyle = style
            settings.settings.islandPlacement = placement
            settings.settings.sideNoticesEnabled = true
            settings.settings.islandShowMoreInformation = false
        }

        func publishDetailedMedia() {
            media.publishSnapshot(NowPlayingSnapshot(
                title: "Song",
                artist: "Artist",
                album: nil,
                artworkData: nil,
                duration: 60,
                elapsedTime: 0,
                timestamp: date,
                isPlaying: true,
                lyrics: SyncedLyrics(lines: [.init(time: 0, text: "Lyric")])
            ))
        }

        func activeHost() throws -> NSHostingView<AppLanguageEnvironment<CompactStatusBarView>> {
            try #require(NSApplication.shared.windows.compactMap {
                $0.contentView as? NSHostingView<AppLanguageEnvironment<CompactStatusBarView>>
            }.first { $0.rootView.content.settingsStore === settings })
        }

        func close() {
            presenter.stop()
            resizeClock.advance()
            queue.removeAll()
            sweep.cancel()
            settings.flushPendingChanges()
            defaults.removePersistentDomain(forName: suiteName)
        }
    }

    @MainActor
    private final class ResizeClock {
        var waiters: [CheckedContinuation<Void, Error>] = []
        var expectedDelay = ZislaMotion.islandRecycleSettleDelay

        func wait(for duration: Duration) async throws {
            try Task.checkCancellation()
            #expect(duration == expectedDelay)
            try await withCheckedThrowingContinuation { waiters.append($0) }
        }

        func advance() {
            let pending = waiters
            waiters.removeAll()
            for waiter in pending { waiter.resume() }
        }

        func waitForPendingResize() async throws {
            let deadline = ContinuousClock.now + .seconds(1)
            while waiters.isEmpty && ContinuousClock.now < deadline { await Task.yield() }
            try #require(!waiters.isEmpty, "The resize must wait until the visible animation has settled")
        }

        func finishPendingResize() async throws {
            try await waitForPendingResize()
            advance()
            for _ in 0..<10 { await Task.yield() }
        }
    }
}
