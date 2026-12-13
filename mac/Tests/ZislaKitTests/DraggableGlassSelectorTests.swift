import CoreGraphics
import SwiftUI
import Testing
import ZislaKit

struct DraggableGlassSelectorTests {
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
}
