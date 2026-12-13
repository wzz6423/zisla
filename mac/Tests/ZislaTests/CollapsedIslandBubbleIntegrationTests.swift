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
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let scale = CGFloat(bitmap.pixelsWide) / canvas.width
        let capsule = IslandBubbleMorph(side: side, mainSize: main.size, width: bubble.width, progress: 0.72)
            .capsule.offsetBy(dx: main.minX, dy: 0)
        for point in [CGPoint(x: capsule.midX, y: capsule.minY + 0.75),
                      CGPoint(x: capsule.minX + 0.75, y: capsule.midY),
                      CGPoint(x: capsule.maxX - 0.75, y: capsule.midY)] {
            let fill = try #require(bitmap.colorAt(x: Int(point.x * scale), y: Int(point.y * scale))?.usingColorSpace(.sRGB))
            #expect(fill.redComponent < 0.3 && fill.greenComponent < 0.3 && fill.blueComponent < 0.3,
                    "The intermediate capsule must keep its solid background while the bridge animates")
        }
        #expect(!window.isVisible)
    }

    private struct SampledBubbleAnimation: CustomAnimation {
        let fraction: Double

        func animate<Value: VectorArithmetic>(value: Value, time: TimeInterval, context: inout AnimationContext<Value>) -> Value? {
            value.scaled(by: fraction)
        }
    }

    @Test(arguments: [NoticeSide.left, .right],
          [(IslandNotchBackground.black, false), (.frosted, false), (.liquidGlass, false),
           (.frosted, true), (.liquidGlass, true)] as [(IslandNotchBackground, Bool)])
    func quotaCapsulePaintsItsSurfaceOutsideTheMainNotchInATransparentPanel(
        side: NoticeSide, configuration: (IslandNotchBackground, Bool)
    ) async throws {
        let (style, reduceTransparency) = configuration
        let screen = ScreenSnapshot(displayID: 7, frame: CGRect(x: 20_000, y: 0, width: 1512, height: 982),
                                    visibleFrame: CGRect(x: 20_000, y: 0, width: 1512, height: 950),
                                    safeAreaInsets: ScreenInsets(top: 32),
                                    auxiliaryTopLeftArea: CGRect(x: 20_000, y: 950, width: 716, height: 32),
                                    auxiliaryTopRightArea: CGRect(x: 20_796, y: 950, width: 716, height: 32))
        let fixture = try StatusIconDestinationIntegrationTests.IconFixture(edge: .top, screen: screen)
        defer { fixture.close() }
        fixture.reducesMotion = true
        fixture.settings.settings.islandLayoutStyle = .notch
        fixture.settings.settings.islandPlacement = IslandPlacement(mode: .camera)
        fixture.settings.settings.collapsedIslandBubblesEnabled = true
        fixture.settings.settings.sideNoticesEnabled = true
        fixture.settings.settings.aiAccountBalanceCompactStyle = .compact
        fixture.settings.settings.islandNotchBackground = style
        for provider in [AIProvider.codex, .claude, .gemini] {
            fixture.queue.enqueue(IslandNotice(id: "ai-active-\(provider.rawValue)-surface", title: provider.rawValue),
                                  expiresAfter: nil)
        }
        let notice = IslandNotice(id: AIAccountBalanceNoticeController.pinnedID, title: "Quota", side: side,
                                  metadata: ["quotaProviderID": "gpt", "quotaRemainingFraction": "1",
                                             "quotaLine0": "5h 100%"])
        fixture.queue.enqueue(notice, expiresAfter: nil)
        let download = IslandNotice(id: "video-download-surface", title: "Download", side: side == .left ? .right : .left,
                                    progress: 0.5)
        fixture.queue.enqueue(download, expiresAfter: nil)
        fixture.presenter.setScreenLocked(false)
        let presentedHost = try #require(NSApp.windows.compactMap {
            $0.contentView as? NSHostingView<AppLanguageEnvironment<CompactStatusBarView>>
        }.first { $0.rootView.content.settingsStore === fixture.settings })
        let view = presentedHost.rootView.content
        #expect(view.displayState.compactBarCenterInset == 80)
        let layout = try #require(view.displayState.compactLayout)
        let bubble = try #require(view.displayState.bubbles.first { $0.id == notice.id })
        let downloadBubble = try #require(view.displayState.bubbles.first { $0.presentation.priority == .videoDownload })
        #expect(bubble.side == side && bubble.width == 24)
        #expect(downloadBubble.side != bubble.side && downloadBubble.width == 44)
        let canvas = layout.panelFrame
        let main = layout.frame
        let host: NSView
        let panel: NSWindow
        if reduceTransparency {
            let fallbackHost = NSHostingView(rootView: view.statusBarContent(at: Date(timeIntervalSince1970: 100))
                .environment(\._accessibilityReduceTransparency, true)
                .environment(\._accessibilityReduceMotion, true)
                .frame(width: canvas.width, height: canvas.height))
            fallbackHost.sizingOptions = []
            panel = NSWindow(contentRect: CGRect(origin: CGPoint(x: -100_000, y: -100_000), size: canvas.size),
                             styleMask: [.borderless], backing: .buffered, defer: false)
            panel.isReleasedWhenClosed = false
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.contentView = fallbackHost
            host = fallbackHost
        } else {
            panel = try #require(presentedHost.window as? IslandPanel)
            host = presentedHost
        }
        defer { if reduceTransparency { panel.close() } }
        for _ in 0..<3 { await Task.yield() }
        host.layoutSubtreeIfNeeded()
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let scale = CGFloat(bitmap.pixelsWide) / canvas.width
        func color(at point: CGPoint) throws -> NSColor {
            try #require(bitmap.colorAt(x: Int(point.x * scale), y: Int(point.y * scale))?.usingColorSpace(.sRGB))
        }
        let capsules = [bubble, downloadBubble].map { item in
            CGRect(x: item.side == .left ? main.minX - item.width - 6 - canvas.minX : main.maxX + 6 - canvas.minX,
                   y: (canvas.height - 24) / 2, width: item.width, height: 24)
        }
        for capsule in capsules {
            let surfacePoints = [CGPoint(x: capsule.midX, y: capsule.minY + 0.75),
                                 CGPoint(x: capsule.minX + 0.75, y: capsule.midY),
                                 CGPoint(x: capsule.maxX - 0.75, y: capsule.midY)]
            for point in surfacePoints {
                let fill = try color(at: point)
                #expect(fill.alphaComponent > 0.7,
                        "Real presenter capsules must paint their surfaces outside the main island at \(point)")
            }
            let background = try color(at: CGPoint(x: capsule.midX, y: capsule.maxY - 0.75))
            if reduceTransparency || style == .black {
                #expect(background.redComponent < 0.1 && background.greenComponent < 0.1 && background.blueComponent < 0.1)
            }
        }
        let quotaCapsule = capsules[0]
        let mainEdge = side == .left ? main.minX - canvas.minX : main.maxX - canvas.minX
        let capsuleEdge = side == .left ? quotaCapsule.maxX : quotaCapsule.minX
        #expect(try color(at: CGPoint(x: (mainEdge + capsuleEdge) / 2, y: quotaCapsule.midY)).alphaComponent < 0.1,
                "The resting capsule must retain its transparent six-point separation")
        #expect(try color(at: CGPoint(x: quotaCapsule.minX + 0.5, y: quotaCapsule.minY + 0.5)).alphaComponent < 0.1,
                "The quota background must retain its capsule corners")
        var ringBounds = CGRect.null
        var providerBounds = CGRect.null
        var outsideCapsule = 0
        let mainInCanvas = main.offsetBy(dx: -canvas.minX, dy: -canvas.minY)
        for row in 0..<bitmap.pixelsHigh {
            for column in 0..<bitmap.pixelsWide {
                let point = CGPoint(x: (CGFloat(column) + 0.5) / scale, y: (CGFloat(row) + 0.5) / scale)
                guard !mainInCanvas.contains(point) else { continue }
                let pixel = try #require(bitmap.colorAt(x: column, y: row)?.usingColorSpace(.sRGB))
                guard pixel.alphaComponent > 0.5 else { continue }
                let green = pixel.greenComponent > 0.45 && pixel.greenComponent > pixel.redComponent * 1.4
                    && pixel.greenComponent > pixel.blueComponent * 1.15
                let white = min(pixel.redComponent, pixel.greenComponent, pixel.blueComponent) > 0.65
                guard green || white else { continue }
                if !capsules.contains(where: { $0.contains(point) }) { outsideCapsule += 1 }
                let pixelFrame = CGRect(origin: point, size: CGSize(width: 1 / scale, height: 1 / scale))
                if green && quotaCapsule.contains(point) { ringBounds = ringBounds.union(pixelFrame) }
                if white, hypot(point.x - quotaCapsule.midX, point.y - quotaCapsule.midY) < 6 {
                    providerBounds = providerBounds.union(pixelFrame)
                }
            }
        }
        #expect(outsideCapsule == 0, "Quota pixels must stay inside their capsule instead of inheriting the full-panel proposal")
        #expect(!ringBounds.isNull && ringBounds.width > 16 && ringBounds.height > 16,
                "The real quota ring must remain visible on the transparent panel")
        #expect(!providerBounds.isNull && providerBounds.width > 3 && providerBounds.height > 3,
                "The real provider glyph must remain visible inside the quota ring")
        for bounds in [ringBounds, providerBounds] where !bounds.isNull {
            #expect(abs(bounds.midX - quotaCapsule.midX) < 1 && abs(bounds.midY - quotaCapsule.midY) < 1,
                    "The quota ring, provider glyph and capsule background must share one center: \(bounds) vs \(quotaCapsule)")
        }
        #expect(!panel.isKeyWindow && !panel.isOpaque && panel.backgroundColor == .clear)
        #expect(NSScreen.screens.allSatisfy { !$0.frame.intersects(panel.frame) },
                "The presenter fixture must stay outside the user's displays")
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
        let panel = try #require(host.window as? IslandPanel)
        #expect(panel.frame == occupied.integral,
                "The SkyLight compact bar must stay bounded to the occupied island frame so it never blocks the macOS menu bar")
        #expect(panel.frame.minX > fixture.screen.frame.minX + 100)
        #expect(panel.frame.maxX < fixture.screen.frame.maxX - 100)
        #expect(panel.avoidsAppActivation)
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

    @Test func downloadOutlineFillsClockwiseFromTheLeft() async throws {
        let fixture = try StatusIconDestinationIntegrationTests.IconFixture(edge: .top)
        defer { fixture.close() }
        let renderer = StatusIconDestinationIntegrationTests()
        func render(progress: Double) async throws -> (pixels: Int, edges: Edge.Set) {
            let notice = IslandNotice(id: "video-download-render", title: "Download", progress: progress)
            let presentation = CompactPillStatusPresentation(priority: .videoDownload, notice: notice, text: "")
            let item = CollapsedIslandBubbles.Item(id: notice.id, presentation: presentation,
                                                   side: .right, count: 3, width: 44)
            let bitmap = try await renderer.renderOffscreen(
                CollapsedIslandBubbleView(item: item, settings: .default, queue: fixture.queue),
                size: CGSize(width: 44, height: 24)
            )
            let midX = bitmap.pixelsWide / 2
            let midY = bitmap.pixelsHigh / 2
            var edges: Edge.Set = []
            var pixels = 0
            for row in 0..<bitmap.pixelsHigh {
                for column in 0..<bitmap.pixelsWide {
                    let color = try #require(bitmap.colorAt(x: column, y: row)?.usingColorSpace(.sRGB))
                    guard color.greenComponent > color.redComponent + 0.15,
                          color.greenComponent > color.blueComponent + 0.1 else { continue }
                    pixels += 1
                    if abs(row - midY) <= 1 { edges.insert(column < midX ? .leading : .trailing) }
                    if abs(column - midX) <= 1 { edges.insert(row < midY ? .top : .bottom) }
                }
            }
            return (pixels, edges)
        }
        let empty = try await render(progress: 0)
        let start = try await render(progress: 0.05)
        let quarter = try await render(progress: 0.25)
        let half = try await render(progress: 0.5)
        let threeQuarters = try await render(progress: 0.75)
        let full = try await render(progress: 1)
        #expect(empty.pixels == 0)
        #expect(start.edges == .leading)
        #expect(quarter.edges == [.leading, .top])
        #expect(half.edges == [.leading, .top, .trailing])
        #expect(threeQuarters.edges == .all)
        #expect(full.edges == .all)
        #expect(half.pixels > 10 && threeQuarters.pixels > half.pixels && full.pixels > threeQuarters.pixels)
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
        let downloadEnvironment = ["ZISLA_DEBUG_DOWNLOAD_PROGRESS": mode]
        #expect(CollapsedIslandBubbleDebug.enabledMode(environment: downloadEnvironment, isDebugBuild: false) == nil)
        #expect(CollapsedIslandBubbleDebug.enabledMode(environment: downloadEnvironment, isDebugBuild: true)
            == (mode == "1" ? "download" : nil))
    }

    @Test func downloadPreviewRunsAloneWithoutMixingRealDownloads() throws {
        let environment = ["ZISLA_DEBUG_DOWNLOAD_PROGRESS": "1", "ZISLA_DEBUG_COLLAPSED_BUBBLES_LOOP": "1",
                           "ZISLA_DEBUG_COLLAPSED_BUBBLES": "detailed"]
        let mode = try #require(CollapsedIslandBubbleDebug.enabledMode(environment: environment, isDebugBuild: true))
        #expect(!CollapsedIslandBubbleDebug.loopEnabled(environment: environment, isDebugBuild: true))
        let original = FeatureSettings(sideNoticesEnabled: false)
        let settings = CollapsedIslandBubbleDebug.settings(original, mode: mode)
        let media = IslandNotice(id: "media-active-preview", title: "Music")
        let real = IslandNotice(id: "browser-download-real", title: "File", progress: 0.8)
        let notices = CollapsedIslandBubbleDebug.notices([media, real], settings: settings, mode: mode)
        let bubbles = CollapsedIslandBubbles(notices: notices, settings: settings, browserDownloadCount: 4)
        #expect(bubbles.mainNotices == [media])
        #expect(bubbles.items.count == 1)
        let item = try #require(bubbles.items.first)
        #expect(item.count == 1 && item.presentation.notice == CollapsedIslandBubbleDebug.downloadPreview)
        #expect(CollapsedIslandBubbleDebug.notices([media, real], settings: settings, showBubbles: false, mode: mode) == [media])
        #expect(CollapsedIslandBubbleDebug.notices([media, real], settings: original, mode: nil, loops: false) == [media, real])
    }

    @Test func downloadPreviewFillsInFourSecondsAndHoldsTheCompletedOutlineForOneSecond() {
        let samples: [(TimeInterval, Double)] = [(-1, 0), (0, 0), (1, 0.25), (2, 0.5), (3, 0.75),
                                                 (4, 1), (4.9, 1), (5, 0), (6, 0.25)]
        for (elapsed, expected) in samples {
            #expect(CollapsedIslandBubbleDebug.downloadProgress(elapsed: elapsed) == expected)
        }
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
