import SwiftUI
import ZislaCore
import ZislaKit

struct PermissionProgressSection<Title: View>: View {
    @ObservedObject var coordinator: OnboardingPermissionCoordinator
    let performAction: (OnboardingPermissionItem) -> Void
    var settingsOpenFailure: OnboardingPermissionID?
    var explanation: String?
    var scrollsList = false
    @ViewBuilder var title: () -> Title

    @Environment(\.locale) private var locale

    private var grantedCount: Int {
        coordinator.permissions.filter { $0.status == .granted }.count
    }

    var body: some View {
        if scrollsList {
            GeometryReader { geometry in
                HStack(alignment: .top, spacing: 28) {
                    VStack(alignment: .leading, spacing: 18) {
                        titleColumn
                        ScrollView(.vertical) { list }
                            .thinScrollChrome(scrollerStyle: .overlay)
                            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    PermissionProgressArc(
                        grantedCount: grantedCount,
                        totalCount: coordinator.permissions.count,
                        locale: locale
                    )
                    .padding(.top, 56)
                    .frame(width: min(max(300, geometry.size.height * 0.48), geometry.size.width * 0.46))
                    .frame(maxHeight: .infinity)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 18) {
                titleColumn
                list
            }
        }
    }

    private var titleColumn: some View {
        VStack(alignment: .leading, spacing: 6) {
            title()
            if let explanation {
                AppLocalizedText(explanation)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
            }
        }
    }

    private var list: some View {
        PermissionListView(
            performAction: performAction,
            coordinator: coordinator,
            settingsOpenFailure: settingsOpenFailure
        )
    }
}

struct PermissionProgressArc: View {
    let grantedCount: Int
    let totalCount: Int
    let locale: Locale

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            let bounds = CGRect(origin: .zero, size: geometry.size)
            let arcBounds = PermissionProgressArcGeometry.arcRect(in: bounds)
            let radius = arcBounds.width / 2
            let lineWidth = max(14, min(32, arcBounds.width * 0.1))
            let rotation = PermissionProgressArcGeometry.rotation(grantedCount: grantedCount)

            ZStack {
                ZStack {
                    ForEach(0..<4, id: \.self) { index in
                        PermissionProgressArcSegment(centerDegrees: CGFloat(index) * 90)
                            .stroke(
                                Color.primary.opacity(0.14),
                                style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                            )
                    }
                    let greenCenters = PermissionProgressArcGeometry.greenSegmentCenters(
                        grantedCount: grantedCount,
                        totalCount: totalCount,
                        rotation: rotation
                    )
                    ForEach(Array(greenCenters.enumerated()), id: \.offset) { _, centerDegrees in
                        PermissionProgressArcSegment(centerDegrees: centerDegrees)
                            .stroke(
                                Color.zislaSuccess.gradient,
                                style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                            )
                    }
                }
                .frame(width: arcBounds.width, height: arcBounds.height)
                .rotationEffect(.degrees(rotation))
                .animation(reduceMotion ? nil : ZislaMotion.selection, value: grantedCount)
                .position(x: arcBounds.midX, y: arcBounds.midY)

                VStack(spacing: 2) {
                    Text("\(grantedCount)/\(totalCount)")
                        .font(.system(size: max(28, min(72, radius * 0.34)), weight: .semibold))
                        .monospacedDigit()
                        .contentTransition(reduceMotion ? .identity : .numericText())
                        .animation(reduceMotion ? nil : ZislaMotion.selection, value: grantedCount)
                    Text(AppLocalization.string("已授权", locale: locale))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .position(x: arcBounds.midX - radius * 0.42, y: arcBounds.midY)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(AppLocalization.string("已授权", locale: locale)) \(grantedCount)/\(totalCount)"))
        .accessibilityValue(Text("\(grantedCount)/\(totalCount)"))
        .accessibilityIdentifier("permission-progress-gauge")
    }
}

struct PermissionProgressArcGeometry {
    static let segmentGapDegrees: CGFloat = 9

    static func rotation(grantedCount: Int) -> CGFloat {
        CGFloat(grantedCount) * 90
    }

    static func greenSegmentCount(grantedCount: Int, totalCount: Int) -> Int {
        guard grantedCount > 0, totalCount > 0 else { return 0 }
        let clampedGranted = min(grantedCount, totalCount)
        let remaining = totalCount - clampedGranted
        return min(clampedGranted, max(1, 3 - remaining))
    }

    static func greenSegmentCenters(grantedCount: Int, totalCount: Int, rotation: CGFloat) -> [CGFloat] {
        let count = greenSegmentCount(grantedCount: grantedCount, totalCount: totalCount)
        let visibleTopToBottom: [CGFloat] = [270, 180, 90]
        return visibleTopToBottom.prefix(count).map { $0 - rotation }
    }

    static func arcRect(in bounds: CGRect) -> CGRect {
        let padding: CGFloat = 24
        let radius = max(0, min(bounds.width - padding, (bounds.height - padding * 2) / 2))
        let diameter = radius * 2
        let centerX = bounds.maxX
        return CGRect(x: centerX - radius, y: bounds.midY - radius, width: diameter, height: diameter)
    }
}

private struct PermissionProgressArcSegment: Shape {
    let centerDegrees: CGFloat

    func path(in rect: CGRect) -> Path {
        let span = (90 - PermissionProgressArcGeometry.segmentGapDegrees) / 2
        var path = Path()
        path.addArc(
            center: CGPoint(x: rect.midX, y: rect.midY),
            radius: min(rect.width, rect.height) / 2,
            startAngle: .degrees(centerDegrees - span),
            endAngle: .degrees(centerDegrees + span),
            clockwise: false
        )
        return path
    }
}
