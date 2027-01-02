import AppKit
import Foundation

enum ScreenshotLongCaptureDirection: String, CaseIterable, Identifiable {
    case vertical
    case horizontal

    var id: Self { self }

    var symbol: String {
        switch self {
        case .vertical: "arrow.up.and.down"
        case .horizontal: "arrow.left.and.right"
        }
    }

    var title: String {
        switch self {
        case .vertical: "上下"
        case .horizontal: "左右"
        }
    }
}

enum ScreenshotLongCapturePlacement: Equatable {
    case append
    case prepend
}

struct ScreenshotLongCaptureMatch: Equatable {
    let placement: ScreenshotLongCapturePlacement
    /// Overlap shared by both frames, measured in pixels along the scrolling axis.
    let overlapPixels: Int
    /// `overlapPixels` relative to the incoming frame, so the point-space layout stays in step with
    /// the pixel-space canvas on Retina captures.
    let overlapFraction: CGFloat
}

enum ScreenshotLongCaptureMatcher {
    /// Coarse budget. The scrolling axis is sampled down to this many rows (and the cross axis to this
    /// many columns) so the exhaustive overlap search stays cheap.
    private static let coarseMaximumSampleLength = 360
    private static let coarseMaximumCrossLength = 160
    private static let coarseMaximumScore = 18.0
    /// Coarse overlaps further apart than this belong to different alignments; closer ones describe the
    /// same shift and are collapsed together.
    private static let coarseRunGap = 3
    /// How many coarse proposals per placement are re-scored at native resolution. Pages that repeat —
    /// a list, a table, a chat feed — put a near-perfect score on several row boundaries, so the proposals
    /// are spread across the search range instead of crowding into whichever basin scores a hair better.
    private static let maximumRefinedCandidates = 6
    /// Minimum spacing between two coarse proposals, as a fraction of the sampled axis. Without it every
    /// proposal crowds into whichever basin happens to score a hair better and the other orientations are
    /// never confirmed at native resolution.
    private static let candidateSeparationFraction = 1.0 / 24.0

    /// Refinement budget. The coarse winner is re-scored at native resolution over a narrow window:
    /// sampling down to a few hundred rows used to round the overlap to the nearest screen pixel or
    /// two, and that leftover strip is what users saw as a white line in long screenshots.
    private static let refinedProfileLength = 96
    private static let refinedMaximumSampleCount = 320
    private static let refinedMaximumScore = 0.5
    private static let refinedMinimumCornerContrast = 16
    private static let refinedTieTolerance = 0.05

    /// A frame overlapping everything but a few pixels only contributes a duplicated strip, so those
    /// matches are dropped. This is what keeps a stationary page from repeating itself.
    private static let minimumNewContentFraction = 0.02
    private static let minimumNewContentPixels = 4

    private static let unchangedSignificantDifference = 4
    private static let unchangedMaximumPatchDimensionFraction = 0.3
    private static let unchangedMaximumPatchAreaFraction = 0.08
    private static let unchangedScatteredMeanDifference = 2.5
    /// A small scroll is allowed through the cheap stillness filter only when its aligned overlap is
    /// measurably better than comparing both frames at the same screen position. This distinguishes a
    /// translated sparse bubble from a stationary page that happens to contain a repeated blank row.
    private static let unchangedMotionMinimumImprovement = 0.25
    private static let unchangedMotionRelativeImprovement = 0.1
    private static let unchangedMotionMinimumOverlapFraction = 0.5
    /// A still page still repaints: durations tick, clocks advance, spinners spin, a list streams new
    /// rows. Those changes are scattered across the whole frame rather than confined to one patch, so the
    /// patch test above misses them and the frame reaches the matcher — which, on a page whose rows are
    /// alike, reads the stillness as another scroll and stitches the same rows again and again.
    ///
    /// Treating a low-energy repaint as "no scroll" is safe even when it is wrong: a frame reported as
    /// unchanged does not advance `lastLongCaptureFrame`, so a scroll that is skipped here is measured
    /// against the composite's end on the very next capture instead of being lost.
    private static let unchangedScatteredAreaFraction = 0.04

