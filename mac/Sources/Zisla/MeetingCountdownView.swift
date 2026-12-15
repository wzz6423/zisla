import SwiftUI
import ZislaCore
import ZislaKit

struct CompactMeetingCountdownBar: View {
    let notice: IslandNotice
    let height: CGFloat
    var centerWidth: CGFloat = 0
    let onJoin: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulseID = 0

    var body: some View {
        Button(action: onJoin) {
            GeometryReader { proxy in
                let wingWidth = max(0, (proxy.size.width - centerWidth) / 2)
                HStack(spacing: 0) {
                    Image(systemName: "video.fill")
                        .symbolEffect(.pulse, options: .speed(0.7), value: pulseID)
                        .frame(width: wingWidth, alignment: .leading)
                    Color.clear.frame(width: centerWidth)
                    Text(notice.detail ?? "")
                        .monospacedDigit()
                        .modifier(IslandReadingMotion(value: notice.detail, countsDown: true))
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                        .frame(width: wingWidth, alignment: .trailing)
                        .clipped()
                }
                .frame(height: proxy.size.height)
            }
            .font(.system(size: min(14, height * 0.52), weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle(hoverScale: 1.015, pressedScale: 0.98))
        .onChange(of: notice) { old, new in
            if !reduceMotion, Self.entersFinalMinute(from: old, to: new) { pulseID += 1 }
        }
        .accessibilityLabel(accessibilityText)
        .help(accessibilityText)
    }

    static func entersFinalMinute(from old: IslandNotice, to new: IslandNotice) -> Bool {
        // MeetingCountdown emits zero-padded MM:SS until the localized in-progress label takes over.
        guard old.id == new.id, let previous = old.detail, let current = new.detail else { return false }
        return previous > "01:00" && previous <= "10:00" && current > "00:00" && current <= "01:00"
    }

    private var accessibilityText: String {
        AppLocalization.text("加入会议：%@ · %@", notice.title, notice.detail ?? "")
    }
}
