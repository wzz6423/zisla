import CoreGraphics
import Foundation
import Testing
@testable import ZislaCore
@testable import ZislaKit

struct CollapsedIslandBubblesTests {
    @Test(arguments: [false, true], [IslandLayoutStyle.notch, .pill])
    func activationPreservesInputWhenDisabledOrInACustomPill(enabled: Bool, style: IslandLayoutStyle) {
        for placement in [IslandPlacementMode.camera, .custom] {
            var settings = FeatureSettings(islandLayoutStyle: style, islandPlacement: IslandPlacement(mode: placement))
            settings.collapsedIslandBubblesEnabled = enabled
            let notices = [IslandNotice(id: "ordinary", title: "Notice")]
            let bubbles = CollapsedIslandBubbles(notices: notices, settings: settings)
            let active = enabled && (style == .notch || placement == .camera)
            #expect(bubbles.items.count == (active ? 1 : 0))
            #expect(bubbles.mainNotices == (active ? [] : notices))
            #expect(bubbles.overflow(on: .left) == 0)
            #expect((bubbles.overflow(on: .right) > 0) == active)
        }
    }

    @Test func emptyNoticesDoNotCreateDownloadCapsulesFromAnExternalCount() {
        let bubbles = CollapsedIslandBubbles(notices: [], settings: enabledSettings(), browserDownloadCount: Int.max)
        let mainFrame = CGRect(x: -120, y: 200, width: 240, height: 32)
        #expect(bubbles.items.isEmpty && bubbles.mainNotices.isEmpty)
        #expect(bubbles.contentFrame(around: mainFrame) == mainFrame)
    }