    private struct CoarseMatch {
        let placement: ScreenshotLongCapturePlacement
        let overlap: Int
        let axisLength: Int
    }

    private struct RefinedProfiles {
        let previous: [UInt8]
        let next: [UInt8]
        let previousAxisLength: Int
        let nextAxisLength: Int
        let profileLength: Int
    }

    static func isVisuallyUnchanged(previous: CGImage, next: CGImage) -> Bool {
        guard previous.width == next.width, previous.height == next.height else { return false }
        let sampleSize = CGSize(
            width: CGFloat(min(240, previous.width)),
            height: CGFloat(min(240, previous.height))
        )
        guard let previousPixels = grayscalePixels(in: previous, size: sampleSize),
              let nextPixels = grayscalePixels(in: next, size: sampleSize),
              previousPixels.count == nextPixels.count,
              !previousPixels.isEmpty
        else { return false }

        let width = Int(sampleSize.width)
        let height = max(previousPixels.count / max(width, 1), 1)
        var totalDifference = 0
        var changedCount = 0
        var changedMinX = width
        var changedMaxX = -1
        var changedMinY = height
        var changedMaxY = -1
        for index in previousPixels.indices {
            let difference = abs(Int(previousPixels[index]) - Int(nextPixels[index]))
            totalDifference += difference
            guard difference > unchangedSignificantDifference else { continue }
            changedCount += 1
            let x = index % width
            let y = index / width
            changedMinX = min(changedMinX, x)
            changedMaxX = max(changedMaxX, x)
            changedMinY = min(changedMinY, y)
            changedMaxY = max(changedMaxY, y)
        }
        let meanDifference = Double(totalDifference) / Double(previousPixels.count)
        let patchArea = Double(changedCount) / Double(previousPixels.count)
        // An untouched page still repaints a caret, a clock or a spinner. Those patches are small and
        // confined, so treat them as "no scroll" instead of stitching a duplicated screen.
        guard changedCount > 0 else { return true }
        // Scattered repaints — several counters ticking at once, a streaming row indicator — have a
        // bounding box as large as the frame, so they fail the patch test below even though the page did
        // not move. Judge them by how much of the frame they touch instead of where it is.
        if patchArea <= unchangedScatteredAreaFraction,
           meanDifference <= unchangedScatteredMeanDifference {
            return true
        }
        let patchWidth = Double(changedMaxX - changedMinX + 1) / Double(width)
        let patchHeight = Double(changedMaxY - changedMinY + 1) / Double(height)
        return patchWidth <= unchangedMaximumPatchDimensionFraction
            && patchHeight <= unchangedMaximumPatchDimensionFraction
            && patchArea <= unchangedMaximumPatchAreaFraction
    }

    static func isReliableMotion(
        previous: CGImage,
        next: CGImage,
        direction: ScreenshotLongCaptureDirection,
        match: ScreenshotLongCaptureMatch
    ) -> Bool {
        let previousAxisLength = direction == .vertical ? previous.height : previous.width
        let nextAxisLength = direction == .vertical ? next.height : next.width
        guard previousAxisLength >= 16, nextAxisLength >= 16,
              let previousProfile = axisProfile(
                  in: previous,
                  direction: direction,
                  profileLength: refinedProfileLength
              ),
              let nextProfile = axisProfile(
                  in: next,
                  direction: direction,
                  profileLength: refinedProfileLength
              )
        else { return false }

        let profileLength = previousProfile.count / previousAxisLength
        guard profileLength > 0,
              previousProfile.count == profileLength * previousAxisLength,
              nextProfile.count == profileLength * nextAxisLength,
              let alignedScore = refinedScore(
                  previous: previousProfile,
                  next: nextProfile,
                  previousAxisLength: previousAxisLength,
                  nextAxisLength: nextAxisLength,
                  profileLength: profileLength,
                  placement: match.placement,
                  overlap: match.overlapPixels
              ),
              let stationaryScore = samePositionScore(
                  previous: previousProfile,
                  next: nextProfile,
                  previousAxisLength: previousAxisLength,
                  nextAxisLength: nextAxisLength,
                  profileLength: profileLength
              )
        else { return false }

        let improvement = stationaryScore - alignedScore
        let overlapFraction = CGFloat(match.overlapPixels) / CGFloat(nextAxisLength)
        return overlapFraction >= unchangedMotionMinimumOverlapFraction
            && improvement >= unchangedMotionMinimumImprovement
            && improvement >= stationaryScore * unchangedMotionRelativeImprovement
    }

