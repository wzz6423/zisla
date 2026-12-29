import AppKit
import CoreGraphics
import SwiftUI

/// Eight directional resize positions shared across screenshot selection, annotations, and recording canvas boxes.
enum BoundingBoxHandleDirection: Hashable, CaseIterable, Sendable {
    case topLeft
    case top
    case topRight
    case right
    case bottomRight
    case bottom
    case bottomLeft
    case left

    init(selectionHandle: ScreenshotSelectionHandle) {
        switch selectionHandle {
        case .topLeft: self = .topLeft
        case .top: self = .top
        case .topRight: self = .topRight
        case .right: self = .right
        case .bottomRight: self = .bottomRight
        case .bottom: self = .bottom
        case .bottomLeft: self = .bottomLeft
        case .left: self = .left
        }
    }

    init?(annotationHandle: ScreenshotAnnotationEditHandle) {
        switch annotationHandle {
        case .topLeft: self = .topLeft
        case .top: self = .top
        case .topRight: self = .topRight
        case .right: self = .right
        case .bottomRight: self = .bottomRight
        case .bottom: self = .bottom
        case .bottomLeft: self = .bottomLeft
        case .left: self = .left
        case .rotation, .textStart, .textEnd: return nil
        }
    }

    init?(recordingHandle: RecordingCanvasHandle) {
        switch recordingHandle {
        case .topLeft: self = .topLeft
        case .topRight: self = .topRight
        case .bottomRight: self = .bottomRight
        case .bottomLeft: self = .bottomLeft
        case .start, .end: return nil
        }
    }

    var isCorner: Bool {
        switch self {
        case .topLeft, .topRight, .bottomRight, .bottomLeft: true
        case .top, .right, .bottom, .left: false
        }
    }

    var isWest: Bool { self == .topLeft || self == .left || self == .bottomLeft }
    var isNorth: Bool { self == .topLeft || self == .top || self == .topRight }
    var showsWidthPill: Bool { isCorner || self == .left || self == .right }
    var showsHeightPill: Bool { isCorner || self == .top || self == .bottom }
}

/// Pure geometry and spring physics for bounding-box selection handles, center-axis guides,
/// and handle-anchored dimension pills.
enum BoundingBoxResizeGeometry {
    static let springStiffness: Double = 550
    static let springDamping: Double = 34
    static let springSubsteps = 4
    static let springMaxDT: TimeInterval = 0.032
    static let springSettleThreshold: Double = 0.002

    static let outlineDashPattern: [CGFloat] = [4, 3]
    static let guideDashPattern: [CGFloat] = [1.2, 3]

    static let springAnimation: Animation = .interpolatingSpring(
        mass: 1,
        stiffness: springStiffness,
        damping: springDamping
    )

    /// Semi-implicit 4-substep damped spring channel (`a = 550*(target - value) - 34*v`).
    struct SpringChannel: Equatable, Sendable {
        var value: Double = 0
        var velocity: Double = 0
        var target: Double = 0

        var isSettled: Bool {
            abs(value - target) + abs(velocity) <= BoundingBoxResizeGeometry.springSettleThreshold
        }

        mutating func snap() {
            value = target
            velocity = 0
        }

        /// Advances the spring by `dt` seconds. Returns `true` while still moving.
        @discardableResult
        mutating func step(dt rawDT: TimeInterval, reduceMotion: Bool = false) -> Bool {
            guard !reduceMotion else {
                snap()
                return false
            }
            guard rawDT.isFinite, rawDT > 0 else { return !isSettled }
            let clampedDT = min(rawDT, BoundingBoxResizeGeometry.springMaxDT)
            let substep = clampedDT / Double(BoundingBoxResizeGeometry.springSubsteps)
            for _ in 0..<BoundingBoxResizeGeometry.springSubsteps {
                let acceleration = BoundingBoxResizeGeometry.springStiffness * (target - value)
                    - BoundingBoxResizeGeometry.springDamping * velocity
                velocity += acceleration * substep
                value += velocity * substep
            }
            if isSettled {
                snap()
                return false
            }
            return true
        }
    }

    struct AxisGuide: Equatable, Sendable {
        let start: CGPoint
        let end: CGPoint
    }

    struct DimensionPillPlacement: Equatable, Sendable {
        enum Axis: Hashable, Sendable {
            case width
            case height
        }

        let axis: Axis
        let value: Int
        let position: CGPoint
    }

    /// Dragging handle always owns focus over hovering handles.
    static func activeHandle<Handle: Equatable>(dragging: Handle?, hovered: Handle?) -> Handle? {
        dragging ?? hovered
    }

