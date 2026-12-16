import AppKit
import Foundation
import SwiftUI
import Testing
import ZislaCore
import ZislaKit
@testable import Zisla

@Suite(.serialized)
struct IslandRecycleAnimationTests {
    @Test
    func twiceTheCornerTravelTakesTwiceAsLongInBothDirections() {
        let pill = CGRect(x: 0, y: 0, width: 80, height: 24)
        let small = CGRect(x: 0, y: 0, width: 230, height: 224)
        let large = CGRect(x: 0, y: 0, width: 380, height: 424)
        let short = IslandTransitionTiming(from: pill, to: small)
        let long = IslandTransitionTiming(from: pill, to: large)
        #expect(abs(short.duration - 1.0 / 12) < 0.000_001)
        #expect(long.duration == 2 * short.duration)
        #expect(IslandTransitionTiming(from: large, to: pill).duration == long.duration)
        #expect(IslandTransitionTiming(from: pill, to: pill).duration == 0)
    }

    @Test
    func anOffCenterPillAllowsTimeForTheLongerEdgeToTravel() {
        let surface = CGRect(x: 0, y: 0, width: 900, height: 700)
        let pill = CGRect(x: 0, y: 0, width: 120, height: 32)
        let offCenter = IslandTransitionTiming(from: pill, to: surface)
        let centered = IslandTransitionTiming(from: pill.offsetBy(dx: 390, dy: 0), to: surface)
        #expect(offCenter.duration > centered.duration)
        #expect(offCenter.settleDelay > .seconds(offCenter.duration))
        #expect(centered.settleDelay > .seconds(centered.duration))
    }