    static func match(
        previous: CGImage,
        next: CGImage,
        direction: ScreenshotLongCaptureDirection,
        expectedNewContent: Int? = nil
    ) -> ScreenshotLongCaptureMatch? {
        guard let search = coarseSearch(
            previous: previous,
            next: next,
            direction: direction,
            expectedNewContent: expectedNewContent
        ), let primary = search.primary
        else { return nil }
        let incomingAxisLength = direction == .vertical ? next.height : next.width
        guard incomingAxisLength > 1 else { return nil }
        let minimumNewContent = max(
            minimumNewContentPixels,
            Int((Double(incomingAxisLength) * minimumNewContentFraction).rounded(.up))
        )

        let nativeAxisLength = min(
            incomingAxisLength,
            direction == .vertical ? previous.height : previous.width
        )
        let needsRefinement = Double(nativeAxisLength) / Double(primary.axisLength) > 1.01

        // The coarse pass only proposes candidates: pages with repeating rows offer several offsets that
        // look alike once they are blurred down, so each proposal is confirmed on native-resolution rows
        // before it is trusted.
        var best: (placement: ScreenshotLongCapturePlacement, overlap: Int, score: Double)?
        if needsRefinement,
           let profiles = refinedProfiles(previous: previous, next: next, direction: direction) {
            for candidate in search.candidates {
                guard let refined = refinedCandidate(candidate, profiles: profiles) else { continue }
                if best == nil || isBetterRefinement(
                    overlap: refined.overlap,
                    score: refined.score,
                    than: best!,
                    incomingAxisLength: incomingAxisLength,
                    minimumNewContent: minimumNewContent,
                    expectedNewContent: expectedNewContent
                ) {
                    best = (candidate.placement, refined.overlap, refined.score)
                }
            }
        }
        // A coarse proposal can be a blank band. Do not revive it after native refinement rejected it.
        guard best != nil || !needsRefinement else {
            return nil
        }
        let placement = best?.placement ?? primary.placement
        let overlap = best?.overlap
            ?? scaledOverlap(previous: previous, next: next, direction: direction, coarse: primary)
        guard incomingAxisLength - overlap >= minimumNewContent else { return nil }
        return ScreenshotLongCaptureMatch(
            placement: placement,
            overlapPixels: overlap,
            overlapFraction: CGFloat(overlap) / CGFloat(incomingAxisLength)
        )
    }

    /// Ranks two native-resolution refinements. The better score always wins; when two alignments are
    /// indistinguishable, near-stationary motion takes priority so scroll history cannot turn a small
    /// bounce into a duplicated row. Otherwise the previous scroll step breaks ties, since always
    /// preferring the longer overlap would swallow whole rows of a repeating page.
    private static func isBetterRefinement(
        overlap: Int,
        score: Double,
        than best: (placement: ScreenshotLongCapturePlacement, overlap: Int, score: Double),
        incomingAxisLength: Int,
        minimumNewContent: Int,
        expectedNewContent: Int?
    ) -> Bool {
        if score < best.score - refinedTieTolerance { return true }
        guard abs(score - best.score) <= refinedTieTolerance else { return false }
        if incomingAxisLength - max(overlap, best.overlap) < minimumNewContent {
            return overlap > best.overlap
        }
        if let expectedNewContent {
            let candidateDistance = abs((incomingAxisLength - overlap) - expectedNewContent)
            let bestDistance = abs((incomingAxisLength - best.overlap) - expectedNewContent)
            if candidateDistance != bestDistance { return candidateDistance < bestDistance }
        }
        return overlap > best.overlap
    }

    private struct CoarseSearch {
        let primary: CoarseMatch?
        let candidates: [CoarseMatch]
    }