    /// Returns the anchor point for `direction` on `rect`.
    static func anchor(for direction: BoundingBoxHandleDirection, in rect: CGRect) -> CGPoint {
        let normalized = rect.standardized
        return switch direction {
        case .topLeft: CGPoint(x: normalized.minX, y: normalized.minY)
        case .top: CGPoint(x: normalized.midX, y: normalized.minY)
        case .topRight: CGPoint(x: normalized.maxX, y: normalized.minY)
        case .right: CGPoint(x: normalized.maxX, y: normalized.midY)
        case .bottomRight: CGPoint(x: normalized.maxX, y: normalized.maxY)
        case .bottom: CGPoint(x: normalized.midX, y: normalized.maxY)
        case .bottomLeft: CGPoint(x: normalized.minX, y: normalized.maxY)
        case .left: CGPoint(x: normalized.minX, y: normalized.midY)
        }
    }

    /// Returns a center-axis guide for edge-midpoint drags, or `nil` for corner drags.
    static func axisGuide(for direction: BoundingBoxHandleDirection, in rect: CGRect) -> AxisGuide? {
        let normalized = rect.standardized
        guard normalized.width > 0, normalized.height > 0 else { return nil }
        switch direction {
        case .left, .right:
            return AxisGuide(
                start: CGPoint(x: normalized.minX, y: normalized.midY),
                end: CGPoint(x: normalized.maxX, y: normalized.midY)
            )
        case .top, .bottom:
            return AxisGuide(
                start: CGPoint(x: normalized.midX, y: normalized.minY),
                end: CGPoint(x: normalized.midX, y: normalized.maxY)
            )
        case .topLeft, .topRight, .bottomRight, .bottomLeft:
            return nil
        }
    }

    /// Computes clamped handle-anchored width/height pills using inward `32pt` / `25pt` offsets.
    static func dimensionPills(
        for direction: BoundingBoxHandleDirection,
        in rect: CGRect,
        displaySize: CGSize? = nil,
        clampBounds: CGRect
    ) -> [DimensionPillPlacement] {
        let normalized = rect.standardized
        return dimensionPills(
            for: direction,
            anchor: anchor(for: direction, in: normalized),
            displaySize: displaySize ?? normalized.size,
            clampBounds: clampBounds
        )
    }

    /// Computes clamped width/height pills relative to an explicit handle anchor (used for rotated boxes).
    static func dimensionPills(
        for direction: BoundingBoxHandleDirection,
        anchor point: CGPoint,
        displaySize reported: CGSize,
        clampBounds: CGRect
    ) -> [DimensionPillPlacement] {
        guard point.x.isFinite, point.y.isFinite,
              reported.width.isFinite, reported.height.isFinite,
              reported.width > 0, reported.height > 0 else { return [] }
        let horizontalPadding: CGFloat = 24
        let verticalPadding: CGFloat = 12
        let minX = clampBounds.minX + horizontalPadding
        let maxX = max(minX, clampBounds.maxX - horizontalPadding)
        let minY = clampBounds.minY + verticalPadding
        let maxY = max(minY, clampBounds.maxY - verticalPadding)
        func clamped(_ candidate: CGPoint) -> CGPoint {
            CGPoint(
                x: min(max(candidate.x, minX), maxX),
                y: min(max(candidate.y, minY), maxY)
            )
        }

        var placements: [DimensionPillPlacement] = []
        if direction.showsWidthPill {
            let candidate = CGPoint(
                x: point.x + (direction.isWest ? 32 : -32),
                y: point.y
            )
            placements.append(DimensionPillPlacement(
                axis: .width,
                value: max(1, Int(reported.width.rounded())),
                position: clamped(candidate)
            ))
        }
        if direction.showsHeightPill {
            let candidate = CGPoint(
                x: point.x,
                y: point.y + (direction.isNorth ? 25 : -25)
            )
            placements.append(DimensionPillPlacement(
                axis: .height,
                value: max(1, Int(reported.height.rounded())),
                position: clamped(candidate)
            ))
        }
        return placements
    }

    /// Spring scale multiplier shared by blue circular resize and corner-radius handles.
    static func circleHandleScale(isActive: Bool, isDragging: Bool, reduceMotion: Bool) -> CGFloat {
        guard !reduceMotion else { return 1 }
        if isDragging { return 1.22 }
        return isActive ? 1.14 : 1
    }
}

/// Crisp Zisla Blue circular resize handle with subtle damped spring scale on hover and drag.
struct BoundingBoxCircleHandle: View {
    var diameter: CGFloat = 12
    var strokeWidth: CGFloat = 2
    var isActive: Bool
    var isDragging: Bool
    var hitSize: CGFloat = 28

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let animation = reduceMotion ? nil : BoundingBoxResizeGeometry.springAnimation
        let scale = BoundingBoxResizeGeometry.circleHandleScale(
            isActive: isActive,
            isDragging: isDragging,
            reduceMotion: reduceMotion
        )
        let pulse = isDragging && !reduceMotion
        Circle()
            .fill(BorderBeamPalette.coreBlue)
            .overlay(Circle().stroke(.white, lineWidth: strokeWidth))
            .shadow(color: BorderBeamPalette.coreBlue.opacity(pulse ? 0.38 : 0.18), radius: pulse ? 3 : 1.5)
            .frame(width: diameter, height: diameter)
            .scaleEffect(scale)
            .frame(width: hitSize, height: hitSize)
            .contentShape(Rectangle())
            .animation(animation, value: isActive)
            .animation(animation, value: isDragging)
    }
}

