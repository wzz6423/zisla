import SwiftUI
import ZislaCore
import ZislaKit

struct CollapsedIslandBubbleView: View {
    let item: CollapsedIslandBubbles.Item
    let settings: FeatureSettings
    let queue: SideNoticeQueue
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
                    if let progress = item.presentation.notice.progress, progress.isFinite {
                        Capsule().inset(by: 1.5).trim(from: 0, to: min(1, max(0, progress)))
                            .stroke(.green, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                            .frame(width: item.width, height: height)
                    }
                }
            } else {
                CompactPillStatusContent(presentation: item.presentation, text: item.presentation.text,
                                         edge: .top, visualizationStyle: settings.mediaVisualizationStyle,
                                         item: nil, date: .now, leadingInset: 8, queue: queue)
            }
        }
        .frame(width: item.width, height: height)
        .foregroundStyle(.white)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
        .help([title, item.presentation.text].filter { !$0.isEmpty }.joined(separator: " "))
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

    nonisolated var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        if let item {
            let geometry = IslandBubbleMorph(side: side, mainSize: mainSize, width: item.width, progress: progress)
            ZStack(alignment: .topLeading) {
                geometry.bridge.fill(.black).allowsHitTesting(false).accessibilityHidden(true)
                Capsule().fill(.black)
                    .frame(width: geometry.capsule.width, height: geometry.capsule.height)
                    .position(x: geometry.capsule.midX, y: geometry.capsule.midY)
                    .allowsHitTesting(false).accessibilityHidden(true)
                CollapsedIslandBubbleView(item: item, settings: settings, queue: queue)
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
        let tipOffset = nearEdge + height * 0.35
        guard tipOffset > 0, phase < separation else {
            bridge = Path()
            return
        }
        let rootX = edge - direction * height * 0.48
        let tipX = edge + direction * tipOffset
        let waistX = edge + direction * max(0, nearEdge) / 2
        let shoulder = height * 0.42 * min(1, (separation - phase) / 0.25)
        let waist = shoulder * (1 - 0.56 * phase / separation)
        bridge = Path { path in
            path.move(to: CGPoint(x: rootX, y: centerY - shoulder))
            path.addQuadCurve(to: CGPoint(x: waistX, y: centerY - waist),
                              control: CGPoint(x: edge, y: centerY - waist))
            path.addQuadCurve(to: CGPoint(x: tipX, y: centerY - shoulder),
                              control: CGPoint(x: tipX, y: centerY - waist))
            path.addLine(to: CGPoint(x: tipX, y: centerY + shoulder))
            path.addQuadCurve(to: CGPoint(x: waistX, y: centerY + waist),
                              control: CGPoint(x: tipX, y: centerY + waist))
            path.addQuadCurve(to: CGPoint(x: rootX, y: centerY + shoulder),
                              control: CGPoint(x: edge, y: centerY + waist))
            path.closeSubpath()
        }
    }
}
