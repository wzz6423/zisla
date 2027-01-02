import AppKit
import ZislaCore

public struct CompactPillStatusPresentation: Equatable, Sendable {
    public static let minimumThickness: CGFloat = 32
    public static let trailingInset: CGFloat = 12
    public static let maximumTextLength: CGFloat = 168
    public static let accountBalanceScrollSpeed: Double = 32
    public static let accountBalanceSideInset: CGFloat = 6
    package static let accountBalanceBubbleInset: CGFloat = 4
    package static let accountBalanceBubbleGap: CGFloat = 4
    public static let pomodoroControlsLength: CGFloat = 54
    public static let dismissButtonLength: CGFloat = 24

    public struct VerticalTextRow: Equatable, Sendable {
        public let text: String
        public let rotatesClockwise: Bool
    }

    public let priority: CompactStatusPriority?
    public let notice: IslandNotice
    public let text: String
    public let dismissalIDs: [String]
    public let aiCount: Int
    public let aiNotices: [IslandNotice]
    public let showsWaveform: Bool
    public let showsMediaIdentity: Bool
    public var isMedia: Bool { priority == .media && notice.id.hasPrefix("media-active-") }
    public var isAccountBalance: Bool { AIAccountBalanceNoticeController.isBalanceNotice(notice) }
    public var accountBalanceLines: [String] {
        guard isAccountBalance else { return [] }
        return (0..<2).compactMap { notice.metadata?["quotaLine\($0)"] }
    }
    private var accountBalanceHorizontalFont: NSFont {
        NSFont.monospacedDigitSystemFont(ofSize: accountBalanceLines.count > 1 ? 9 : 11,
                                         weight: accountBalanceLines.count > 1 ? .medium : .semibold)
    }

    public init(priority: CompactStatusPriority?, notice: IslandNotice, text: String,
                dismissalIDs: [String] = [], aiCount: Int = 0, aiNotices: [IslandNotice] = [], showsWaveform: Bool = false, showsMediaIdentity: Bool = false) {
        self.priority = priority
        self.notice = notice
        self.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        self.dismissalIDs = dismissalIDs
        self.aiCount = aiCount
        self.aiNotices = aiNotices
        self.showsWaveform = showsWaveform
        self.showsMediaIdentity = showsMediaIdentity
    }

    /// Measures the shared ring and longest summary within existing text-length bounds.
    /// Vertical edges divide the available thickness between quota lines instead of assuming horizontal text.
    public func length(thickness: CGFloat, edge: IslandEdge, text: String? = nil,
                       item: NowPlayingSnapshot? = nil, leadingInset: CGFloat = trailingInset) -> CGFloat {
        let text = (text ?? self.text).trimmingCharacters(in: .whitespacesAndNewlines)
        if isAccountBalance {
            let values = accountBalanceLines
            let lineWidth = edge.isVertical
                ? max(1, (thickness - 8 - CGFloat(max(0, values.count - 1)) * 2) / CGFloat(max(1, values.count))) : thickness
            let valueLength = values.map { Self.textLength($0, availableWidth: lineWidth, edge: edge,
                                                           font: accountBalanceHorizontalFont) }.max() ?? 0
            return leadingInset + Self.trailingInset + max(0, thickness - 8) + 6 + min(Self.maximumTextLength, valueLength)
        }
        let iconSize = max(0, thickness - 8)
        let visualLength = (showsWaveform || priority == .updateAvailable ? iconSize * 2 + 6 : iconSize)
            + Self.trailingInset + leadingInset
            + (priority == .focusCountdown ? Self.pomodoroControlsLength + 6 : 0)
            + (dismissalIDs.isEmpty ? 0 : Self.dismissButtonLength + 6)
        if priority == .focusCountdown {
            return visualLength + 6 + countdownTextLength(thickness: thickness, edge: edge)
        }
        let identityLength = mediaIdentityLength(thickness: thickness, edge: edge, text: text, item: item)
        let lyricLength = Self.textLength(text, availableWidth: thickness, edge: edge,
                                          font: NSFont.systemFont(ofSize: 11, weight: .medium))
        let textLength = identityLength + lyricLength + (identityLength > 0 && !text.isEmpty ? 6 : 0)
        guard textLength > 0 else { return visualLength }
        return visualLength + 6 + min(Self.maximumTextLength, textLength)
    }

    public func countdownTextLength(thickness: CGFloat, edge: IslandEdge) -> CGFloat {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
        let clockLength = Self.textLength(text, availableWidth: thickness, edge: edge, font: font)
        let name = notice.metadata?["timerName"] ?? ""
        let nameLength = name.isEmpty ? 0
            : min(96, Self.textLength(name, availableWidth: thickness, edge: edge, font: font)) + 6
        return clockLength + nameLength
    }

    /// Camera wings share a physical gap, so each side must fit the larger of the ring or summary.
    public func accountBalanceSideWidth(thickness: CGFloat) -> CGFloat {
        let valueWidth = accountBalanceLines.map {
            Self.textLength($0, availableWidth: thickness, edge: .top,
                            font: accountBalanceHorizontalFont)
        }.max() ?? 0
        return max(max(0, thickness - 8), min(Self.maximumTextLength, valueWidth)) + Self.accountBalanceSideInset * 2
    }