/// High-contrast Zisla Blue dashed selection border (`[4, 3]`) without a muddy black backing ring.
struct BoundingBoxDashedOutline<OutlineShape: Shape>: View {
    let shape: OutlineShape
    var lineWidth: CGFloat = 1.5
    var dashPhase: CGFloat = 0

    var body: some View {
        ZStack {
            shape
                .stroke(Color.white.opacity(0.42), lineWidth: lineWidth + 0.8)
            shape
                .stroke(
                    BorderBeamPalette.coreBlue,
                    style: StrokeStyle(
                        lineWidth: lineWidth,
                        dash: BoundingBoxResizeGeometry.outlineDashPattern,
                        dashPhase: dashPhase
                    )
                )
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Dotted center-axis guide displayed while resizing along a horizontal or vertical edge midpoint.
struct BoundingBoxAxisGuideOverlay: View {
    let guide: BoundingBoxResizeGeometry.AxisGuide?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if let guide {
                let path = Path { path in
                    path.move(to: guide.start)
                    path.addLine(to: guide.end)
                }
                ZStack {
                    path.stroke(
                        Color.white.opacity(0.32),
                        style: StrokeStyle(lineWidth: 1.8, dash: BoundingBoxResizeGeometry.guideDashPattern)
                    )
                    path.stroke(
                        BorderBeamPalette.coreBlue.opacity(0.76),
                        style: StrokeStyle(lineWidth: 1, dash: BoundingBoxResizeGeometry.guideDashPattern)
                    )
                }
                .transition(reduceMotion ? .identity : .opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: guide)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Handle-anchored live integer width/height capsules that pop in while resizing.
struct BoundingBoxDimensionPillsOverlay: View {
    let placements: [BoundingBoxResizeGeometry.DimensionPillPlacement]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(placements, id: \.axis) { placement in
                Text("\(placement.value)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .frame(height: 18)
                    .background(BorderBeamPalette.coreBlue, in: Capsule())
                    .overlay(Capsule().stroke(Color.white.opacity(0.35), lineWidth: 0.75))
                    .shadow(color: BorderBeamPalette.coreBlue.opacity(0.28), radius: 2.5, y: 1)
                    .fixedSize()
                    .position(placement.position)
                    .transition(
                        reduceMotion
                            ? .identity
                            : .opacity.combined(with: .scale(scale: 0.85))
                    )
            }
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.18), value: placements.map(\.axis))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Zisla Blue circular rotation handle matching the corner resize handles.
struct BoundingBoxRotationHandle: View {
    var isHovered: Bool
    var isActive: Bool
    var size: CGFloat = 12
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let scale = BoundingBoxResizeGeometry.circleHandleScale(
            isActive: isHovered,
            isDragging: isActive,
            reduceMotion: reduceMotion
        )
        ZStack {
            Circle()
                .fill(BorderBeamPalette.coreBlue)
                .shadow(color: BorderBeamPalette.coreBlue.opacity(isActive ? 0.38 : 0.2), radius: isActive ? 2.5 : 1.5)
            Circle()
                .stroke(Color.white, lineWidth: 1.2)
            Image(systemName: "arrow.clockwise")
                .font(.system(size: max(6, size * 0.54), weight: .bold))
                .foregroundStyle(Color.white)
        }
        .frame(width: size, height: size)
        .scaleEffect(scale)
        .animation(reduceMotion ? nil : BoundingBoxResizeGeometry.springAnimation, value: isHovered)
        .animation(reduceMotion ? nil : BoundingBoxResizeGeometry.springAnimation, value: isActive)
    }
}

/// Ephemeral settle pulse drawn on the interactive canvas when a new shape annotation commits.
struct AnnotationCommitSettlePulse: View {
    let rect: CGRect
    let cornerRadius: CGFloat
    let isEllipse: Bool
    let tint: Color

    @State private var progress: CGFloat = 0

    var body: some View {
        Group {
            if isEllipse {
                Ellipse()
                    .stroke(tint.opacity(Double(0.75 * (1 - progress))), lineWidth: 2.2 * (1 - progress * 0.45))
            } else {
                RoundedRectangle(cornerRadius: cornerRadius, style: .circular)
                    .stroke(tint.opacity(Double(0.75 * (1 - progress))), lineWidth: 2.2 * (1 - progress * 0.45))
            }
        }
        .frame(width: rect.width, height: rect.height)
        .scaleEffect(1 + progress * 0.045)
        .position(x: rect.midX, y: rect.midY)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            withAnimation(.easeOut(duration: 0.34)) {
                progress = 1
            }
        }
    }
}
