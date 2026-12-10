import AppKit
import SwiftUI
import Testing
import ZislaCore
@testable import ZislaKit
@testable import Zisla

@MainActor
struct IslandBubbleMorphTests {
    @Test(arguments: [NoticeSide.left, .right],
          [(24, 0.6), (24, 0.72), (24, 0.84), (44, 0.6), (44, 0.72), (44, 0.84),
           (96, 0.6), (96, 0.72), (96, 0.84)] as [(CGFloat, CGFloat)])
    func bridgeTapersMonotonicallyFromMainRootToFloatTip(side: NoticeSide, configuration: (CGFloat, CGFloat)) {
        let (width, phase) = configuration
        let size = CGSize(width: 240, height: 32)
        let centerY = size.height / 2
        let edge = side == .left ? 0 : size.width
        let direction: CGFloat = side == .left ? -1 : 1
        let morph = IslandBubbleMorph(side: side, mainSize: size, width: width, progress: phase)
        #expect(!morph.bridge.isEmpty)

        let bounds = morph.bridge.boundingRect
        let rootSideX = side == .left ? bounds.maxX - 0.25 : bounds.minX + 0.25
        let tipSideX = side == .left ? bounds.minX + 0.25 : bounds.maxX - 0.25
        #expect((side == .left ? bounds.maxX > edge : bounds.minX < edge),
                "Broad root must extend slightly inside the main island to overlap cleanly")

