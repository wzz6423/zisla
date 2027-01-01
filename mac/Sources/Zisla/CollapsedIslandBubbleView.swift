import SwiftUI
import ZislaCore
import ZislaKit

struct CollapsedIslandBubbleView: View {
    let item: CollapsedIslandBubbles.Item
    let settings: FeatureSettings
    let queue: SideNoticeQueue
    var onOpenIMNotifications: () -> Void = {}
    var onOpenNoticeApp: (String) -> Void = { _ in }
    private let height = CollapsedIslandBubbles.height

    var body: some View {
        Group {
            if item.id == CollapsedIslandBubbles.microphoneMuteID {
                MicrophoneMuteMarker()
            } else if item.presentation.isAccountBalance {
                CompactAIAccountBalanceBar(notice: item.presentation.notice, height: height,
                                           ringOnly: settings.aiAccountBalanceCompactStyle == .compact, isBubble: true)
            } else if item.presentation.priority == .browserDownload || item.presentation.priority == .videoDownload {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.down")
                    Text(item.count > 999 ? "999+" : String(item.count)).monospacedDigit()
                }
                .font(.system(size: 11, weight: .semibold))
                .overlay {
                    if CollapsedIslandBubbleDebug.mode == CollapsedIslandBubbleDebug.downloadMode,
                       item.presentation.notice.id == CollapsedIslandBubbleDebug.downloadPreview.id {
                        TimelineView(.animation(minimumInterval: 1 / 30)) { context in
                            let elapsed = context.date.timeIntervalSince(item.presentation.notice.createdAt)
                            downloadOutline(CollapsedIslandBubbleDebug.downloadProgress(elapsed: elapsed))
                        }
                    } else if let progress = item.presentation.notice.progress, progress.isFinite {
                        downloadOutline(progress)
                    }
                }
            } else {
                CompactPillStatusContent(presentation: item.presentation, text: item.presentation.text,
                                         edge: .top, visualizationStyle: settings.mediaVisualizationStyle,
                                         item: nil, date: .now, leadingInset: 8,
                                         onOpenIMNotifications: onOpenIMNotifications, queue: queue,
                                         onOpenNoticeApp: onOpenNoticeApp)
            }
        }
        .frame(width: item.width, height: height)
        .foregroundStyle(.white)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
        .help([title, item.presentation.text].filter { !$0.isEmpty }.joined(separator: " "))
    }

    private func downloadOutline(_ progress: Double) -> some View {
        Capsule().inset(by: 1.5).trim(from: 0, to: min(1, max(0, progress)))
            .stroke(.green, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            .frame(width: item.width, height: height)
            .rotationEffect(.degrees(180))
    }

    @Environment(\.locale) private var locale

    private var title: String {
        let title = item.presentation.notice.title
        return item.id == CollapsedIslandBubbles.microphoneMuteID ? AppLocalization.string(title, locale: locale) : title
    }
}

struct CollapsedIslandBubbleSlot: View, Animatable {
    var progress: CGFloat
    let side: NoticeSide
    let mainSize: CGSize
    let item: CollapsedIslandBubbles.Item?
    let settings: FeatureSettings
    let queue: SideNoticeQueue
    var onOpenNoticeApp: (String) -> Void = { _ in }
    var notchBackground: IslandNotchBackground? = nil
    var onOpenIMNotifications: () -> Void = {}

    var effectiveNotchBackground: IslandNotchBackground {
        notchBackground ?? settings.islandNotchBackground
    }

    nonisolated var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        if let item {
            let geometry = IslandBubbleMorph(side: side, mainSize: mainSize, width: item.width, progress: progress)
            let bounds = geometry.surfaceBounds
            ZStack(alignment: .topLeading) {
                IslandCollapsedMaterial(style: effectiveNotchBackground, cornerRadius: CollapsedIslandBubbles.height / 2)
                    .frame(width: bounds.width, height: bounds.height)
                    .clipShape(geometry.surfaceShape)
                    .position(x: bounds.midX, y: bounds.midY)
                    .environment(\.colorScheme, .dark)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                CollapsedIslandBubbleView(item: item, settings: settings, queue: queue,
                                          onOpenIMNotifications: onOpenIMNotifications,
                                          onOpenNoticeApp: onOpenNoticeApp)
                    .mask { Capsule().frame(width: geometry.capsule.width, height: geometry.capsule.height) }
                    .position(x: geometry.capsule.midX, y: geometry.capsule.midY)
                    .opacity(geometry.contentOpacity)
                    .allowsHitTesting(progress >= 1)
                    .accessibilityHidden(progress < 1)
            }
            .frame(width: mainSize.width, height: mainSize.height)
            .opacity(progress > 0 ? 1 : 0)
        }
    }
}