    /// Exhaustive overlap search over the downsampled frames, returning the winning proposal plus a small
    /// diverse set of alternatives to confirm at native resolution.
    private static func coarseSearch(
        previous: CGImage,
        next: CGImage,
        direction: ScreenshotLongCaptureDirection,
        expectedNewContent: Int? = nil
    ) -> CoarseSearch? {
        let sampleSize = switch direction {
        case .vertical:
            CGSize(
                width: CGFloat(min(coarseMaximumCrossLength, min(previous.width, next.width))),
                height: CGFloat(min(coarseMaximumSampleLength, min(previous.height, next.height)))
            )
        case .horizontal:
            CGSize(
                width: CGFloat(min(coarseMaximumSampleLength, min(previous.width, next.width))),
                height: CGFloat(min(coarseMaximumCrossLength, min(previous.height, next.height)))
            )
        }
        guard sampleSize.width >= 16, sampleSize.height >= 16,
              let previousPixels = grayscalePixels(in: previous, size: sampleSize),
              let nextPixels = grayscalePixels(in: next, size: sampleSize)
        else { return nil }

        let width = Int(sampleSize.width)
        let height = Int(sampleSize.height)
        let axisLength = direction == .vertical ? height : width
        let minimumOverlap = max(12, Int(CGFloat(axisLength) * 0.12))
        let maximumOverlap = axisLength
        guard minimumOverlap <= maximumOverlap else { return nil }

        var primary: (match: CoarseMatch, score: Double)?
        var scored: [(candidate: CoarseMatch, score: Double)] = []
        for placement in [ScreenshotLongCapturePlacement.append, .prepend] {
            for overlap in minimumOverlap...maximumOverlap {
                guard let score = coarseScore(
                    previous: previousPixels,
                    next: nextPixels,
                    width: width,
                    height: height,
                    direction: direction,
                    placement: placement,
                    overlap: overlap
                ) else { continue }
                let match = CoarseMatch(
                    placement: placement,
                    overlap: overlap,
                    axisLength: axisLength
                )
                if score <= coarseMaximumScore {
                    scored.append((match, score))
                }
                if primary == nil
                    || score < primary!.score - 0.5
                    || (abs(score - primary!.score) <= 0.5 && overlap > primary!.match.overlap) {
                    primary = (match, score)
                }
            }
        }
        guard let primary, primary.score <= coarseMaximumScore else {
            return CoarseSearch(primary: nil, candidates: [])
        }
        let nativeAxisLength = direction == .vertical
            ? min(previous.height, next.height)
            : min(previous.width, next.width)
        return CoarseSearch(
            primary: primary.match,
            candidates: distinctCandidates(
                in: scored,
                axisLength: axisLength,
                nativeAxisLength: nativeAxisLength,
                expectedNewContent: expectedNewContent,
                minimumOverlap: minimumOverlap,
                maximumOverlap: maximumOverlap
            )
        )
    }

