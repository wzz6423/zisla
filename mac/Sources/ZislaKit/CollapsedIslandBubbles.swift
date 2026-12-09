import CoreGraphics
import ZislaCore

public struct CollapsedIslandBubbles: Equatable, Sendable {
    public static let height: CGFloat = 24
    public static let gap: CGFloat = 6
    public static let microphoneMuteID = "system-av-microphone-muted"

    public struct Item: Identifiable, Equatable, Sendable {
        public let id: String
        public let presentation: CompactPillStatusPresentation
        public let side: NoticeSide
        public let count: Int
        public let width: CGFloat

        public init(id: String, presentation: CompactPillStatusPresentation, side: NoticeSide, count: Int, width: CGFloat) {
            self.id = id
            self.presentation = presentation
            self.side = side
            self.count = count
            self.width = width
        }
    }

    public let items: [Item]
    public let mainNotices: [IslandNotice]

    public static func isEnabled(in settings: FeatureSettings) -> Bool {
        settings.collapsedIslandBubblesEnabled
            && (settings.islandLayoutStyle == .notch || settings.islandPlacement.mode == .camera)
    }

    public static func mainNotices(from notices: [IslandNotice], settings: FeatureSettings) -> [IslandNotice] {
        guard settings.sideNoticesEnabled, isEnabled(in: settings) else { return notices }
        return notices.filter {
            !AIAccountBalanceNoticeController.isBalanceNotice($0)
                && !$0.id.hasPrefix("browser-download-") && !$0.id.hasPrefix("video-download-")
                && SideNoticeLayoutEngine.transientCompactPresentation(for: [$0]) == nil
        }
    }

    public init(notices: [IslandNotice], settings: FeatureSettings, browserDownloadCount: Int = 0,
                microphoneMuted: Bool = false) {
        guard Self.isEnabled(in: settings) else {
            items = []
            mainNotices = notices
            return
        }

        let height = Self.height
        var selectedItems: [Item] = []
        func append(_ presentation: CompactPillStatusPresentation, count: Int = 1, width: CGFloat, id: String? = nil) {
            guard selectedItems.count < 2 else { return }
            let preferred = presentation.notice.side
            let side = selectedItems.contains { $0.side == preferred }
                ? (preferred == .left ? NoticeSide.right : .left) : preferred
            selectedItems.append(Item(id: id ?? presentation.notice.id, presentation: presentation,
                                      side: side, count: count, width: width))
        }

        if microphoneMuted {
            let notice = IslandNotice(id: Self.microphoneMuteID, title: "麦克风已静音", createdAt: .distantPast)
            append(CompactPillStatusPresentation(priority: .transient, notice: notice, text: ""), width: height)
        }
        guard settings.sideNoticesEnabled else {
            items = selectedItems
            mainNotices = notices
            return
        }

        var transientNotices = notices.filter { !AIAccountBalanceNoticeController.isBalanceNotice($0) }
        while selectedItems.count < 2,
              let presentation = SideNoticeLayoutEngine.transientCompactPresentation(for: transientNotices) {
            append(presentation, width: max(height, presentation.length(thickness: height, edge: .top, leadingInset: 8)))
            transientNotices.removeAll { $0.id == presentation.notice.id || presentation.dismissalIDs.contains($0.id) }
        }

        let downloads = notices.filter { $0.id.hasPrefix("browser-download-") || $0.id.hasPrefix("video-download-") }
        if let base = SideNoticeLayoutEngine().compactPillPresentations(for: downloads, settings: settings).first {
            var downloadIDs: Set<String> = []
            let uniqueDownloads = downloads.filter { notice in
                let suffix = "-" + notice.side.rawValue
                let key = notice.id.hasSuffix(suffix) ? String(notice.id.dropLast(suffix.count)) : notice.id
                return downloadIDs.insert(key).inserted
            }
            let browserCount = uniqueDownloads.filter { $0.id.hasPrefix("browser-download-") }.count
            let videoCount = uniqueDownloads.count - browserCount
            let browserTotal = browserCount > 0 ? max(browserCount, browserDownloadCount) : 0
            let count = browserTotal > Int.max - videoCount ? Int.max : browserTotal + videoCount
            let progressValues = uniqueDownloads.compactMap { notice -> Double? in
                guard let progress = notice.progress, progress.isFinite else { return nil }
                return min(1, max(0, progress))
            }
            var notice = base.notice
            notice.progress = progressValues.isEmpty ? nil : progressValues.reduce(0, +) / Double(progressValues.count)
            let text = notice.progress.map { "\(Int($0 * 100))%" } ?? ""
            let presentation = CompactPillStatusPresentation(priority: base.priority, notice: notice, text: text)
            append(presentation, count: count, width: height + 20, id: "collapsed-downloads")
        }

        let quotaNotices = notices.filter { AIAccountBalanceNoticeController.isBalanceNotice($0) }
        if let notice = SideNoticeLayoutEngine.transientCompactPresentation(for: quotaNotices)?.notice
            ?? quotaNotices.first(where: { $0.id == AIAccountBalanceNoticeController.pinnedID }) {
            let presentation = CompactPillStatusPresentation(priority: .aiAccountBalance, notice: notice, text: notice.detail ?? "")
            append(presentation, width: presentation.accountBalanceBubbleWidth(height: height, style: settings.aiAccountBalanceCompactStyle))
        }

        items = selectedItems
        mainNotices = Self.mainNotices(from: notices, settings: settings)
    }

    public func overflow(on side: NoticeSide) -> CGFloat {
        items.first { $0.side == side }.map { $0.width + Self.gap } ?? 0
    }

    public func contentFrame(around mainFrame: CGRect) -> CGRect {
        CGRect(x: mainFrame.minX - overflow(on: .left), y: mainFrame.minY,
               width: mainFrame.width + overflow(on: .left) + overflow(on: .right), height: mainFrame.height)
    }
}