        let samples = (0...8).map { step -> CGFloat in
            let fraction = CGFloat(step) / 8
            let x = rootSideX + (tipSideX - rootSideX) * fraction
            return halfWidth(of: morph.bridge, atX: x, centerY: centerY)
        }
        #expect(samples[0] > samples[8] * 2.5, "Main-side root must be clearly broader than float-side tip")
        #expect(samples[8] > 0.3, "Tip must remain non-degenerate before separation")
        for index in 0..<(samples.count - 1) {
            #expect(samples[index] >= samples[index + 1] - 0.05,
                    "Bridge half-width must decrease monotonically from main root to float tip: \(samples)")
        }

        let linearMidpoint = (samples[0] + samples[8]) / 2
        #expect(samples[4] < linearMidpoint - 0.15,
                "Bridge profile must curve inward rather than follow a straight line")

        let overlapPoint = CGPoint(x: tipSideX - morph.surfaceBounds.minX, y: centerY - morph.surfaceBounds.minY)
        let gapMidX = edge + direction * max(0, (side == .left ? -morph.capsule.maxX : morph.capsule.minX - edge)) / 2
        let gapPoint = CGPoint(x: gapMidX - morph.surfaceBounds.minX, y: centerY - morph.surfaceBounds.minY)
        let capsuleCenter = CGPoint(x: morph.capsule.midX - morph.surfaceBounds.minX,
                                    y: morph.capsule.midY - morph.surfaceBounds.minY)
        #expect(morph.surfaceShape.contains(overlapPoint), "Combined surface must stay solid where bridge overlaps capsule")
        #expect(morph.surfaceShape.contains(gapPoint), "Combined surface must cover the transient bridge gap")
        #expect(morph.surfaceShape.contains(capsuleCenter), "Combined surface must cover the floating capsule")
        #expect(morph.surfaceBounds.height == CollapsedIslandBubbles.height)
    }

    @Test(arguments: [CGFloat(0.6), 0.72, 0.84], [CGFloat(24), 44])
    func leftAndRightBridgesMirrorEachOtherAroundMainIsland(phase: CGFloat, width: CGFloat) {
        let size = CGSize(width: 240, height: 32)
        let centerY = size.height / 2
        let left = IslandBubbleMorph(side: .left, mainSize: size, width: width, progress: phase)
        let right = IslandBubbleMorph(side: .right, mainSize: size, width: width, progress: phase)
        #expect(abs(left.bridge.boundingRect.width - right.bridge.boundingRect.width) < 0.01)
        #expect(abs(left.bridge.boundingRect.height - right.bridge.boundingRect.height) < 0.01)
        for offset in stride(from: CGFloat(-4), through: 8, by: 2) {
            let leftHalf = halfWidth(of: left.bridge, atX: -offset, centerY: centerY)
            let rightHalf = halfWidth(of: right.bridge, atX: size.width + offset, centerY: centerY)
            #expect(abs(leftHalf - rightHalf) < 0.05, "Mirrored offsets must have identical thickness")
        }
    }

    @Test(arguments: [NoticeSide.left, .right], [CGFloat(24), 44, 96])
    func detachedRestAndStartHaveNoBridgeAndPreserveGap(side: NoticeSide, width: CGFloat) {
        let size = CGSize(width: 240, height: 32)
        let start = IslandBubbleMorph(side: side, mainSize: size, width: width, progress: 0)
        let separated = IslandBubbleMorph(side: side, mainSize: size, width: width, progress: 0.9)
        let rest = IslandBubbleMorph(side: side, mainSize: size, width: width, progress: 1)

        #expect(start.bridge.isEmpty && start.contentOpacity == 0)
        #expect(separated.bridge.isEmpty)
        #expect(rest.bridge.isEmpty && rest.contentOpacity == 1)
        #expect(rest.surfaceBounds == rest.capsule)
        #expect(rest.capsule.height == CollapsedIslandBubbles.height)
        #expect(rest.capsule.width == width)
        let expectedGap = side == .left ? -rest.capsule.maxX : rest.capsule.minX - size.width
        #expect(abs(expectedGap - CollapsedIslandBubbles.gap) < 0.001)
    }

    @Test(arguments: IslandNotchBackground.allCases)
    func slotNotchBackgroundOverridesSettingsAndFallsBackWhenNil(style: IslandNotchBackground) {
        let queue = SideNoticeQueue()
        var settings = FeatureSettings.default
        settings.islandNotchBackground = style
        let fallback = CollapsedIslandBubbleSlot(progress: 1, side: .left, mainSize: CGSize(width: 120, height: 32),
                                                 item: nil, settings: settings, queue: queue)
        #expect(fallback.effectiveNotchBackground == style)

        let overrideStyle: IslandNotchBackground = style == .frosted ? .liquidGlass : .frosted
        let overridden = CollapsedIslandBubbleSlot(progress: 1, side: .left, mainSize: CGSize(width: 120, height: 32),
                                                   item: nil, settings: settings, queue: queue,
                                                   notchBackground: overrideStyle)
        #expect(overridden.effectiveNotchBackground == overrideStyle)
    }

    @Test(arguments: IslandNotchBackground.allCases,
          [(NoticeSide.left, false, 0.72), (.left, false, 1), (.left, true, 0.72), (.left, true, 1),
           (.right, false, 0.72), (.right, false, 1), (.right, true, 0.72), (.right, true, 1)] as [(NoticeSide, Bool, CGFloat)])
    func slotRendersSingleSharedMaterialWithReduceTransparencyFallback(
        style: IslandNotchBackground, configuration: (NoticeSide, Bool, CGFloat)
    ) async {
        let (side, reduceTransparency, progress) = configuration
        let size = CGSize(width: 120, height: 32)
        let notice = IslandNotice(id: "video-download-material", title: "Download", progress: 0.4)
        let presentation = CompactPillStatusPresentation(priority: .videoDownload, notice: notice, text: "")
        let item = CollapsedIslandBubbles.Item(id: notice.id, presentation: presentation, side: side, count: 2, width: 44)
        let queue = SideNoticeQueue()
        var settings = FeatureSettings.default
        settings.islandNotchBackground = .black

        let slot = CollapsedIslandBubbleSlot(progress: progress, side: side, mainSize: size, item: item,
                                             settings: settings, queue: queue, notchBackground: style)
            .environment(\._accessibilityReduceTransparency, reduceTransparency)
            .frame(width: 230, height: 32)
        let host = NSHostingView(rootView: slot)
        host.sizingOptions = []
        let window = NSWindow(contentRect: CGRect(x: -100_000, y: -100_000, width: 230, height: 32),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        for _ in 0..<3 { await Task.yield() }
        host.layoutSubtreeIfNeeded()

        let views = descendants(host)
        let effects = views.compactMap { $0 as? NSVisualEffectView }
        let expectedSurface = IslandBubbleMorph(side: side, mainSize: size, width: item.width, progress: progress)
            .surfaceBounds.offsetBy(dx: 55, dy: 0)
        let materialViews: [NSView]
        if #available(macOS 26.0, *) {
            materialViews = effects + views.compactMap { $0 as? NSGlassEffectView }
        } else {
            materialViews = effects
        }
        for material in materialViews {
            let frame = material.convert(material.bounds, to: host)
            #expect(abs(frame.minX - expectedSurface.minX) <= 0.5 && abs(frame.minY - expectedSurface.minY) <= 0.5
                && abs(frame.width - expectedSurface.width) <= 0.5 && abs(frame.height - expectedSurface.height) <= 0.5,
                "The native material must cover the capsule and bridge outside either edge of the main island")
        }
        #expect(!window.isVisible, "The material fixture must remain offscreen")
        if reduceTransparency || style == .black {
            #expect(effects.isEmpty)
        } else if style == .frosted {
            #expect(effects.count == 1, "Capsule and bridge must share one frosted surface without stacked seams")
            #expect(effects[0].material == .popover && effects[0].blendingMode == .behindWindow && effects[0].alphaValue == 0.92)
        }
        if #available(macOS 26.0, *) {
            let glass = views.compactMap { $0 as? NSGlassEffectView }
            if reduceTransparency || style != .liquidGlass {
                #expect(glass.isEmpty)
            } else {
                #expect(glass.count == 1, "Capsule and bridge must share one Liquid Glass surface without stacked seams")
                #expect(glass[0].style == .clear && glass[0].cornerRadius == CollapsedIslandBubbles.height / 2 && glass[0].tintColor == nil)
            }
        } else if style == .liquidGlass && !reduceTransparency {
            #expect(effects.count == 1 && effects[0].material == .popover)
        }
    }

    private func halfWidth(of path: Path, atX x: CGFloat, centerY: CGFloat) -> CGFloat {
        guard path.contains(CGPoint(x: x, y: centerY)) else { return 0 }
        var low: CGFloat = 0
        var high: CGFloat = CollapsedIslandBubbles.height
        for _ in 0..<18 {
            let mid = (low + high) / 2
            if path.contains(CGPoint(x: x, y: centerY - mid)) && path.contains(CGPoint(x: x, y: centerY + mid)) {
                low = mid
            } else {
                high = mid
            }
        }
        return low
    }

    private func descendants(_ view: NSView) -> [NSView] {
        view.subviews.flatMap { [$0] + descendants($0) }
    }
}