    /// Chooses a small, diverse set of coarse overlaps to confirm at native resolution. Neighbouring
    /// overlaps describe the same shift and one proposal per cluster is enough there, but clustering alone
    /// is not: on a page that repeats, the correct alignment and the one a whole row further down are
    /// different clusters that score the same, and keeping only the best-scoring cluster throws the correct
    /// one away. So the set is spread across the search range, always contains the alignment that continues
    /// the scroll we last saw, and always contains the longest overlap — the "the page barely moved"
    /// reading — so a stationary page can never be mistaken for one that moved a row.
    private static func distinctCandidates(
        in scored: [(candidate: CoarseMatch, score: Double)],
        axisLength: Int,
        nativeAxisLength: Int,
        expectedNewContent: Int?,
        minimumOverlap: Int,
        maximumOverlap: Int
    ) -> [CoarseMatch] {
        let separation = max(coarseRunGap, Int((Double(axisLength) * candidateSeparationFraction).rounded()))
        var selected: [ScreenshotLongCapturePlacement: [CoarseMatch]] = [:]
        for entry in scored.sorted(by: { $0.score < $1.score }) {
            let placement = entry.candidate.placement
            var existing = selected[placement] ?? []
            guard existing.count < maximumRefinedCandidates else { continue }
            guard !existing.contains(where: {
                abs($0.overlap - entry.candidate.overlap) < separation
            }) else { continue }
            existing.append(entry.candidate)
            selected[placement] = existing
        }

        let predicted = expectedNewContent.flatMap { newContent -> Int? in
            guard nativeAxisLength > 0 else { return nil }
            let nativeOverlap = min(max(nativeAxisLength - newContent, 1), nativeAxisLength - 1)
            let scaled = Int(
                (Double(nativeOverlap) * Double(axisLength) / Double(nativeAxisLength)).rounded()
            )
            return min(max(scaled, minimumOverlap), maximumOverlap)
        }
        for placement in [ScreenshotLongCapturePlacement.append, .prepend] {
            var existing = selected[placement] ?? []
            if let predicted,
               !existing.contains(where: { abs($0.overlap - predicted) < separation }) {
                existing.append(
                    CoarseMatch(placement: placement, overlap: predicted, axisLength: axisLength)
                )
            }
            if let longest = existing.map(\.overlap).max(), longest < maximumOverlap {
                existing.append(
                    CoarseMatch(placement: placement, overlap: maximumOverlap, axisLength: axisLength)
                )
            }
            selected[placement] = existing
        }
        return [ScreenshotLongCapturePlacement.append, .prepend].flatMap { selected[$0] ?? [] }
    }

    /// Builds both native-resolution axis profiles once for a `match` call so every coarse candidate
    /// reuses the same rasterized strips.
    private static func refinedProfiles(
        previous: CGImage,
        next: CGImage,
        direction: ScreenshotLongCaptureDirection
    ) -> RefinedProfiles? {
        guard let previousProfile = axisProfile(
            in: previous,
            direction: direction,
            profileLength: refinedProfileLength
        ), let nextProfile = axisProfile(
            in: next,
            direction: direction,
            profileLength: refinedProfileLength
        ) else { return nil }
        let previousAxisLength = direction == .vertical ? previous.height : previous.width
        let nextAxisLength = direction == .vertical ? next.height : next.width
        let profileLength = previousProfile.count / previousAxisLength
        guard nextProfile.count == profileLength * nextAxisLength else { return nil }
        return RefinedProfiles(
            previous: previousProfile,
            next: nextProfile,
            previousAxisLength: previousAxisLength,
            nextAxisLength: nextAxisLength,
            profileLength: profileLength
        )
    }

    /// Re-scores one coarse proposal around its estimate using native-resolution rows, so the reported
    /// overlap is exact instead of rounded to the coarse sample grid. Returns `nil` when no overlap in
    /// the window contains enough shared detail to distinguish scrolling from similar blank bands.
    private static func refinedCandidate(
        _ coarse: CoarseMatch,
        profiles: RefinedProfiles
    ) -> (overlap: Int, score: Double)? {
        let axisLength = min(profiles.previousAxisLength, profiles.nextAxisLength)
        let scale = Double(axisLength) / Double(max(coarse.axisLength, 1))
        let approximate = Int((Double(coarse.overlap) * scale).rounded())
        let radius = max(3, Int(scale.rounded(.up)) + 2)
        let lower = max(1, approximate - radius)
        let upper = min(axisLength - 1, approximate + radius)
        guard lower <= upper else { return nil }

        var best: (overlap: Int, score: Double)?
        for overlap in lower...upper {
            guard let score = refinedScore(
                previous: profiles.previous,
                next: profiles.next,
                previousAxisLength: profiles.previousAxisLength,
                nextAxisLength: profiles.nextAxisLength,
                profileLength: profiles.profileLength,
                placement: coarse.placement,
                overlap: overlap
            ) else { continue }
            if best == nil
                || score < best!.score - refinedTieTolerance
                || (abs(score - best!.score) <= refinedTieTolerance && overlap > best!.overlap) {
                best = (overlap, score)
            }
        }
        guard let best, best.score <= refinedMaximumScore else { return nil }
        return best
    }

