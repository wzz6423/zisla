import AppKit
import Foundation
import SwiftUI
import Testing
import ZislaCore
import ZislaKit
@testable import Zisla

/// The island used to blink out of existence: the reveal mask animated back into the pill while the
/// surface's opacity snapped to zero in the same frame, so nobody ever saw the fold. These tests pin
/// the two halves of the recycle to the same clock.
@Suite(.serialized)
struct IslandRecycleAnimationTests {
    @Test
    func theFoldAndTheDissolveShareOneClock() {
        // Equal durations are the whole point: a dissolve that outruns the fold reads as a blink,
        // one that lags leaves a ghost pill sitting on the notch. The expand reveal shares the
        // same duration as the fold so growing and shrinking feel symmetric; only the fold keeps
        // its bounce-free ease.
        #expect(ZislaMotion.islandRecycle == .smooth(duration: 0.28))
        #expect(ZislaMotion.islandRecycleFade == .easeIn(duration: 0.28))
        #expect(ZislaMotion.islandReveal == .snappy(duration: 0.28, extraBounce: 0.05))
    }

    @Test
    func quickNoteClipboardAssistantWaitsUntilTheFoldSettles() {
        #expect(ZislaMotion.islandRecycleSettleDelay == .milliseconds(340))
    }

    @Test(arguments: [
        (false, false, false, false), (false, false, false, true),
        (false, false, true, false), (false, false, true, true),
        (false, true, false, false), (false, true, false, true),
        (false, true, true, false), (false, true, true, true),
        (true, false, false, false), (true, false, false, true),
        (true, false, true, false), (true, false, true, true),
        (true, true, false, false), (true, true, false, true),
        (true, true, true, false), (true, true, true, true),
    ])
    func expandedPetStaysMountedOnlyDuringAnimatedCollapse(_ scenario: (Bool, Bool, Bool, Bool)) {
        let (wasCollapsed, isCollapsed, reduceMotion, isToolPresented) = scenario
        #expect(
            IslandRootView.keepsExpandedPetDuringRecycle(
                wasCollapsed: wasCollapsed,
                isCollapsed: isCollapsed,
                petEnabled: true,
                reduceMotion: reduceMotion,
                isToolPresented: isToolPresented
            ) == (!wasCollapsed && isCollapsed && !reduceMotion && !isToolPresented)
        )
    }

    @Test(arguments: [PetSide.left, .right])
    func expandedPetRecycleOffsetEndsAtItsCollapsedNotchSlot(side: PetSide) throws {
        let screen = ScreenSnapshot(
            displayID: 7,
            frame: CGRect(x: 0, y: 0, width: 1_512, height: 982),
            visibleFrame: CGRect(x: 0, y: 0, width: 1_512, height: 950),
            safeAreaInsets: ScreenInsets(top: 32),
            auxiliaryTopLeftArea: CGRect(x: 0, y: 950, width: 716, height: 32),
            auxiliaryTopRightArea: CGRect(x: 796, y: 950, width: 716, height: 32)
        )
        let surfaceSize = CGSize(width: 776, height: 340)
        let panelSize = ExpandedPetLayout.panelSize(for: surfaceSize, includesPet: true)
        let panelCenterOffsetX = (panelSize.width - surfaceSize.width) / 2
            * (side == .right ? 1 : -1)
        let layout = ScreenLayoutEngine(configuration: ScreenLayoutConfiguration(
            expandedSize: panelSize, expandedCenterOffsetX: panelCenterOffsetX, layoutStyle: .notch
        )).layout(for: screen)
        let aspectRatio = CGFloat(182) / 136
        let pet = try #require(CollapsedPetLayout.petFrame(for: layout, petAspectRatio: aspectRatio, side: side))
        let offset = try #require(IslandRootView.expandedPetRecycleOffset(
            layout: layout, panelSize: panelSize, side: side,
            petAspectRatio: aspectRatio
        ))
        let start = CGPoint(
            x: side == .right ? panelSize.width - ExpandedPetLayout.outerInset - ExpandedPetLayout.size / 2
                : ExpandedPetLayout.outerInset + ExpandedPetLayout.size / 2,
            y: ExpandedPetLayout.topInset + ExpandedPetLayout.size / 2
        )
        #expect(abs(start.x + offset.width - (pet.midX - layout.expandedFrame.minX)) < 0.001)
        #expect(abs(start.y + offset.height - (layout.expandedFrame.maxY - pet.midY)) < 0.001)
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
    @available(macOS 26.0, *)
    func compactFoldKeepsTheOriginalClearShellAndMaskRadiusUntilRelease() async throws {
        let fixture = SurfaceMotionFixture(isCollapsed: false, layoutStyle: .pill, compactGlass: true)
        defer { fixture.close() }
        func shells(_ view: NSView) -> [NSGlassEffectView] {
            if let glass = view as? NSGlassEffectView { return [glass] }
            return view.subviews.flatMap { shells($0) }
        }
        await fixture.drain()
        let original = try #require(shells(fixture.host).first)
        #expect(original.style == .clear)
        #expect(original.cornerRadius == VoiceRecordingIslandGeometry.bottomCornerRadius)

        fixture.input.isCollapsed = true
        await fixture.drain()

        #expect(shells(fixture.host) == [original])
        #expect(original.cornerRadius == VoiceRecordingIslandGeometry.bottomCornerRadius)
        // At half progress the pill starts at (40, 0). This pixel is inside a 13pt corner but outside a 23pt one.
        #expect(try fixture.alpha(x: 45, y: 5) > 0.9)
        await fixture.releaseGate.release()
        await fixture.drain()
        #expect(shells(fixture.host).isEmpty)
        #expect(!fixture.window.isVisible)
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
        let compactGlass: Bool
        private let collapsedSize = CGSize(width: 80, height: 24)
        private let expandedSize = CGSize(width: 240, height: 160)

        var body: some View {
            ZStack(alignment: .top) {
                IslandSurface(
                    isCollapsed: input.isCollapsed,
                    collapsedSize: collapsedSize,
                    expandedSize: expandedSize,
                    visualStyle: compactGlass ? .transparent : .frosted,
                    notchBackground: .black,
                    usesCompactGlassSurface: compactGlass && !input.isCollapsed,
                    layoutStyle: layoutStyle,
                    collapsedFrame: CGRect(x: 80, y: 0, width: 80, height: 24),
                    revealAnimation: Animation(FrozenProgress(progress: 0.5)),
                    recycleAnimation: Animation(FrozenProgress(progress: 0.5)),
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
            .environment(\._accessibilityReduceTransparency, !compactGlass)
        }
    }

    @MainActor
    private final class SurfaceMotionFixture {
        let input: Input
        let releaseGate = ReleaseGate()
        let host: NSHostingView<SurfaceHarness>
        let window: NSWindow

        init(isCollapsed: Bool, layoutStyle: IslandLayoutStyle, reduceMotion: Bool = false, compactGlass: Bool = false) {
            _ = NSApplication.shared
            input = Input(isCollapsed: isCollapsed, reduceMotion: reduceMotion)
            host = NSHostingView(rootView: SurfaceHarness(
                input: input, layoutStyle: layoutStyle, releaseGate: releaseGate, compactGlass: compactGlass
            ))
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
