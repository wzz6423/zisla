import AppKit
import CoreGraphics
import SwiftUI
import Testing
@testable import ZislaKit

struct DraggableGlassSelectorTests {
    @Test @MainActor
    func draggingAppearanceCardKeepsSelectionUntilRelease() async throws {
        let selection = DragSelection()
        let host = NSHostingView(rootView: AppearanceCards(selection: selection))
        host.sizingOptions = []
        let panel = NSPanel(contentRect: CGRect(x: -100_000, y: -100_000, width: 620, height: 180),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.contentView = host
        panel.orderFrontRegardless()
        defer { panel.contentView = nil; panel.close() }
        func settle() async {
            for _ in 0..<8 {
                host.layoutSubtreeIfNeeded()
                host.displayIfNeeded()
                await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
            }
        }
        func send(_ type: NSEvent.EventType, _ x: CGFloat) throws {
            let point = host.convert(CGPoint(x: x, y: 90), to: nil)
            panel.sendEvent(try #require(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                                                            timestamp: ProcessInfo.processInfo.systemUptime,
                                                            windowNumber: panel.windowNumber, context: nil, eventNumber: 1,
                                                            clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1)))
        }
        await settle()
        try send(.leftMouseDown, 310)
        await settle()
        try send(.leftMouseDragged, 480)
        await settle()
        #expect(selection.option == 1, "Dragging previews a theme without committing it")
        try send(.leftMouseUp, 480)
        await settle()
        #expect(selection.option == 2)
        #expect(!panel.isKeyWindow)
    }

    @Test @MainActor
    func disabledSegmentDoesNotSelectWhenTapped() async throws {
        let selection = DragSelection()
        selection.option = 0
        let host = NSHostingView(rootView: DisabledOptionCards(selection: selection))
        host.sizingOptions = []
        let panel = NSPanel(contentRect: CGRect(x: -100_000, y: -100_000, width: 300, height: 44),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.contentView = host
        panel.orderFrontRegardless()
        defer { panel.contentView = nil; panel.close() }
        for _ in 0..<6 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }
        func click(_ x: CGFloat) throws {
            let point = host.convert(CGPoint(x: x, y: 22), to: nil)
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                panel.sendEvent(try #require(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                                                                timestamp: ProcessInfo.processInfo.systemUptime,
                                                                windowNumber: panel.windowNumber, context: nil, eventNumber: 1,
                                                                clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1)))
            }
        }
        try click(250)
        #expect(selection.option == 0, "A disabled segment must ignore pointer selection")
        try click(150)
        #expect(selection.option == 1, "An enabled segment must remain selectable")
    }

    @Test(.serialized, .enabled(if: ProcessInfo.processInfo.environment["ZISLA_NATIVE_GLASS_TESTS"] == "1"),
          arguments: [ColorScheme.light, .dark]) @MainActor
    func appearanceLensPreservesCompositedPreview(colorScheme: ColorScheme) async throws {
        try #require(CGPreflightScreenCaptureAccess(), "Requires existing screen-capture permission; never requests it")
        let selection = DragSelection()
        selection.option = 0
        let host = NSHostingView(rootView: AppearanceCards(selection: selection, colorScheme: colorScheme))
        host.sizingOptions = []
        let window = NSPanel(contentRect: CGRect(x: 40, y: 100, width: 620, height: 180),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.hasShadow = false
        window.contentView = host
        window.orderFrontRegardless()
        defer { window.contentView = nil; window.close() }

        @MainActor func capture() async throws -> NSBitmapImageRep {
            host.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            CATransaction.flush()
            try await Task.sleep(for: .milliseconds(150))
            let image = try #require(CGWindowListCreateImage(
                .null, .optionIncludingWindow, CGWindowID(window.windowNumber), [.bestResolution, .nominalResolution]
            ))
            return NSBitmapImageRep(cgImage: image)
        }
        @MainActor func send(_ type: NSEvent.EventType, _ x: CGFloat) throws {
            let point = host.convert(CGPoint(x: x, y: 90), to: nil)
            window.sendEvent(try #require(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                                                             timestamp: ProcessInfo.processInfo.systemUptime,
                                                             windowNumber: window.windowNumber, context: nil, eventNumber: 1,
                                                             clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1)))
        }
        func luminances(_ bitmap: NSBitmapImageRep, in rect: CGRect) throws -> [CGFloat] {
            let scale = CGFloat(bitmap.pixelsWide) / 620
            return try stride(from: rect.minY, to: rect.maxY, by: 1).flatMap { y in
                try stride(from: rect.minX, to: rect.maxX, by: 1).map { x in
                    let pixelY = bitmap.pixelsHigh - 1 - Int(y * scale)
                    let color = try #require(bitmap.colorAt(x: Int(x * scale), y: pixelY)?.usingColorSpace(.deviceRGB))
                    return (color.redComponent + color.greenComponent + color.blueComponent) / 3
                }
            }
        }
        func meanLuminance(_ bitmap: NSBitmapImageRep, in rect: CGRect) throws -> CGFloat {
            let values = try luminances(bitmap, in: rect)
            return values.reduce(0, +) / CGFloat(values.count)
        }
        func meanColorDifference(_ lhs: NSBitmapImageRep, _ rhs: NSBitmapImageRep, in rect: CGRect) throws -> CGFloat {
            let scale = CGFloat(lhs.pixelsWide) / 620
            var difference: CGFloat = 0
            var count = 0
            for y in stride(from: rect.minY, to: rect.maxY, by: 1) {
                for x in stride(from: rect.minX, to: rect.maxX, by: 1) {
                    let pixelX = Int(x * scale)
                    let pixelY = lhs.pixelsHigh - 1 - Int(y * scale)
                    let left = try #require(lhs.colorAt(x: pixelX, y: pixelY)?.usingColorSpace(.deviceRGB))
                    let right = try #require(rhs.colorAt(x: pixelX, y: pixelY)?.usingColorSpace(.deviceRGB))
                    difference += abs(left.redComponent - right.redComponent)
                        + abs(left.greenComponent - right.greenComponent)
                        + abs(left.blueComponent - right.blueComponent)
                    count += 1
                }
            }
            return difference / CGFloat(count * 3)
        }

        let baseline = try await capture()
        for (type, x) in [(NSEvent.EventType.leftMouseDown, CGFloat(120)), (.leftMouseDragged, 310)] {
            try send(type, x)
            let bitmap = try await capture()
            let preview = try luminances(bitmap, in: CGRect(x: 290, y: 70, width: 25, height: 30))
            let whiteFraction = CGFloat(preview.filter { $0 > 0.9 }.count) / CGFloat(preview.count)
            #expect(whiteFraction > 0.98, "The lens must preserve the light preview's opaque fill")
            let detail = try luminances(bitmap, in: CGRect(x: 245, y: 94, width: 15, height: 30))
            let contrast = try #require(detail.max()) - #require(detail.min())
            #expect(contrast > 0.2, "The lens must preserve the preview's gray lines against its white fill")
            let unaffected = CGRect(x: 455, y: 70, width: 25, height: 30)
            #expect(abs(try meanLuminance(bitmap, in: unaffected)
                        - meanLuminance(baseline, in: unaffected)) < 0.01,
            "The unselected dark preview must retain its original pixels")
            let labelX = x == 120 ? CGFloat(90) : 280
            let label = CGRect(x: labelX, y: 39, width: 60, height: 15)
            let titleDifference = try meanColorDifference(bitmap, baseline, in: label)
            #expect(titleDifference > 0.002, "Dragging must refract the option title")
            let titleBottom = CGRect(x: labelX, y: 30, width: 60, height: 8)
            #expect(try meanColorDifference(bitmap, baseline, in: titleBottom) > 0.01,
                    "The raised lens must extend below the option title")
            #expect(selection.option == 0, "Rendering the drag must not commit the selection")
        }
        try send(.leftMouseUp, 310)
        #expect(selection.option == 1)
    }

    @MainActor
    private final class DragSelection: ObservableObject {
        @Published var option = 1
    }

    private struct AppearanceCards: View {
        static let previewHeight: CGFloat = 80

        @ObservedObject var selection: DragSelection
        var colorScheme: ColorScheme = .dark

        var body: some View {
            DraggableGlassSelector(
                selection: $selection.option, options: [0, 1, 2], selectionID: "appearance-fixture",
                trackStyle: .none, cornerRadius: 12, trackInset: 0, spacing: 10, fillsWidth: true,
                keepsIntrinsicWidth: false,
                chromaticLensBounds: { $0 },
                accessibilityLabel: { ["跟随系统", "浅色", "深色"][$0] }
            ) { mode, _ in
                VStack(spacing: 6) {
                    ZStack(alignment: .topLeading) {
                        Color(white: mode == 2 ? 0.18 : 1)
                        if mode == 0 {
                            DiagonalPreviewMask().fill(Color(white: 0.18))
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 4) {
                                Circle().fill(.red)
                                Circle().fill(.yellow)
                                Circle().fill(.green)
                                Spacer()
                            }.frame(height: 5)
                            ForEach(0..<3) { _ in
                                Color.gray.frame(width: 39, height: 3)
                            }
                        }.padding(8)
                    }
                    .frame(height: Self.previewHeight)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.16)))
                    Text(["跟随系统", "浅色", "深色"][mode])
                        .font(.system(size: 12, weight: .medium)).fitsLines(2)
                }
                .padding(6)
                .frame(maxWidth: .infinity)
                .foregroundStyle(Color.primary)
            }
            .padding(30)
            .background(Color(white: colorScheme == .dark ? 0.145 : 0.968))
            .environment(\.colorScheme, colorScheme)
        }
    }

    private struct DisabledOptionCards: View {
        @ObservedObject var selection: DragSelection

        var body: some View {
            DraggableGlassSelector(
                selection: $selection.option,
                options: [0, 1, 2],
                selectionID: "disabled-option-fixture",
                fillsWidth: true,
                keepsIntrinsicWidth: false,
                usesLiquidGlass: false,
                accessibilityLabel: { "Option \($0)" },
                optionIsEnabled: { $0 != 2 }
            ) { option, isActive in
                Text("Option \(option)")
                    .font(.system(size: 11, weight: isActive ? .semibold : .medium))
                    .frame(maxWidth: .infinity)
                    .frame(height: 30)
            }
            .frame(width: 300, height: 44)
        }
    }

    private struct DiagonalPreviewMask: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
                path.closeSubpath()
            }
        }
    }

    @Test
    func targetIndexResolvesVariableWidthSegmentsInLTRAndRTL() {
        let ltrFrames = [
            CGRect(x: 3, y: 3, width: 40, height: 28),
            CGRect(x: 45, y: 3, width: 64, height: 28),
            CGRect(x: 111, y: 3, width: 88, height: 28),
        ]
        #expect(DraggableGlassSelectionGeometry.targetIndex(forLocationX: -12, frames: ltrFrames) == 0)
        #expect(DraggableGlassSelectionGeometry.targetIndex(forLocationX: 3, frames: ltrFrames) == 0)
        #expect(DraggableGlassSelectionGeometry.targetIndex(forLocationX: 43, frames: ltrFrames) == 0)
        #expect(DraggableGlassSelectionGeometry.targetIndex(forLocationX: 44, frames: ltrFrames) == 0)
        // Inside the leading edge of a wider segment even though closer to the previous segment's center.
        #expect(DraggableGlassSelectionGeometry.targetIndex(forLocationX: 46, frames: ltrFrames) == 1)
        #expect(DraggableGlassSelectionGeometry.targetIndex(forLocationX: 70, frames: ltrFrames) == 1)
        #expect(DraggableGlassSelectionGeometry.targetIndex(forLocationX: 111, frames: ltrFrames) == 2)
        #expect(DraggableGlassSelectionGeometry.targetIndex(forLocationX: 250, frames: ltrFrames) == 2)

        // In RTL, option 0 lays out on the right and option 2 lays out on the left.
        let rtlFrames = [
            CGRect(x: 159, y: 3, width: 40, height: 28),
            CGRect(x: 93, y: 3, width: 64, height: 28),
            CGRect(x: 3, y: 3, width: 88, height: 28),
        ]
        #expect(DraggableGlassSelectionGeometry.targetIndex(forLocationX: 10, frames: rtlFrames) == 2)
        #expect(DraggableGlassSelectionGeometry.targetIndex(forLocationX: 120, frames: rtlFrames) == 1)
        #expect(DraggableGlassSelectionGeometry.targetIndex(forLocationX: 190, frames: rtlFrames) == 0)
        #expect(DraggableGlassSelectionGeometry.targetIndex(forLocationX: 10, frames: []) == nil)
    }

    @Test
    func fallbackIndexMapsBothDirectionsAndRejectsInvalidBounds() {
        #expect(DraggableGlassSelectionGeometry.fallbackIndex(forLocationX: 0, totalWidth: 240, optionCount: 3) == 0)
        #expect(DraggableGlassSelectionGeometry.fallbackIndex(forLocationX: 119, totalWidth: 240, optionCount: 3) == 1)
        #expect(DraggableGlassSelectionGeometry.fallbackIndex(forLocationX: 240, totalWidth: 240, optionCount: 3) == 2)
        #expect(DraggableGlassSelectionGeometry.fallbackIndex(forLocationX: -20, totalWidth: 240, optionCount: 3) == 0)
        #expect(DraggableGlassSelectionGeometry.fallbackIndex(forLocationX: 260, totalWidth: 240, optionCount: 3) == 2)
        #expect(DraggableGlassSelectionGeometry.fallbackIndex(
            forLocationX: 0,
            totalWidth: 240,
            optionCount: 3,
            layoutDirection: .rightToLeft
        ) == 2)
        #expect(DraggableGlassSelectionGeometry.fallbackIndex(
            forLocationX: 240,
            totalWidth: 240,
            optionCount: 3,
            layoutDirection: .rightToLeft
        ) == 0)
        #expect(DraggableGlassSelectionGeometry.fallbackIndex(forLocationX: 10, totalWidth: 0, optionCount: 3) == nil)
        #expect(DraggableGlassSelectionGeometry.fallbackIndex(forLocationX: 10, totalWidth: 240, optionCount: 0) == nil)
    }

    @Test
    func grabOffsetPreservesPointInsideSelectedSegmentAndResetsOutside() {
        let selected = CGRect(x: 40, y: 3, width: 60, height: 28)
        #expect(DraggableGlassSelectionGeometry.grabOffset(startX: 70, selectedFrame: selected) == 0)
        #expect(DraggableGlassSelectionGeometry.grabOffset(startX: 55, selectedFrame: selected) == -15)
        #expect(DraggableGlassSelectionGeometry.grabOffset(startX: 98, selectedFrame: selected) == 28)
        #expect(DraggableGlassSelectionGeometry.grabOffset(startX: 15, selectedFrame: selected) == 0)
        #expect(DraggableGlassSelectionGeometry.grabOffset(startX: 130, selectedFrame: selected) == 0)
    }

    @Test
    func interpolatedLensMorphsWidthSmoothlyAndAppliesRubberBandAtEdges() throws {
        let frames = [
            CGRect(x: 0, y: 0, width: 40, height: 28), // midX = 20
            CGRect(x: 42, y: 0, width: 80, height: 28), // midX = 82
            CGRect(x: 124, y: 0, width: 60, height: 28), // midX = 154
        ]
        #expect(DraggableGlassSelectionGeometry.interpolatedLens(forCenterX: 50, frames: []) == nil)

        // Exact segment centers preserve exact segment widths.
        let first = try #require(DraggableGlassSelectionGeometry.interpolatedLens(forCenterX: 20, frames: frames))
        #expect(first == .init(centerX: 20, width: 40))

        let midpoint = try #require(DraggableGlassSelectionGeometry.interpolatedLens(forCenterX: 51, frames: frames))
        #expect(midpoint.centerX == 51)
        #expect(abs(midpoint.width - 60) < 0.001)

        let second = try #require(DraggableGlassSelectionGeometry.interpolatedLens(forCenterX: 82, frames: frames))
        #expect(second == .init(centerX: 82, width: 80))

        // Overscrolling beyond either edge rubber-bands strictly inside the limit.
        let leadingOverscroll = try #require(
            DraggableGlassSelectionGeometry.interpolatedLens(forCenterX: -200, frames: frames, rubberBandLimit: 8)
        )
        #expect(leadingOverscroll.centerX < 20)
        #expect(leadingOverscroll.centerX > 12)
        #expect(leadingOverscroll.width == 40)

        let trailingOverscroll = try #require(
            DraggableGlassSelectionGeometry.interpolatedLens(forCenterX: 400, frames: frames, rubberBandLimit: 8)
        )
        #expect(trailingOverscroll.centerX > 154)
        #expect(trailingOverscroll.centerX < 162)
        #expect(trailingOverscroll.width == 60)

        // Single-option edge case rubber-bands around the lone segment.
        let single = try #require(
            DraggableGlassSelectionGeometry.interpolatedLens(forCenterX: 80, frames: [frames[0]], rubberBandLimit: 8)
        )
        #expect(single.centerX > 20 && single.centerX < 28)
        #expect(single.width == 40)

        // RTL frames arrive in reverse visual order (option 0 on right, option 2 on left).
        let rtlFrames = [
            CGRect(x: 124, y: 0, width: 60, height: 28), // midX = 154
            CGRect(x: 42, y: 0, width: 80, height: 28), // midX = 82
            CGRect(x: 0, y: 0, width: 40, height: 28), // midX = 20
        ]
        let rtlMidpoint = try #require(DraggableGlassSelectionGeometry.interpolatedLens(forCenterX: 51, frames: rtlFrames))
        #expect(rtlMidpoint.centerX == 51)
        #expect(abs(rtlMidpoint.width - 60) < 0.001)
    }

    @Test
    func rubberBandIsMonotonicAntisymmetricAndBounded() {
        let limit: CGFloat = 8
        #expect(DraggableGlassSelectionGeometry.rubberBand(0, limit: limit) == 0)
        #expect(DraggableGlassSelectionGeometry.rubberBand(20, limit: 0) == 0)

        var previous: CGFloat = 0
        for step in [1, 4, 10, 25, 100, 500] {
            let delta = CGFloat(step)
            let positive = DraggableGlassSelectionGeometry.rubberBand(delta, limit: limit)
            let negative = DraggableGlassSelectionGeometry.rubberBand(-delta, limit: limit)
            #expect(positive > previous)
            #expect(positive < limit)
            #expect(abs(positive + negative) < 0.000_1)
            previous = positive
        }
    }

    @Test
    func velocityStretchPreservesAreaAndRespectsReduceMotion() {
        #expect(DraggableGlassSelectionGeometry.velocityStretch(deltaX: 20, reduceMotion: true) == CGSize(width: 1, height: 1))
        #expect(DraggableGlassSelectionGeometry.velocityStretch(deltaX: 0, reduceMotion: false) == CGSize(width: 1, height: 1))

        let mild = DraggableGlassSelectionGeometry.velocityStretch(deltaX: 12, reduceMotion: false, maxStretch: 0.06)
        #expect(abs(mild.width - 1.03) < 0.000_1)
        #expect(abs(mild.width * mild.height * mild.height - 1) < 0.000_1)

        let capped = DraggableGlassSelectionGeometry.velocityStretch(deltaX: 200, reduceMotion: false, maxStretch: 0.06)
        #expect(abs(capped.width - 1.06) < 0.000_1)
        #expect(capped.height < 1)
    }

    @Test
    func chromaticLensShaderBundlesMetallibAndScalesOpticalParameters() {
        #expect(DraggableGlassLensShader.isAvailable, "Compiled DraggableGlassLens.metallib must be present in ZislaKit bundle")

        let resting = DraggableGlassLensShader.parameters(for: CGSize(width: 90, height: 38), cornerRadius: nil, lift: 0)
        #expect(resting.bend == 0)
        #expect(resting.split == 0)
        #expect(resting.zoom == 1)
        #expect(resting.radius == 19)

        let liftedPill = DraggableGlassLensShader.parameters(for: CGSize(width: 90, height: 38), cornerRadius: nil, lift: 1)
        #expect(liftedPill.depth > 10 && liftedPill.depth <= 18)
        #expect(liftedPill.bend > 8)
        #expect(liftedPill.split > 0.5)
        #expect(abs(liftedPill.zoom - 1.06) < 0.000_1)

        let liftedCard = DraggableGlassLensShader.parameters(for: CGSize(width: 180, height: 110), cornerRadius: 15, lift: 1)
        #expect(liftedCard.radius == 15)
        #expect(liftedCard.depth == 18)
        #expect(abs(liftedCard.zoom - 1.03) < 0.000_1)
    }

    @Test
    func appearanceLensReservesItsFullShaderSamplingRange() {
        let resting = DraggableGlassLensShader.maximumSampleOffset(
            for: CGSize(width: 196, height: 136), cornerRadius: 15, lift: 0
        )
        #expect(resting == .zero)

        let appearance = DraggableGlassLensShader.maximumSampleOffset(
            for: CGSize(width: 196, height: 136), cornerRadius: 15, lift: 1
        )
        #expect(abs(appearance.width - 29.17) < 0.1)
        #expect(abs(appearance.height - 28.3) < 0.1)

        let compact = DraggableGlassLensShader.maximumSampleOffset(
            for: CGSize(width: 110, height: 34), cornerRadius: nil, lift: 1
        )
        #expect(compact.width < 24 && compact.height < 24)
    }

    @Test
    func lensCanvasPaddingKeepsFloorDuringFadeOutAndCollapsesWhenDisabled() {
        let shrinking = DraggableGlassLensShader.maximumSampleOffset(
            for: CGSize(width: 90, height: 28), cornerRadius: nil, lift: 0.01
        )
        #expect(shrinking.width < 1 && shrinking.height < 1)

        let padded = DraggableGlassLensShader.canvasPadding(
            forSampleOffset: shrinking, minHorizontal: 20, minVertical: 19, isEnabled: true
        )
        #expect(padded == CGSize(width: 20, height: 19))

        let expanded = DraggableGlassLensShader.canvasPadding(
            forSampleOffset: CGSize(width: 29, height: 28), minHorizontal: 20, minVertical: 19, isEnabled: true
        )
        #expect(expanded == CGSize(width: 29, height: 28))

        let disabled = DraggableGlassLensShader.canvasPadding(
            forSampleOffset: CGSize(width: 29, height: 28), minHorizontal: 20, minVertical: 19, isEnabled: false
        )
        #expect(disabled == .zero)
    }

    @Test
    func chromaticTargetShrinksBackToRestingFrameWhenLensDeactivates() {
        let resting = CGRect(x: 3, y: 3, width: 64, height: 26)
        let dragged = CGRect(x: -5, y: -2, width: 80, height: 36)

        let active = DraggableGlassSelector<Int, EmptyView>.resolvedChromaticTarget(
            isLensActive: true, draggedFrame: dragged, restingFrame: resting
        )
        #expect(active == dragged)

        let settled = DraggableGlassSelector<Int, EmptyView>.resolvedChromaticTarget(
            isLensActive: false, draggedFrame: dragged, restingFrame: resting
        )
        #expect(settled == resting)

        let missing = DraggableGlassSelector<Int, EmptyView>.resolvedChromaticTarget(
            isLensActive: false, draggedFrame: dragged, restingFrame: nil
        )
        #expect(missing == .zero)
    }
}