    private static func scaledOverlap(
        previous: CGImage,
        next: CGImage,
        direction: ScreenshotLongCaptureDirection,
        coarse: CoarseMatch
    ) -> Int {
        let axisLength = min(
            direction == .vertical ? previous.height : previous.width,
            direction == .vertical ? next.height : next.width
        )
        guard axisLength > 0 else { return coarse.overlap }
        let scale = Double(axisLength) / Double(max(coarse.axisLength, 1))
        return min(max(Int((Double(coarse.overlap) * scale).rounded()), 1), axisLength)
    }

    /// Grayscale signature of every row (or column) along the scrolling axis, sampled across the cross
    /// axis. The scrolling axis keeps its native resolution so overlaps can be compared exactly, while
    /// the outer tenth of the cross axis is dropped to stay clear of scrollbars and window borders.
    private static func axisProfile(
        in image: CGImage,
        direction: ScreenshotLongCaptureDirection,
        profileLength: Int
    ) -> [UInt8]? {
        let axisLength = direction == .vertical ? image.height : image.width
        let crossLength = direction == .vertical ? image.width : image.height
        let inset = max(1, crossLength / 10)
        let usableCross = crossLength - 2 * inset
        guard axisLength >= 16, usableCross >= 16 else { return nil }
        let samples = min(profileLength, usableCross)
        let cropRect = switch direction {
        case .vertical: CGRect(x: inset, y: 0, width: usableCross, height: axisLength)
        case .horizontal: CGRect(x: 0, y: inset, width: axisLength, height: usableCross)
        }
        guard let cropped = image.cropping(to: cropRect) else { return nil }

        let width = direction == .vertical ? samples : axisLength
        let height = direction == .vertical ? axisLength : samples
        var pixels = [UInt8](repeating: 0, count: width * height)
        guard let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }
        context.interpolationQuality = .medium
        context.draw(cropped, in: CGRect(x: 0, y: 0, width: width, height: height))
        if direction == .horizontal {
            var profile = [UInt8](repeating: 0, count: pixels.count)
            for axis in 0..<axisLength {
                for cross in 0..<samples {
                    profile[axis * samples + cross] = pixels[cross * axisLength + axis]
                }
            }
            return profile
        }
        return pixels
    }

    private static func refinedScore(
        previous: [UInt8],
        next: [UInt8],
        previousAxisLength: Int,
        nextAxisLength: Int,
        profileLength: Int,
        placement: ScreenshotLongCapturePlacement,
        overlap: Int
    ) -> Double? {
        guard overlap > 0, overlap <= min(previousAxisLength, nextAxisLength) else { return nil }
        let step = max(1, overlap / refinedMaximumSampleCount)
        var difference = 0
        var gradientMagnitude = 0
        var sharedCornerContrast = 0
        var axis = step
        while axis < overlap {
            let previousAxis: Int
            let nextAxis: Int
            switch placement {
            case .append:
                previousAxis = previousAxisLength - overlap + axis
                nextAxis = axis
            case .prepend:
                previousAxis = axis
                nextAxis = nextAxisLength - overlap + axis
            }
            guard previousAxis >= step, previousAxis < previousAxisLength,
                  nextAxis >= step, nextAxis < nextAxisLength
            else { return nil }
            let previousRow = previousAxis * profileLength
            let nextRow = nextAxis * profileLength
            for cross in 0..<profileLength {
                difference += abs(Int(previous[previousRow + cross]) - Int(next[nextRow + cross]))
                let previousGradient = Int(previous[previousRow + cross])
                    - Int(previous[previousRow - step * profileLength + cross])
                let nextGradient = Int(next[nextRow + cross])
                    - Int(next[nextRow - step * profileLength + cross])
                gradientMagnitude += abs(previousGradient) + abs(nextGradient)
                // A repeated rule has contrast along only one axis; require shared corner detail.
                let crossNeighbor = max(0, cross - 1)
                let previousCrossGradient = max(
                    abs(Int(previous[previousRow + cross]) - Int(previous[previousRow + crossNeighbor])),
                    abs(Int(previous[previousRow - step * profileLength + cross])
                        - Int(previous[previousRow - step * profileLength + crossNeighbor]))
                )
                let nextCrossGradient = max(
                    abs(Int(next[nextRow + cross]) - Int(next[nextRow + crossNeighbor])),
                    abs(Int(next[nextRow - step * profileLength + cross])
                        - Int(next[nextRow - step * profileLength + crossNeighbor]))
                )
                sharedCornerContrast = max(sharedCornerContrast, min(
                    abs(previousGradient), abs(nextGradient), previousCrossGradient, nextCrossGradient
                ))
            }
            axis += step
        }
        guard sharedCornerContrast >= refinedMinimumCornerContrast else { return nil }
        // Blank space must not dilute the residual from misaligned text or repeated borders.
        return Double(difference) / Double(gradientMagnitude)
    }

    private static func samePositionScore(
        previous: [UInt8],
        next: [UInt8],
        previousAxisLength: Int,
        nextAxisLength: Int,
        profileLength: Int
    ) -> Double? {
        let overlap = min(previousAxisLength, nextAxisLength)
        guard overlap > 0 else { return nil }
        let previousOffset = previousAxisLength - overlap
        let nextOffset = nextAxisLength - overlap
        let step = max(1, overlap / refinedMaximumSampleCount)
        var difference = 0
        var gradientMagnitude = 0
        var axis = step
        while axis < overlap {
            let previousRow = (previousOffset + axis) * profileLength
            let nextRow = (nextOffset + axis) * profileLength
            for cross in 0..<profileLength {
                difference += abs(Int(previous[previousRow + cross]) - Int(next[nextRow + cross]))
                let previousGradient = Int(previous[previousRow + cross])
                    - Int(previous[previousRow - step * profileLength + cross])
                let nextGradient = Int(next[nextRow + cross])
                    - Int(next[nextRow - step * profileLength + cross])
                gradientMagnitude += abs(previousGradient) + abs(nextGradient)
            }
            axis += step
        }
        guard gradientMagnitude > 0 else { return nil }
        return Double(difference) / Double(gradientMagnitude)
    }

    private static func grayscalePixels(in image: CGImage, size: CGSize) -> [UInt8]? {
        let width = Int(size.width)
        let height = Int(size.height)
        var pixels = [UInt8](repeating: 0, count: width * height)
        guard let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return pixels
    }

    /// Coarse comparison over the downsampled frames: cheap enough to score every candidate overlap,
    /// and strict enough to reject frames that do not belong to the same page.
    private static func coarseScore(
        previous: [UInt8],
        next: [UInt8],
        width: Int,
        height: Int,
        direction: ScreenshotLongCaptureDirection,
        placement: ScreenshotLongCapturePlacement,
        overlap: Int
    ) -> Double? {
        let crossLength = direction == .vertical ? width : height
        let crossInset = max(1, crossLength / 10)
        var difference = 0
        var detailCount = 0
        var count = 0

        for axis in 0..<overlap {
            for cross in crossInset..<(crossLength - crossInset) {
                let previousAxis: Int
                let nextAxis: Int
                switch placement {
                case .append:
                    previousAxis = (direction == .vertical ? height : width) - overlap + axis
                    nextAxis = axis
                case .prepend:
                    previousAxis = axis
                    nextAxis = (direction == .vertical ? height : width) - overlap + axis
                }
                let previousIndex = direction == .vertical
                    ? previousAxis * width + cross
                    : cross * width + previousAxis
                let nextIndex = direction == .vertical
                    ? nextAxis * width + cross
                    : cross * width + nextAxis
                let previousValue = Int(previous[previousIndex])
                let nextValue = Int(next[nextIndex])
                difference += abs(previousValue - nextValue)
                if axis > 0 {
                    let previousNeighbor = direction == .vertical
                        ? previousIndex - width
                        : previousIndex - 1
                    let nextNeighbor = direction == .vertical
                        ? nextIndex - width
                        : nextIndex - 1
                    if abs(previousValue - Int(previous[previousNeighbor])) > 0
                        || abs(nextValue - Int(next[nextNeighbor])) > 0 {
                        detailCount += 1
                    }
                }
                count += 1
            }
        }
        guard count > 0, detailCount >= max(6, count / 200) else { return nil }
        return Double(difference) / Double(count)
    }
}
