import SwiftUI
import ZislaCore
import ZislaKit

struct CompactAIAttentionBadge: Equatable {
    let count: Int
    let edge: IslandEdge

    private var length: CGFloat {
        SideNoticeLayoutEngine.compactStatusWingWidth(forCount: count) + 8
    }

    static func place(count: Int, nextTo status: CGRect, along edge: IslandEdge, in bounds: CGRect)
        -> (badge: Self, frame: CGRect) {
        let vertical = edge.isVertical
        let leadingRoom = vertical ? bounds.maxY - status.maxY : status.minX - bounds.minX
        let trailingRoom = vertical ? status.minY - bounds.minY : bounds.maxX - status.maxX
        let trailing = Self(count: count, edge: vertical ? .bottom : .right)
        let useTrailing = trailingRoom >= trailing.length || trailingRoom >= leadingRoom
        let badge = useTrailing ? trailing : Self(count: count, edge: vertical ? .top : .left)
        let extensionLength = max(0, min(badge.length, useTrailing ? trailingRoom : leadingRoom))
        var frame = status
        if vertical {
            if useTrailing { frame.origin.y -= extensionLength }
            frame.size.height += extensionLength
        } else {
            if !useTrailing { frame.origin.x -= extensionLength }
            frame.size.width += extensionLength
        }
        return (badge, frame)
    }

    func divide(_ frame: CGRect, flipped: Bool) -> (badge: CGRect, status: CGRect) {
        let from: CGRectEdge = switch edge {
        case .left: .minXEdge
        case .right: .maxXEdge
        case .top: flipped ? .minYEdge : .maxYEdge
        case .bottom: flipped ? .maxYEdge : .minYEdge
        }
        let subdivision = frame.divided(atDistance: length, from: from)
        return (subdivision.slice, subdivision.remainder)
    }

    var isVertical: Bool { edge == .top || edge == .bottom }
}

struct CompactAIAttentionButton: View {
    let badge: CompactAIAttentionBadge
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            let layout = badge.isVertical ? AnyLayout(VStackLayout(spacing: 2)) : AnyLayout(HStackLayout(spacing: 4))
            layout {
                Image(systemName: "exclamationmark.circle.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.orange)
                Text(badge.count, format: .number.grouping(.never))
                    .font(.islandMicro(weight: .bold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .padding(.horizontal, 5)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("ai-attention.open")
        .accessibilityLabel(AppLocalization.text("待我处理的 AI 任务：%ld", badge.count))
        .help(AppLocalization.text("待我处理"))
    }
}