    @Test(arguments: [IslandLayoutStyle.notch, .pill])
    @MainActor
    func expandingAnimatesTheRevealMaskThroughAnIntermediateFrame(layoutStyle: IslandLayoutStyle) async throws {
        let fixture = SurfaceMotionFixture(isCollapsed: true, layoutStyle: layoutStyle)
        defer { fixture.close() }
        await fixture.drain()
        #expect(try fixture.alpha(x: 120, y: 12) > 0.95)
        #expect(try fixture.alpha(x: 120, y: 130) < 0.05)

        fixture.input.isCollapsed = false
        await fixture.drain()

        // At progress = 0.5 between 80x24 and 240x160, the mask spans x in [40, 200] and y in [0, 92].
        #expect(try fixture.alpha(x: 120, y: 65) > 0.9,
                "Expanding must reveal the intermediate area of the surface")
        #expect(try fixture.alpha(x: 120, y: 130) < 0.05,
                "Expanding must not snap directly to the full expanded height")
        #expect(try fixture.alpha(x: 15, y: 65) < 0.05,
                "Expanding must not snap directly to the full expanded width")
        #expect(!fixture.window.isVisible)
    }

    @Test(arguments: [IslandLayoutStyle.notch, .pill])
    @MainActor
    func collapsingAnimatesTheRecycleMaskThroughAnIntermediateFrame(layoutStyle: IslandLayoutStyle) async throws {
        let fixture = SurfaceMotionFixture(isCollapsed: false, layoutStyle: layoutStyle)
        defer { fixture.close() }
        await fixture.drain()
        #expect(try fixture.alpha(x: 120, y: 130) > 0.95)

        fixture.input.isCollapsed = true
        await fixture.drain()

        // At progress = 0.5 between 240x160 and 80x24, the mask spans x in [40, 200] and y in [0, 92].
        #expect(try fixture.alpha(x: 120, y: 65) > 0.9,
                "Collapsing must keep the intermediate region visible instead of snapping shut")
        #expect(try fixture.alpha(x: 120, y: 130) < 0.05,
                "Collapsing must fold past the expanded bottom edge at the midpoint")
        #expect(!fixture.window.isVisible)
        await fixture.releaseGate.release()
        await fixture.drain()
    }

    @Test
    @MainActor
    func reduceMotionExpandsAndCollapsesWithoutIntermediateMaskFrames() async throws {
        let fixture = SurfaceMotionFixture(isCollapsed: true, layoutStyle: .notch, reduceMotion: true)
        defer { fixture.close() }
        await fixture.drain()
        #expect(try fixture.alpha(x: 120, y: 130) < 0.05)

        fixture.input.isCollapsed = false
        await fixture.drain()
        #expect(try fixture.alpha(x: 120, y: 130) > 0.95)

        fixture.input.isCollapsed = true
        await fixture.drain()
        #expect(try fixture.alpha(x: 120, y: 65) < 0.05)
        #expect(!fixture.window.isVisible)
    }

    private final class Input: ObservableObject {
        @Published var isCollapsed: Bool
        @Published var reduceMotion: Bool

        init(isCollapsed: Bool, reduceMotion: Bool) {
            self.isCollapsed = isCollapsed
            self.reduceMotion = reduceMotion
        }
    }

    private struct FrozenProgress: CustomAnimation {
        var progress: Double = 0.5
        func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
            progress >= 1 ? nil : value.scaled(by: progress)
        }
    }

    private struct SurfaceHarness: View {
        @ObservedObject var input: Input
        let layoutStyle: IslandLayoutStyle
        let releaseGate: ReleaseGate
        private let collapsedSize = CGSize(width: 80, height: 24)
        private let expandedSize = CGSize(width: 240, height: 160)

        var body: some View {
            ZStack(alignment: .top) {
                IslandSurface(
                    isCollapsed: input.isCollapsed,
                    collapsedSize: collapsedSize,
                    expandedSize: expandedSize,
                    notchBackground: .black,
                    layoutStyle: layoutStyle,
                    collapsedFrame: CGRect(x: 80, y: 0, width: 80, height: 24),
                    usesDistanceBasedTiming: true,
                    transitionAnimation: Animation(FrozenProgress(progress: 0.5)),
                    materialReleaseWait: { await releaseGate.wait() }
                ) {
                    if !input.isCollapsed {
                        Color(.sRGB, red: 0.2, green: 0.4, blue: 0.9, opacity: 1)
                            .frame(width: expandedSize.width, height: expandedSize.height)
                    }
                }
                .modifier(IslandSurfacePlacement(
                    surfaceSize: expandedSize,
                    panelSize: expandedSize,
                    alignment: .top,
                    offsetX: 0
                ))
            }
            .transaction { transaction in
                if input.isCollapsed {
                    transaction.animation = nil
                }
            }
            .frame(width: expandedSize.width, height: expandedSize.height, alignment: .top)
            .environment(\._accessibilityReduceMotion, input.reduceMotion)
            .environment(\._accessibilityReduceTransparency, true)
        }
    }

    @MainActor
    private final class SurfaceMotionFixture {
        let input: Input
        let releaseGate = ReleaseGate()
        let host: NSHostingView<SurfaceHarness>
        let window: NSWindow

        init(isCollapsed: Bool, layoutStyle: IslandLayoutStyle, reduceMotion: Bool = false) {
            _ = NSApplication.shared
            input = Input(isCollapsed: isCollapsed, reduceMotion: reduceMotion)
            host = NSHostingView(rootView: SurfaceHarness(input: input, layoutStyle: layoutStyle, releaseGate: releaseGate))
            host.sizingOptions = []
            window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 240, height: 160),
                              styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
        }

        func close() {
            Task { await releaseGate.release() }
            window.contentView = nil
            window.close()
        }

        func drain() async {
            for _ in 0..<12 {
                host.layoutSubtreeIfNeeded()
                await withCheckedContinuation { continuation in
                    DispatchQueue.main.async { continuation.resume() }
                }
            }
            host.layoutSubtreeIfNeeded()
        }

        func alpha(x: CGFloat, y: CGFloat) throws -> CGFloat {
            host.layoutSubtreeIfNeeded()
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let scale = CGFloat(bitmap.pixelsWide) / host.bounds.width
            let bitmapY = host.isFlipped ? y : host.bounds.height - y
            return try #require(bitmap.colorAt(x: Int(x * scale), y: Int(bitmapY * scale))).alphaComponent
        }
    }

    private actor ReleaseGate {
        private var released = false
        private var waiters: [CheckedContinuation<Void, Never>] = []

        func wait() async {
            guard !released else { return }
            await withCheckedContinuation { continuation in
                waiters.append(continuation)
            }
        }

        func release() {
            guard !released else { return }
            released = true
            let pending = waiters
            waiters.removeAll()
            for waiter in pending {
                waiter.resume()
            }
        }
    }
}