    package static func accountBalanceBubbleRingDiameter(height: CGFloat) -> CGFloat {
        max(0, height - 4)
    }

    public func accountBalanceBubbleWidth(height: CGFloat, style: MediaCompactStyle) -> CGFloat {
        let lines = accountBalanceLines
        guard style == .detailed, !lines.isEmpty else { return height }
        let font = accountBalanceHorizontalFont
        let valueWidth = lines.map { Self.textLength($0, availableWidth: height, edge: .top, font: font) }.max() ?? 0
        let frameWidth = Self.accountBalanceBubbleRingDiameter(height: height)
            + Self.accountBalanceBubbleGap + Self.accountBalanceBubbleInset * 2
        return max(height, min(200, frameWidth + valueWidth))
    }

    /// A one-pass summary must reach its tail before either expiry or the next pinned account.
    public func accountBalanceReadingSeconds(thickness: CGFloat, edge: IslandEdge) -> Double {
        let lines = accountBalanceLines
        let font = accountBalanceHorizontalFont
        let verticalWidth = max(1, (thickness - 8 - CGFloat(max(0, lines.count - 1)) * 2) / CGFloat(max(1, lines.count)))
        let travel = lines.map { line -> CGFloat in
            if edge.isVertical {
                let full = CGFloat(Self.verticalTextRows(line, availableWidth: verticalWidth,
                                                         availableHeight: CGFloat(line.count) * 14).count) * 14 - 1
                return max(0, full)
            }
            return ceil((line as NSString).size(withAttributes: [.font: font]).width)
        }.max() ?? 0
        return Double(travel) / Self.accountBalanceScrollSpeed + 2.4
    }

    public func mediaIdentityLength(thickness: CGFloat, edge: IslandEdge, text: String,
                                    item: NowPlayingSnapshot?) -> CGFloat {
        guard showsMediaIdentity, let item, item.hasSyncedLyrics else { return 0 }
        let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let artist = item.artist.trimmingCharacters(in: .whitespacesAndNewlines)
        let width = edge.isVertical && !artist.isEmpty ? thickness / 2 : thickness
        let titleLength = Self.textLength(title, availableWidth: width, edge: edge,
                                          font: NSFont.systemFont(ofSize: 10.5, weight: .regular))
        let artistLength = Self.textLength(artist, availableWidth: width, edge: edge,
                                           font: NSFont.systemFont(ofSize: 8.5, weight: .regular))
        return min(Self.maximumTextLength / (text.isEmpty ? 1 : 2), max(titleLength, artistLength))
    }

    private static func textLength(_ text: String, availableWidth: CGFloat, edge: IslandEdge,
                                   font: NSFont) -> CGFloat {
        if edge.isVertical {
            return CGFloat(verticalTextRows(text, availableWidth: availableWidth,
                                            availableHeight: maximumTextLength).count) * 14
        }
        return ceil((text as NSString).size(withAttributes: [.font: font]).width)
    }

    public static func verticalTextRows(_ text: String, availableWidth: CGFloat, availableHeight: CGFloat) -> [VerticalTextRow] {
        guard availableWidth.isFinite, availableWidth > 0,
              availableHeight.isFinite, availableHeight >= 14 else { return [] }
        let brackets = "()（）[]［］【】{}｛｝〈〉《》「」『』〔〕〖〗〘〙〚〛"
        let font = NSFont.systemFont(ofSize: 11, weight: .medium)
        var rows: [VerticalTextRow] = []
        var run = ""
        func append(_ value: String) {
            rows.append(VerticalTextRow(text: value,
                                        rotatesClockwise: value.count == 1 && brackets.contains(value)))
        }
        func width(_ value: String) -> CGFloat {
            ceil((value as NSString).size(withAttributes: [.font: font]).width)
        }
        func flushRun() {
            guard !run.isEmpty else { return }
            if width(run) <= availableWidth {
                append(run)
            } else {
                var chunk = ""
                for character in run {
                    let value = String(character)
                    if brackets.contains(value) {
                        if !chunk.isEmpty { append(chunk); chunk = "" }
                        append(value)
                    } else {
                        if !chunk.isEmpty, width(chunk + value) > availableWidth {
                            append(chunk)
                            chunk = ""
                        }
                        chunk += value
                    }
                }
                if !chunk.isEmpty { append(chunk) }
            }
            run = ""
        }
        for character in text where !character.isWhitespace {
            let horizontal = character.isNumber || character.unicodeScalars.allSatisfy {
                CharacterSet.punctuationCharacters.contains($0) || CharacterSet.symbols.contains($0)
            }
            if horizontal {
                run.append(character)
            } else {
                flushRun()
                append(String(character))
            }
        }
        flushRun()
        let capacity = Int(min(CGFloat(rows.count), availableHeight / 14))
        guard rows.count > capacity else { return rows }
        return Array(rows.prefix(capacity - 1)) + [VerticalTextRow(text: "…", rotatesClockwise: false)]
    }
}
