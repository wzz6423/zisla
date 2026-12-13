import AppKit
import SwiftUI
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

@Suite(.serialized)
@MainActor
struct IslandToolDismissalAnimationTests {
    @Test
    func closingAToolCrossfadesIntoIslandContent() async throws {
        let fixture = Fixture(animation: Animation(FrozenProgress(progress: 0.5)))
        defer { fixture.close() }
        await fixture.drain()
        #expect(try fixture.color(x: 20).redComponent > 0.95)

        fixture.input.isToolPresented = false
        await fixture.drain()
        let outgoing = try fixture.color(x: 20)
        let incoming = try fixture.color(x: 108)
        #expect(outgoing.redComponent > 0.1 && outgoing.redComponent < 0.9
            && incoming.greenComponent > 0.1 && incoming.greenComponent < 0.9,
            "Both tool and island content must be visible during dismissal")
    }

    @Test
    func reduceMotionSwitchesToolContentWithoutAVisibleIntermediateFade() async throws {
        let fixture = Fixture(reduceMotion: true)
        defer { fixture.close() }
        await fixture.drain()

        fixture.input.isToolPresented = false
        await fixture.drain()
        #expect(try fixture.color(x: 108).greenComponent > 0.95)
        #expect(try fixture.color(x: 20).redComponent < 0.05)
    }

    @Test
    func completedTransitionShowsTheIslandContent() async throws {
        let fixture = Fixture(animation: Animation(FrozenProgress(progress: 1)))
        defer { fixture.close() }
        await fixture.drain()

        fixture.input.isToolPresented = false
        await fixture.drain()
        #expect(try fixture.color(x: 108).greenComponent > 0.95)
        #expect(try fixture.color(x: 20).redComponent < 0.05)
    }

    @Test
    func openingAToolKeepsItsExistingImmediatePresentation() async throws {
        let fixture = Fixture(animation: Animation(FrozenProgress(progress: 0.5)))
        defer { fixture.close() }
        fixture.input.isToolPresented = false
        await fixture.drain()

        fixture.input.isToolPresented = true
        await fixture.drain()
        #expect(try fixture.color(x: 20).redComponent > 0.95)
        #expect(try fixture.color(x: 108).greenComponent < 0.05)
    }

    @Test
    func completedFadeReleasesTheToolContent() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        await fixture.drain()

        fixture.input.isToolPresented = false
        try await fixture.waitUntil { fixture.visibleLayers == [false] }
        #expect(try fixture.color(x: 108).greenComponent > 0.95)
        #expect(try fixture.color(x: 20).redComponent < 0.05)
        #expect(!fixture.window.isVisible)
    }

    @Test
    func reopeningDuringDismissalShowsOnlyTheLatestTool() async throws {
        let fixture = Fixture()
        defer { fixture.close() }
        await fixture.drain()

        fixture.input.isToolPresented = false
        await fixture.drain()
        fixture.input.isToolPresented = true
        try await fixture.waitUntil { fixture.visibleLayers == [true] }
        #expect(try fixture.color(x: 20).redComponent > 0.95)
        #expect(try fixture.color(x: 108).greenComponent < 0.05)
        #expect(!fixture.window.isVisible)
    }

    @Test
    func notchContainerRemainsTopCenteredWhenPetSlotAlignmentReturns() {
        for petSide in [PetSide.left, .right] {
            let surfaceAlignment = IslandRootView.notchAlignment(
                petSide: petSide, usesCompactSurface: false
            )
            #expect(surfaceAlignment == (petSide == .right ? .topLeading : .topTrailing))
            #expect(IslandRootView.containerAlignment(
                layoutStyle: .notch, surfaceAlignment: surfaceAlignment
            ) == .top)
            #expect(IslandRootView.containerAlignment(
                layoutStyle: .pill, surfaceAlignment: surfaceAlignment
            ) == surfaceAlignment)
        }
    }

    @Test(arguments: [IslandModuleLayout.mirror, .teleprompter], [PetSide.left, .right])
    func closingEitherToolKeepsRoomForThePetAroundTheSameSurfaceCenter(
        tool: IslandModuleLayout, petSide: PetSide
    ) throws {
        let geometry = AppDelegate.expandedPanelGeometry(
            module: .toolbox, isMirrorPresented: false, isTeleprompterPresented: false,
            dashboardCardCount: 0, includesPet: true, petSide: petSide
        )
        #expect(geometry.size.width == 820, "A pet must reserve only its occupied side")
        for screenWidth: CGFloat in [844, 1512] {
            let screen = ScreenSnapshot(displayID: 1,
                                        frame: CGRect(x: -2000, y: 200, width: screenWidth, height: 982),
                                        visibleFrame: CGRect(x: -2000, y: 200, width: screenWidth, height: 950))
            let toolFrame = ScreenLayoutEngine(configuration: ScreenLayoutConfiguration(
                expandedSize: tool.panelSize
            )).layout(for: screen).expandedFrame
            for height in [tool.panelSize.height, geometry.size.height] {
                let layout = ScreenLayoutEngine(configuration: ScreenLayoutConfiguration(
                    expandedSize: CGSize(width: geometry.size.width, height: height),
                    expandedCenterOffsetX: geometry.centerOffsetX
                )).layout(for: screen)
                let notchOffset = layout.collapsedFrame.midX - layout.expandedFrame.midX
                let surfaceSize = IslandRootView.notchSurfaceSize(
                    IslandModuleLayout.toolbox.panelSize, panelWidth: layout.expandedFrame.width,
                    petSlotWidth: ExpandedPetLayout.sideSlotWidth,
                    petSide: petSide, notchCenterOffsetX: notchOffset
                )
                let surfaceCenter = layout.expandedFrame.midX + notchOffset
                #expect(surfaceCenter == toolFrame.midX,
                        "Tool and module surfaces must share the notch center on narrow and wide screens")
                #expect(layout.expandedFrame.width == geometry.size.width)
                #expect(layout.expandedFrame.minX >= screen.frame.minX + 12)
                #expect(layout.expandedFrame.maxX <= screen.frame.maxX - 12)
                #expect(layout.expandedFrame.maxY == toolFrame.maxY)
                #expect(surfaceCenter == layout.collapsedFrame.midX,
                        "The collapsed mask must reach the notch even when the window is clamped")
                if petSide == .right {
                    #expect(surfaceCenter + surfaceSize.width / 2
                        <= layout.expandedFrame.maxX - ExpandedPetLayout.sideSlotWidth)
                } else {
                    #expect(surfaceCenter - surfaceSize.width / 2
                        >= layout.expandedFrame.minX + ExpandedPetLayout.sideSlotWidth)
                }
                #expect(surfaceSize.width == (screenWidth == 844 ? 732 : 776))
            }
        }
    }

    @Test(arguments: [IslandModuleLayout.mirror, .teleprompter], [PetSide.left, .right])
    func resizingAToolKeepsItsCenterAtTheSampledMidpoint(tool: IslandModuleLayout, petSide: PetSide) throws {
        let input = GeometryInput(size: tool.panelSize)
        let host = NSHostingView(rootView: GeometryContent(input: input))
        host.sizingOptions = []
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 820, height: 644),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.contentView = nil; window.close() }
        func sample(until predicate: (CGFloat) -> Bool) throws -> (center: CGFloat, width: CGFloat) {
            let deadline = Date().addingTimeInterval(1)
            var center: CGFloat = 0
            var width: CGFloat = 0
            repeat {
                RunLoop.main.run(mode: .default, before: min(deadline, Date().addingTimeInterval(1.0 / 120)))
                host.layoutSubtreeIfNeeded()
                let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let scale = CGFloat(bitmap.pixelsWide) / host.bounds.width
                let visible = try (0..<bitmap.pixelsWide).filter { x in
                    let color = try #require(bitmap.colorAt(x: x, y: Int(20 * scale))?.usingColorSpace(.sRGB))
                    return color.redComponent > 0.9 && color.greenComponent > 0.9 && color.blueComponent > 0.9
                }
                let left = try #require(visible.first)
                let right = try #require(visible.last)
                center = CGFloat(left + right + 1) / (2 * scale)
                width = CGFloat(right - left + 1) / scale
            } while !predicate(width) && Date() < deadline
            return (center, width)
        }
        let initial = try sample { abs($0 - tool.panelSize.width) < 1 }
        try #require(abs(initial.width - tool.panelSize.width) < 1,
                     "The hidden renderer must draw the tool before its size changes")
        input.size = IslandModuleLayout.toolbox.panelSize
        input.offsetX = petSide == .right ? -22 : 22

        for direction in [LayoutDirection.leftToRight, .rightToLeft] {
            input.direction = direction
            let (center, width) = try sample {
                $0 > tool.panelSize.width && $0 < input.size.width
            }
            #expect(width > tool.panelSize.width && width < input.size.width,
                    "The sample must observe an intermediate width rather than the final frame")
            #expect(abs(center - input.offsetX - 410) < 1,
                    "The surface center and immediate window compensation must cancel throughout the resize")
        }
        #expect(!window.isVisible)
    }

    @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft], [PetSide.left, .right])
    func aClampedWindowStillFoldsIntoThePhysicalNotch(direction: LayoutDirection, petSide: PetSide) throws {
        let size = CGSize(width: 776, height: 100)
        let petOffset: CGFloat = petSide == .right ? 22 : -22
        for reduceTransparency in [false, true] {
            let renderer = ImageRenderer(content: IslandSurface(
                isCollapsed: true, collapsedSize: CGSize(width: 60, height: 24), expandedSize: size,
                notchBackground: .black, collapsedCenterOffsetX: -petOffset
            ) { Color.clear }
                .modifier(IslandSurfacePlacement(
                    surfaceSize: size, panelSize: CGSize(width: 820, height: size.height),
                    alignment: .top, offsetX: petOffset
                ))
                .environment(\.layoutDirection, direction)
                .environment(\._accessibilityReduceTransparency, reduceTransparency)
                .transaction { $0.disablesAnimations = true })
            renderer.scale = 1
            let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
            let visible = try (0..<bitmap.pixelsWide).filter {
                try #require(bitmap.colorAt(x: $0, y: 6)).alphaComponent > 0.95
            }
            let left = try #require(visible.first)
            let right = try #require(visible.last)
            #expect(CGFloat(left + right + 1) / 2 == 410,
                    "Clamping the panel must preserve the physical notch position in both writing directions")
            #expect(right - left + 1 == 60,
                    "The collapsed background must fill the mask without losing either edge")
        }
    }

    private final class GeometryInput: ObservableObject {
        @Published var size: CGSize
        @Published var offsetX: CGFloat = 0
        @Published var direction = LayoutDirection.leftToRight

        init(size: CGSize) { self.size = size }
    }

    private struct GeometryContent: View {
        @ObservedObject var input: GeometryInput

        var body: some View {
            Color.white
                .modifier(IslandSurfacePlacement(
                    surfaceSize: input.size,
                    panelSize: CGSize(width: 820, height: input.size.height),
                    alignment: .top,
                    offsetX: input.offsetX,
                    animation: Animation(FrozenProgress(progress: 0.5))
                ))
                .frame(width: 820, height: 644, alignment: .top)
                .environment(\.layoutDirection, input.direction)
        }
    }

    private final class Input: ObservableObject {
        @Published var isToolPresented = true
        let reduceMotion: Bool
        let animation: Animation

        init(reduceMotion: Bool, animation: Animation) {
            self.reduceMotion = reduceMotion
            self.animation = animation
        }
    }

    private struct Content: View {
        @ObservedObject var input: Input

        var body: some View {
            IslandToolContentTransition(
                isToolPresented: input.isToolPresented,
                animation: input.animation,
                toolContent: {
                    HStack(spacing: 0) {
                        Color(.sRGB, red: 1, green: 0, blue: 0).frame(width: 40)
                        Spacer(minLength: 0)
                    }
                    .frame(width: 128, height: 96)
                    .background(LayerProbe(isTool: true))
                },
                islandContent: {
                    HStack(spacing: 0) {
                        Spacer(minLength: 0)
                        Color(.sRGB, red: 0, green: 1, blue: 0).frame(width: 40)
                    }
                    .frame(width: 128, height: 96)
                    .background(LayerProbe(isTool: false))
                }
            )
            .modifier(IslandSurfacePlacement(
                surfaceSize: CGSize(width: 128, height: 96),
                panelSize: CGSize(width: 128, height: 96), alignment: .top, offsetX: 0
            ))
            .frame(width: 144, height: 96, alignment: .leading)
            .overlay(alignment: .trailing) {
                HStack(spacing: 0) {
                    Color(.sRGB, red: 1, green: 0, blue: 0).frame(width: 4)
                    Color(.sRGB, red: 0, green: 1, blue: 0).frame(width: 4)
                    Color(.sRGB, red: 0, green: 0, blue: 1).frame(width: 4)
                    Color.black.frame(width: 4)
                }
                .frame(height: 96)
            }
            .background(Color.black)
            .environment(\._accessibilityReduceMotion, input.reduceMotion)
        }
    }

    private struct FrozenProgress: CustomAnimation {
        var progress: Double

        func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
            progress >= 1 ? nil : value.scaled(by: progress)
        }
    }

    private struct LayerProbe: NSViewRepresentable {
        let isTool: Bool

        func makeNSView(context: Context) -> ProbeView { ProbeView(isTool: isTool) }
        func updateNSView(_ nsView: ProbeView, context: Context) {}

        final class ProbeView: NSView {
            let isTool: Bool

            init(isTool: Bool) {
                self.isTool = isTool
                super.init(frame: .zero)
            }

            @available(*, unavailable)
            required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
        }
    }

    @MainActor
    private final class Fixture {
        let input: Input
        let host: NSHostingView<Content>
        let window: NSWindow

        init(reduceMotion: Bool = false, animation: Animation = ZislaMotion.moduleSwitch) {
            _ = NSApplication.shared
            input = Input(reduceMotion: reduceMotion, animation: animation)
            host = NSHostingView(rootView: Content(input: input))
            host.sizingOptions = []
            window = NSWindow(
                contentRect: CGRect(x: 0, y: 0, width: 144, height: 96),
                styleMask: .borderless,
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = false
            window.contentView = host
        }

        func close() {
            window.contentView = nil
            window.close()
        }

        var visibleLayers: [Bool] {
            func descendants(_ view: NSView) -> [Bool] {
                (view as? LayerProbe.ProbeView).map { [$0.isTool] } ?? view.subviews.flatMap(descendants)
            }
            return descendants(host)
        }

        func waitUntil(_ predicate: () -> Bool) async throws {
            let deadline = ContinuousClock.now + .seconds(1)
            repeat {
                await drain()
            } while !predicate() && ContinuousClock.now < deadline
            try #require(predicate(), "The transition must release the previous content layer")
        }

        func drain() async {
            for _ in 0..<12 {
                host.layoutSubtreeIfNeeded()
                await withCheckedContinuation { continuation in
                    DispatchQueue.main.async { continuation.resume() }
                }
            }
        }

        func color(x: CGFloat) throws -> NSColor {
            host.layoutSubtreeIfNeeded()
            let bitmap = try #require(
                host.bitmapImageRepForCachingDisplay(in: host.bounds),
                "The host must have drawable bounds: \(host.bounds)"
            )
            host.cacheDisplay(in: host.bounds, to: bitmap)
            let scale = CGFloat(bitmap.pixelsWide) / host.bounds.width
            func rawColor(x: CGFloat, y: CGFloat) throws -> NSColor {
                let bitmapY = host.isFlipped ? y : host.bounds.height - y
                return try #require(
                    bitmap.colorAt(x: Int(x * scale), y: Int(bitmapY * scale))?.usingColorSpace(.sRGB)
                )
            }
            let sample = try rawColor(x: x, y: 48)
            let red = try rawColor(x: 130, y: 48)
            let green = try rawColor(x: 134, y: 48)
            let blue = try rawColor(x: 138, y: 48)
            let black = try rawColor(x: 142, y: 48)
            func opacity(_ channel: CGFloat, reference: CGFloat, background: CGFloat) throws -> CGFloat {
                try #require(reference - background > 0.1)
                return min(1, max(0, (channel - background) / (reference - background)))
            }
            return try NSColor(
                srgbRed: opacity(sample.redComponent, reference: red.redComponent, background: black.redComponent),
                green: opacity(sample.greenComponent, reference: green.greenComponent, background: black.greenComponent),
                blue: opacity(sample.blueComponent, reference: blue.blueComponent, background: black.blueComponent),
                alpha: 1
            )
        }

    }
}