struct IslandBubbleMorph {
    let capsule: CGRect
    let bridge: Path
    let surfaceBounds: CGRect
    let surfaceShape: Path
    let contentOpacity: Double

    init(side: NoticeSide, mainSize: CGSize, width: CGFloat, progress: CGFloat) {
        let phase = min(1, max(0, progress))
        let height = CollapsedIslandBubbles.height
        let direction: CGFloat = side == .left ? -1 : 1
        let edge = side == .left ? 0 : mainSize.width
        let centerY = mainSize.height / 2
        let widthAtPhase = height + (width - height) * phase
        let travelPhase = phase * (2 - phase)
        let nearEdge = -height + (height + CollapsedIslandBubbles.gap) * travelPhase
        let centerX = edge + direction * (nearEdge + widthAtPhase / 2)
        capsule = CGRect(x: centerX - widthAtPhase / 2, y: centerY - height / 2,
                         width: widthAtPhase, height: height)
        let contentPhase = min(1, max(0, (phase - 0.57) / 0.43))
        contentOpacity = Double(contentPhase * contentPhase)

        let separation: CGFloat = 0.9
        let tipOffset = nearEdge + height * 0.22
        if tipOffset > 0, phase < separation {
            let rootX = edge - direction * height * 0.22
            let tipX = edge + direction * tipOffset
            let span = tipX - rootX
            let fade = min(1, (separation - phase) / 0.25)
            let rootHalf = height * 0.48 * fade
            let tipHalf = rootHalf * 0.3
            let c1X = rootX + span * 0.4
            let c2X = rootX + span * 0.75
            let c1Half = tipHalf + (rootHalf - tipHalf) * 0.28
            // Keep clockwise winding on both sides so capsule union and non-zero fills stay solid.
            let leftX = min(rootX, tipX)
            let rightX = max(rootX, tipX)
            let leftHalf = side == .left ? tipHalf : rootHalf
            let rightHalf = side == .left ? rootHalf : tipHalf
            let topC1X = side == .left ? c2X : c1X
            let topC2X = side == .left ? c1X : c2X
            let topC1Half = side == .left ? tipHalf : c1Half
            let topC2Half = side == .left ? c1Half : tipHalf
            bridge = Path { path in
                path.move(to: CGPoint(x: leftX, y: centerY - leftHalf))
                path.addCurve(to: CGPoint(x: rightX, y: centerY - rightHalf),
                              control1: CGPoint(x: topC1X, y: centerY - topC1Half),
                              control2: CGPoint(x: topC2X, y: centerY - topC2Half))
                path.addLine(to: CGPoint(x: rightX, y: centerY + rightHalf))
                path.addCurve(to: CGPoint(x: leftX, y: centerY + leftHalf),
                              control1: CGPoint(x: topC2X, y: centerY + topC2Half),
                              control2: CGPoint(x: topC1X, y: centerY + topC1Half))
                path.closeSubpath()
            }
        } else {
            bridge = Path()
        }

        surfaceBounds = bridge.isEmpty ? capsule : capsule.union(bridge.boundingRect)
        let localCapsule = capsule.offsetBy(dx: -surfaceBounds.minX, dy: -surfaceBounds.minY)
        let capsulePath = Capsule(style: .continuous).path(in: localCapsule)
        surfaceShape = bridge.isEmpty ? capsulePath
            : capsulePath.union(bridge.offsetBy(dx: -surfaceBounds.minX, dy: -surfaceBounds.minY))
    }
}