    @Test(arguments: [NoticeSide.left, .right])
    func collisionsUseTheOtherSideAndPreserveMainPriority(side: NoticeSide) throws {
        let transient = IslandNotice(id: "ordinary", title: "Alert", side: side)
        let download = IslandNotice(id: "browser-download-task", title: "File", side: side, progress: 0.4)
        let quota = quotaNotice()
        let persistent = ["ai-active-codex", "media-active-music", "background-sound-rain", "focus-countdown-clock", "focus-mode-work"]
            .map { IslandNotice(id: $0, title: "Persistent") }
        let notices = persistent + [quota, download, transient]
        let settings = enabledSettings()
        let bubbles = CollapsedIslandBubbles(notices: notices, settings: settings)
        let first = try #require(bubbles.items.first)
        let second = try #require(bubbles.items.last)
        #expect(bubbles.items.count == 2)
        #expect(first.presentation.notice == transient && first.side == side)
        #expect(second.presentation.priority == .browserDownload && second.side != side)
        #expect(second.width == 44 && second.count == 1)
        #expect(bubbles.mainNotices == persistent)
        #expect(SideNoticeLayoutEngine.selectedCompactStatusPriority(for: bubbles.mainNotices, settings: settings)
            == SideNoticeLayoutEngine.selectedCompactStatusPriority(for: persistent, settings: settings))
        #expect(bubbles.overflow(on: first.side) == first.width + 6)
        #expect(bubbles.overflow(on: second.side) == second.width + 6)
        let mainFrame = CGRect(x: -340, y: 80, width: 240, height: 32)
        let content = bubbles.contentFrame(around: mainFrame)
        #expect(content.minX == mainFrame.minX - bubbles.overflow(on: .left))
        #expect(content.maxX == mainFrame.maxX + bubbles.overflow(on: .right))
        #expect(content.minY == mainFrame.minY && content.height == mainFrame.height)
    }

    @Test func transientOverflowDoesNotReplacePersistentMainContent() {
        let notices = (0..<4).map {
            IslandNotice(id: "alert-\($0)", title: "Alert", side: .left, createdAt: Date(timeIntervalSince1970: Double($0)))
        }
        let ai = IslandNotice(id: "ai-active-overflow", title: "AI")
        let bubbles = CollapsedIslandBubbles(notices: notices + [ai], settings: enabledSettings())
        #expect(bubbles.items.map(\.id) == ["alert-3", "alert-2"])
        #expect(bubbles.items.map(\.side) == [.left, .right])
        #expect(bubbles.mainNotices == [ai])
        #expect(notices.count == 4)
    }

    @Test func messagePairsStayInOneCapsuleAndKeepUnrelatedAlerts() throws {
        let sender = IslandNotice(id: "message-one-left", title: "Sender", side: .left,
                                  createdAt: Date(timeIntervalSince1970: 2), style: .message, appName: "Messages")
        let message = IslandNotice(id: "message-one-right", title: "Body", side: .right,
                                   createdAt: Date(timeIntervalSince1970: 3), style: .message, appName: "Messages")
        let older = IslandNotice(id: "older", title: "Older", createdAt: Date(timeIntervalSince1970: 1))
        let download = IslandNotice(id: "video-download-task", title: "File")
        let bubbles = CollapsedIslandBubbles(notices: [older, sender, message, download], settings: enabledSettings())
        let paired = try #require(bubbles.items.first)
        #expect(paired.presentation.text == "Messages · Sender · Body")
        #expect(Set(paired.presentation.dismissalIDs) == [sender.id, message.id])
        #expect(bubbles.items.map(\.id) == [sender.id, older.id])
        #expect(bubbles.mainNotices.isEmpty)
    }

    @Test(arguments: [-7, 0, 1, 8, Int.max])
    func downloadsDeduplicateMirroredNoticesAndSaturateCounts(browserCount: Int) throws {
        let downloads = [
            IslandNotice(id: "browser-download-left", title: "Browser", side: .left, progress: 0.2),
            IslandNotice(id: "browser-download-right", title: "Browser", side: .right, progress: 0.2),
            IslandNotice(id: "video-download-left", title: "Video", side: .left, progress: 0.8),
            IslandNotice(id: "video-download-right", title: "Video", side: .right, progress: 0.8),
        ]
        let bubbles = CollapsedIslandBubbles(notices: downloads, settings: enabledSettings(),
                                             browserDownloadCount: browserCount)
        let item = try #require(bubbles.items.first)
        #expect(bubbles.items.count == 1 && bubbles.mainNotices.isEmpty)
        #expect(item.width == 44)
        #expect(item.count == (browserCount == Int.max ? Int.max : max(1, browserCount) + 1))
        #expect(item.presentation.notice.progress == 0.5)
        #expect(item.presentation.text == "50%")
    }

    @Test func downloadProgressRejectsNonfiniteValuesAndBoundsEachContribution() throws {
        let values: [Double?] = [Double.nan, Double.infinity, -Double.infinity, nil, -3, 4, 0.5]
        let downloads = values.enumerated().map { index, progress in
            var notice = IslandNotice(id: "video-download-\(index)", title: "Video")
            notice.progress = progress
            return notice
        }
        let bubbles = CollapsedIslandBubbles(notices: downloads, settings: enabledSettings())
        let item = try #require(bubbles.items.first)
        #expect(item.presentation.notice.progress == 0.5)
        #expect(item.count == values.count)
        let unknown = CollapsedIslandBubbles(notices: Array(downloads.prefix(4)), settings: enabledSettings())
        #expect(unknown.items.first?.presentation.notice.progress == nil)
        #expect(unknown.items.first?.presentation.text == "")
        #expect(unknown.items.first?.count == 4)
    }

    @Test(arguments: [MediaCompactStyle.compact, .detailed], [false, true])
    func quotaUsesRingOrMeasuredDetailedWidth(style: MediaCompactStyle, pinned: Bool) throws {
        var settings = enabledSettings()
        settings.aiAccountBalanceCompactStyle = style
        let quota = quotaNotice(pinned: pinned)
        let ai = IslandNotice(id: "ai-active-codex", title: "AI")
        let download = IslandNotice(id: "video-download-one", title: "File", side: quota.side)
        let bubbles = CollapsedIslandBubbles(notices: [ai, quota, download], settings: settings)
        let item = try #require(bubbles.items.last)
        #expect(item.presentation.priority == .aiAccountBalance)
        #expect(item.presentation.notice == quota && item.count == 1)
        #expect(item.side != download.side)
        #expect(style == .compact ? item.width == 24 : (24..<80).contains(item.width))
        #expect(bubbles.mainNotices == [ai])
    }

    @Test func detailedQuotaWidthBoundsLongSummaries() throws {
        var settings = enabledSettings()
        settings.aiAccountBalanceCompactStyle = .detailed
        var quota = quotaNotice()
        quota.metadata?["quotaLine0"] = String(repeating: "Long quota summary ", count: 30)
        let item = try #require(CollapsedIslandBubbles(notices: [quota], settings: settings).items.first)
        #expect(item.width == 200)
        #expect(item.presentation.accountBalanceLines.first == quota.metadata?["quotaLine0"])
    }

    @Test(arguments: [false, true])
    func muteOccupiesOneOfTwoSlotsWithoutRequiringActivityNotices(noticesEnabled: Bool) throws {
        var settings = enabledSettings()
        settings.sideNoticesEnabled = noticesEnabled
        let download = IslandNotice(id: "browser-download-one", title: "Download", side: .right)
        let bubbles = CollapsedIslandBubbles(notices: [download, quotaNotice()], settings: settings, microphoneMuted: true)
        let mute = try #require(bubbles.items.first)
        #expect(mute.id == CollapsedIslandBubbles.microphoneMuteID)
        #expect(mute.side == .right && mute.width == 24)
        #expect(bubbles.items.count == (noticesEnabled ? 2 : 1))
        #expect(bubbles.items.dropFirst().first?.side == (noticesEnabled ? .left : nil))
        settings.islandLayoutStyle = .pill
        settings.islandPlacement.mode = .custom
        #expect(CollapsedIslandBubbles(notices: [], settings: settings, microphoneMuted: true).items.isEmpty)
    }

    private func enabledSettings() -> FeatureSettings {
        var settings = FeatureSettings.default
        settings.collapsedIslandBubblesEnabled = true
        return settings
    }

    private func quotaNotice(pinned: Bool = true) -> IslandNotice {
        IslandNotice(id: pinned ? AIAccountBalanceNoticeController.pinnedID : "ai-balance-low-fixture", title: "Codex",
                     detail: "5h 70%", side: .left, style: .status,
                     metadata: ["quotaLine0": "5h 70%", "quota5hFraction": "0.7"])
    }
}
