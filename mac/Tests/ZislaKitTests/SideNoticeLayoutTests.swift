import AppKit
import CoreGraphics
import Foundation
import Testing

@testable import ZislaCore
@testable import ZislaKit

struct SideNoticeLayoutTests {
    @Test @MainActor
    func meetingCountdownUsesCompactPriorityAndCannotConsumeOrdinaryNoticeCapacity() throws {
        let meeting = IslandNotice(id: "meeting-countdown-fixture-left", title: "Team", detail: "05:00",
                                   side: .left, metadata: ["eventID": "fixture"])
        var settings = FeatureSettings.default
        let media = IslandNotice(id: "media-active-fixture", title: "Music")
        #expect(SideNoticeLayoutEngine.selectedCompactStatusPriority(for: [media, meeting], settings: settings) == .meeting)
        settings.compactStatusPriority = [.media] + settings.compactStatusPriority.filter { $0 != .media }
        #expect(SideNoticeLayoutEngine.selectedCompactStatusPriority(for: [media, meeting], settings: settings) == .media)
        #expect(CompactStatusVisibilityPolicy.mustRemainVisible(notices: [meeting], activityDuration: .threeSeconds,
                                                                focusDuration: .threeSeconds))
        #expect(SideNoticeLayoutEngine.transientCompactPresentation(for: [meeting]) == nil)
        let presentation = try #require(engine.compactPillPresentations(for: [meeting], settings: settings).first)
        #expect(presentation.priority == .meeting && presentation.notice == meeting && presentation.text == "05:00")
        #expect(engine.compactBarSizing(for: [meeting], settings: settings)?.sideExtension == 40)
        let queue = SideNoticeQueue(capacityPerSide: 1)
        defer { queue.removeAll() }
        queue.enqueue(meeting, expiresAfter: nil)
        queue.enqueue(IslandNotice(id: "old", title: "Old", side: .left), expiresAfter: nil)
        queue.enqueue(IslandNotice(id: "new", title: "New", side: .left), expiresAfter: nil)
        #expect(queue.left.map(\.id) == [meeting.id, "new"])
    }

    @Test @MainActor
    func meetingPillFramesStayWithinEveryEdgeAndPreserveTheHardwareNotch() throws {
        let meeting = IslandNotice(id: "meeting-countdown-fixture", title: String(repeating: "Long title ", count: 100),
                                   detail: "05:00", metadata: ["eventID": "fixture"])
        for edge in IslandEdge.allCases {
            let screen = physicalNotchScreen()
            let settings = FeatureSettings(islandLayoutStyle: .pill,
                                           islandPlacement: IslandPlacement(mode: .custom, edge: edge))
            let frame = try #require(engine.compactBarFrame(for: screen, notices: [meeting], settings: settings))
            #expect(screen.frame.contains(frame))
            #expect((edge.isVertical ? frame.height : frame.width) <= 222)
        }
        let physical = physicalNotchScreen()
        let settings = FeatureSettings(islandLayoutStyle: .notch)
        let idle = engine.compactBarFrame(for: physical)
        let frame = try #require(engine.compactBarFrame(for: physical, notices: [meeting], settings: settings))
        #expect(frame.maxY == idle.maxY)
        #expect(frame.midX == idle.midX)
        #expect(frame.width == idle.width + 80)
    }

    @Test(arguments: [IslandLayoutStyle.notch, .pill], [CompactStatusPriority.meeting, .focusCountdown])
    func meetingAndPomodoroKeepSeparateWidthsWhenTheirPriorityChanges(
        style: IslandLayoutStyle, winner: CompactStatusPriority
    ) throws {
        let meeting = IslandNotice(id: MeetingCountdown.noticePrefix + "priority", title: "Meeting", detail: "05:00",
                                   metadata: ["eventID": "fixture"])
        let focus = IslandNotice(id: "focus-countdown-priority", title: "Focus", detail: "00:24:57", progress: 0.5)
        let notices = [meeting, focus]
        let screen = physicalNotchScreen()
        var settings = FeatureSettings(islandLayoutStyle: style)
        settings.statusIconDestination = .menuBar
        settings.compactStatusPriority = [winner] + CompactStatusPriority.defaultOrder.filter { $0 != winner }
        settings.collapsedProgressGlowEnabled = true
        #expect(SideNoticeLayoutEngine.selectedCompactStatusPriority(for: notices, settings: settings) == winner)
        let sizing = try #require(engine.compactBarSizing(for: notices, settings: settings))
        #expect(sizing.customPillPresentation?.priority == winner)
        #expect(sizing.sideExtension == (winner == .focusCountdown ? 80 : 40))
        #expect(sizing.progressGlowEnabled == (winner == .focusCountdown))
        #expect(sizing.compactStatusSideWidth == (style == .pill && winner == .focusCountdown ? 120 : nil))
        let frame = try #require(engine.compactBarFrame(for: screen, notices: notices, settings: settings))
        let layout = ScreenLayoutEngine(configuration: settings.islandScreenConfiguration).layout(for: screen)
        #expect(engine.compactBarFrame(for: layout, notices: notices, settings: settings) == frame)
        let remaining = notices.filter { $0.id != sizing.customPillPresentation?.notice.id }
        #expect(engine.compactBarSizing(for: remaining, settings: settings)?.customPillPresentation?.priority
            == (winner == .focusCountdown ? .meeting : .focusCountdown))
        #expect(notices == [meeting, focus])
    }

    @Test
    func alwaysVisibleActivityAndFocusCannotBeDismissed() {
        let activity = IslandNotice(id: "ai-active-codex", title: "运行中", side: .left)
        let focus = IslandNotice(id: "focus-mode-left", title: "专注", side: .left)

        #expect(CompactStatusVisibilityPolicy.mustRemainVisible(
            notices: [activity],
            activityDuration: .always,
            focusDuration: .threeSeconds
        ))
        #expect(CompactStatusVisibilityPolicy.mustRemainVisible(
            notices: [focus],
            activityDuration: .threeSeconds,
            focusDuration: .always
        ))
        #expect(!CompactStatusVisibilityPolicy.mustRemainVisible(
            notices: [activity, focus],
            activityDuration: .threeSeconds,
            focusDuration: .threeSeconds
        ))
    }

    private let engine = SideNoticeLayoutEngine()

    @Test(arguments: [false, true])
    func recordingProgressUsesTheSharedCompactFrameAndPetAnchor(_ physical: Bool) throws {
        let screen = ScreenSnapshot(displayID: 42, frame: CGRect(x: 0, y: 0, width: 1_512, height: 982),
                                    visibleFrame: CGRect(x: 0, y: 0, width: 1_512, height: 950),
                                    safeAreaInsets: ScreenInsets(top: physical ? 32 : 0),
                                    auxiliaryTopLeftArea: physical ? CGRect(x: 0, y: 950, width: 716, height: 32) : nil,
                                    auxiliaryTopRightArea: physical ? CGRect(x: 796, y: 950, width: 716, height: 32) : nil,
                                    menuBarHeightFallback: 24)
        let layout = ScreenLayoutEngine().layout(for: screen)
        let notice = IslandNotice(id: "screen-recording-operation-export", title: "Output", progress: 0.5)
        var settings = FeatureSettings.default
        settings.collapsedProgressGlowEnabled = false
        let frame = try #require(engine.compactBarFrame(for: screen, notices: [notice], settings: settings))
        #expect(frame == engine.compactBarFrame(for: screen))
        settings.collapsedProgressGlowEnabled = true
        let glowing = try #require(engine.compactBarFrame(for: screen, notices: [notice], settings: settings))
        #expect(glowing.maxY == frame.maxY && glowing.height == frame.height + (physical ? 2 : 0))
        #expect(glowing == engine.compactBarFrame(for: layout, notices: [notice], settings: settings),
                "The persistent pet must follow the same recording-progress contour")
        settings.sideNoticesEnabled = false
        #expect(engine.compactBarFrame(for: screen, notices: [notice], settings: settings) == nil)
    }

    @Test(arguments: IslandEdge.allCases)
    func recordingOperationsUseTwoAdjacentSlotsInCustomPills(edge: IslandEdge) throws {
        let screen = ScreenSnapshot(displayID: 42, frame: CGRect(x: -1600, y: -200, width: 1600, height: 1000),
                                    visibleFrame: CGRect(x: -1600, y: -200, width: 1600, height: 976))
        var settings = FeatureSettings(statusIconDestination: .menuBar, islandLayoutStyle: .pill,
                                       islandPlacement: IslandPlacement(mode: .custom, edge: edge, offset: 0.75))
        let idle = ScreenLayoutEngine(configuration: settings.islandScreenConfiguration).layout(for: screen)
        let notice = IslandNotice(id: "screen-recording-operation-export", title: "Output", progress: 0.43)
        let frame = try #require(engine.compactBarFrame(for: screen, notices: [notice], settings: settings))
        #expect(frame.size == (edge.isVertical ? CGSize(width: 32, height: 94) : CGSize(width: 94, height: 32)),
                "The two full-size slots and their 6pt gap must reserve both 12pt outer insets")
        #expect(frame == engine.compactBarFrame(for: idle, notices: [notice], settings: settings))
        #expect(idle.placementBounds.contains(frame))
        #expect(engine.compactBarFrame(for: screen, notices: [], settings: settings) == nil)
        settings.sideNoticesEnabled = false
        #expect(engine.compactBarFrame(for: screen, notices: [notice], settings: settings) == nil)
    }

    @Test(arguments: [false, true], IslandEdge.allCases)
    func cameraActivityFramesAgreeAcrossBothLayoutEntrypoints(
        detailedMedia: Bool, savedEdge: IslandEdge
    ) throws {
        for physical in [false, true] {
            let screen = ScreenSnapshot(displayID: 42,
                                        frame: CGRect(x: -1512, y: -300, width: 1512, height: 982),
                                        visibleFrame: CGRect(x: -1512, y: -300, width: 1512, height: 938),
                                        safeAreaInsets: ScreenInsets(top: 44),
                                        auxiliaryTopLeftArea: physical ? CGRect(x: -1512, y: 638, width: 656, height: 44) : nil,
                                        auxiliaryTopRightArea: physical ? CGRect(x: -656, y: 638, width: 656, height: 44) : nil)
            let settings = FeatureSettings(mediaCompactStyle: detailedMedia ? .detailed : .compact,
                                           islandLayoutStyle: .pill,
                                           islandPlacement: IslandPlacement(mode: .camera, edge: savedEdge, offset: 0.23))
            let idle = ScreenLayoutEngine(configuration: settings.islandScreenConfiguration).layout(for: screen)
            let notice = IslandNotice(
                id: detailedMedia ? "media-active-fixture" : "ai-active-fixture",
                title: "Fixture",
                metadata: detailedMedia ? [SideNoticeLayoutEngine.mediaSyncedLyricsMetadataKey: "1"] : nil
            )
            let screenFrame = try #require(engine.compactBarFrame(for: screen, notices: [notice], settings: settings))
            let ownedFrame = try #require(engine.compactBarFrame(for: idle, notices: [notice], settings: settings))
            #expect(ownedFrame == screenFrame, "Camera status must use the same frame regardless of its layout entrypoint")
            #expect(ownedFrame.midX == screen.frame.midX, "Saved custom offsets cannot move a camera-aligned activity")
            #expect(ownedFrame.height == 32)
            #expect(ownedFrame.width == (physical ? 280 : detailedMedia ? 240 : 200))
            #expect(idle.collapsedFrame.size == CGSize(width: physical ? 280 : 200, height: 32))
            #expect(engine.compactBarFrame(for: screen, notices: [], settings: settings) == nil)
            #expect(engine.compactBarFrame(for: idle, notices: [], settings: settings) == nil)
        }
    }

    /// Expanding the island also dismisses the clipboard assistant; that dismissal must not
    /// clear the hidden state and let the collapsed status bar draw over the open panel.
    @Test
    func clearingOneSuppressionReasonKeepsNoticesHidden() {
        var suppression = SideNoticeSuppression()
        #expect(!suppression.hidesNotices)

        suppression.isClipboardAssistantVisible = true
        suppression.isIslandExpanded = true
        suppression.isClipboardAssistantVisible = false
        #expect(suppression.hidesNotices)

        suppression.isVoiceRecording = true
        suppression.isIslandExpanded = false
        #expect(suppression.hidesNotices)

        suppression.isVoiceRecording = false
        #expect(!suppression.hidesNotices)

        suppression.isTransientNoticePresented = true
        #expect(suppression.hidesNotices)
        suppression.isTransientNoticePresented = false
        #expect(!suppression.hidesNotices)

        suppression.isScreenLocked = true
        #expect(suppression.hidesNotices)
        suppression.isScreenLocked = false
        #expect(!suppression.hidesNotices)
    }

    @Test
    func suppressionReasonsOnlyHideTheirOwnDisplaysAndLocksHideAllDisplays() {
        var suppression = SideNoticeSuppression()
        suppression.isClipboardAssistantVisible = true
        suppression.clipboardDisplayID = 1
        #expect(suppression.scoped(to: 1).hidesNotices)
        #expect(!suppression.scoped(to: 2).hidesNotices)
        suppression.isIslandExpanded = true
        suppression.islandDisplayID = 2
        suppression.isClipboardAssistantVisible = false
        #expect(!suppression.scoped(to: 1).hidesNotices)
        #expect(suppression.scoped(to: 2).hidesNotices)
        suppression.isScreenLocked = true
        #expect(suppression.scoped(to: 1).hidesNotices && suppression.scoped(to: 2).hidesNotices)
        suppression = SideNoticeSuppression()
        suppression.isVoiceRecording = true
        suppression.voiceDisplayID = 1
        #expect(suppression.scoped(to: 1).isVoiceRecording && !suppression.scoped(to: 2).isVoiceRecording)
        suppression.isTransientNoticePresented = true
        suppression.transientDisplayID = 2
        #expect(!suppression.scoped(to: 1).isTransientNoticePresented && suppression.scoped(to: 2).isTransientNoticePresented)
        #expect(suppression.scoped(to: 1).hidesNotices && suppression.scoped(to: 2).hidesNotices)
        suppression.voiceDisplayID = nil
        #expect(suppression.scoped(to: 1).isVoiceRecording && suppression.scoped(to: 2).isVoiceRecording)
        suppression.transientDisplayID = nil
        #expect(suppression.scoped(to: 1).isTransientNoticePresented && suppression.scoped(to: 2).isTransientNoticePresented)
        suppression.isIslandExpanded = true
        suppression.isClipboardAssistantVisible = true
        #expect(suppression.scoped(to: 1).isIslandExpanded && suppression.scoped(to: 2).isIslandExpanded)
        #expect(suppression.scoped(to: 1).isClipboardAssistantVisible && suppression.scoped(to: 2).isClipboardAssistantVisible)
    }

    @Test
    func activeAINoticesCollapseIntoOneCompactWing() {
        let notices = [
            IslandNotice(id: "ai-active-codex-1", title: "Codex", side: .left),
            IslandNotice(id: "ai-active-codex-2", title: "Codex", side: .left),
            IslandNotice(id: "ai-active-claude", title: "Claude", side: .left),
        ]

        let presentation = engine.compactPillPresentations(for: notices, settings: .default).first

        #expect(presentation?.priority == .aiActivity)
        #expect(presentation?.aiCount == 3)
        #expect(presentation?.aiNotices == notices)
    }

    @Test
    func compactStatusCountWingsExpandForAdditionalDigitsAndShrinkAfterCountDrops() throws {
        let oneDigitWidth = SideNoticeLayoutEngine.compactStatusWingWidth(forCount: 9)
        let twoDigitWidth = SideNoticeLayoutEngine.compactStatusWingWidth(forCount: 99)
        let threeDigitWidth = SideNoticeLayoutEngine.compactStatusWingWidth(forCount: 100)
        let fourDigitWidth = SideNoticeLayoutEngine.compactStatusWingWidth(forCount: 1_000)

        #expect(oneDigitWidth == SideNoticeLayoutEngine.compactStatusWingWidth)
        #expect(twoDigitWidth == oneDigitWidth)
        #expect(threeDigitWidth > twoDigitWidth)
        #expect(fourDigitWidth > threeDigitWidth)
        #expect(SideNoticeLayoutEngine.compactStatusWingWidth(forCount: 99) == twoDigitWidth)

        let screen = physicalNotchScreen()
        let settings = FeatureSettings()
        let browserNotice = IslandNotice(
            id: "browser-download-left",
            title: "archive.zip",
            side: .left
        )
        let aiOneDigitFrame = try #require(compactBarFrame(forAIStatusCount: 9, screen: screen, settings: settings))
        let aiTwoDigitFrame = try #require(compactBarFrame(forAIStatusCount: 99, screen: screen, settings: settings))
        let aiThreeDigitFrame = try #require(compactBarFrame(forAIStatusCount: 100, screen: screen, settings: settings))
        let aiFourDigitFrame = try #require(compactBarFrame(forAIStatusCount: 1_000, screen: screen, settings: settings))
        let aiRecoveredFrame = try #require(compactBarFrame(forAIStatusCount: 99, screen: screen, settings: settings))
        let browserThreeDigitFrame = try #require(engine.compactBarFrame(
            for: screen,
            notices: [browserNotice],
            settings: settings,
            browserDownloadCount: 100
        ))

        #expect(aiOneDigitFrame.width == aiTwoDigitFrame.width)
        #expect(aiThreeDigitFrame.width > aiTwoDigitFrame.width)
        #expect(aiFourDigitFrame.width > aiThreeDigitFrame.width)
        #expect(aiRecoveredFrame.width == aiTwoDigitFrame.width)
        #expect(browserThreeDigitFrame.width == aiThreeDigitFrame.width)
    }

    @Test
    func toolboxReminderUsesACompactWingWithoutOccupyingNoticeCapacity() {
        let reminder = IslandNotice(
            id: "toolbox-reminder-left",
            title: "专注 24:59",
            detail: "24:59",
            side: .left
        )

        let presentation = engine.compactPillPresentations(for: [reminder], settings: .default).first
        #expect(presentation?.priority == .toolboxReminder)
        #expect(presentation?.notice == reminder)
        #expect(presentation?.dismissalIDs.isEmpty == true)
    }

    @Test
    func browserDownloadUsesCompactWingWithoutOccupyingNoticeCapacity() {
        let download = IslandNotice(
            id: "browser-download-left",
            title: "report.pdf",
            detail: "72%",
            side: .left,
            appBundleIdentifier: "com.google.Chrome"
        )

        let presentation = engine.compactPillPresentations(for: [download], settings: .default).first
        #expect(presentation?.priority == .browserDownload)
        #expect(presentation?.notice == download)
        #expect(presentation?.dismissalIDs.isEmpty == true)
    }

    @Test
    func videoDownloadUsesCompactWingWithoutOccupyingNoticeCapacity() {
        let download = IslandNotice(
            id: "video-download-left",
            title: "YouTube",
            detail: "72%",
            side: .left,
            appBundleIdentifier: "youtube"
        )

        let presentation = engine.compactPillPresentations(for: [download], settings: .default).first
        #expect(presentation?.priority == .videoDownload)
        #expect(presentation?.notice == download)
        #expect(presentation?.dismissalIDs.isEmpty == true)
    }

    /// Both download notice kinds can coexist in the queue; each presentation field must resolve.
    @Test
    func videoAndBrowserDownloadNoticesCoexistInPresentation() {
        let video = IslandNotice(id: "video-download-left", title: "YouTube", detail: "40%", side: .left)
        let browser = IslandNotice(id: "browser-download-left", title: "a.pdf", detail: "80%", side: .left)

        let presentations = engine.compactPillPresentations(for: [video, browser], settings: .default)
        #expect(presentations.map(\.notice) == [video, browser])
        #expect(presentations.map(\.priority) == [.videoDownload, .browserDownload])
    }

    @Test
    func focusModeUsesCompactStatusWithoutOccupyingNoticeCapacity() {
        let focusMode = IslandNotice(
            id: "focus-mode-left",
            title: "工作",
            side: .left,
            style: .status,
            symbolName: "briefcase.fill"
        )

        let presentation = engine.compactPillPresentations(for: [focusMode], settings: .default).first
        #expect(presentation?.priority == .focusMode)
        #expect(presentation?.notice == focusMode)
        #expect(presentation?.dismissalIDs.isEmpty == true)
    }

    @Test
    func mailNotificationUsesCompactStatusWithoutFallingBackToPopup() {
        let mail = IslandNotice(
            id: "mail-notification-batch-left",
            title: "季度计划",
            detail: "Alice",
            side: .left,
            style: .status,
            symbolName: "envelope.fill"
        )

        let presentation = engine.compactPillPresentations(for: [mail], settings: .default).first
        #expect(presentation?.priority == .mail)
        #expect(presentation?.notice == mail)
        #expect(presentation?.dismissalIDs.isEmpty == true)
    }

    @Test
    func updateAvailabilityUsesTheCompactBarWithoutOccupyingOrdinaryCapacity() {
        let update = IslandNotice(
            id: "update-available-cli-claude-left",
            title: "Claude",
            side: .left,
            style: .status,
            symbolName: "sparkles"
        )

        let presentation = engine.compactPillPresentations(for: [update], settings: .default).first
        #expect(presentation?.priority == .updateAvailable)
        #expect(presentation?.notice == update)
        #expect(presentation?.dismissalIDs.isEmpty == true)
    }

    @Test(arguments: IslandEdge.allCases)
    func customUpdateStatusReservesBothTheIdentityAndUpgradeSlots(edge: IslandEdge) throws {
        let notices = [
            IslandNotice(id: "update-available-cli-codex-left", title: "Codex", side: .left,
                         style: .status, symbolName: "sparkles"),
            IslandNotice(id: "update-available-cli-codex-right", title: "查看更新", side: .right,
                         style: .status, symbolName: "arrow.up.circle"),
        ]
        let settings = FeatureSettings(islandLayoutStyle: .pill,
                                       islandPlacement: IslandPlacement(mode: .custom, edge: edge))
        let sizing = try #require(engine.compactBarSizing(for: notices, settings: settings))
        let presentation = try #require(sizing.customPillPresentation)
        #expect(presentation.priority == .updateAvailable && presentation.text.isEmpty)
        #expect(engine.compactPillPresentations(for: notices, settings: settings).count == 1,
                "The left and right notices represent one update, not two update pairs")
        for (thickness, expected) in [(CGFloat(0), CGFloat(30)), (8, 30), (32, 78), (48, 110)] {
            #expect(presentation.length(thickness: thickness, edge: edge) == expected,
                    "An update needs two icon slots, their gap and the existing outer insets")
        }
        #expect(sizing.customPillLength == presentation.length(thickness: 32, edge: edge))
        #expect(engine.compactBarSizing(for: [], settings: settings) == nil)
        #expect(engine.compactPillPresentations(for: [], settings: settings).isEmpty)
        #expect(notices[0].symbolName == "sparkles" && notices[1].symbolName == "arrow.up.circle",
                "Rendering must preserve the original notices")
    }

    @Test
    func transientFocusAndHeadphoneNoticesKeepTheirSpecializedPresentation() {
        let focusTransition = IslandNotice(
            id: "focus-transition",
            title: "工作",
            side: .left,
            style: .status
        )
        let headphone = IslandNotice(
            id: "headphone-connection-test",
            title: "AirPods",
            side: .right,
            style: .headphone
        )

        for notice in [focusTransition, headphone] {
            let presentation = SideNoticeLayoutEngine.transientCompactPresentation(for: [notice])
            #expect(presentation?.notice == notice)
            #expect(presentation?.dismissalIDs.isEmpty == true)
        }
    }

    @Test
    func focusTransitionOverridesPersistentFocusModePriority() {
        var settings = FeatureSettings.default
        settings.compactStatusPriority = [
            .focusMode,
            .transient,
            .media,
            .aiActivity,
            .updateAvailable,
            .mail,
            .videoDownload,
            .browserDownload,
            .focusCountdown,
            .toolboxReminder,
        ]
        let notices = [
            IslandNotice(id: "focus-mode-left", title: "勿扰", side: .left, style: .status),
            IslandNotice(id: "focus-transition", title: "勿扰", side: .left, style: .status),
        ]

        #expect(
            SideNoticeLayoutEngine.selectedCompactStatusPriority(
                for: notices,
                settings: settings
            ) == .transient
        )
    }

    @Test
    func monitorPriorityRequiresLiveIslandContentAndRespectsUserOrder() {
        var settings = FeatureSettings.default
        settings.islandLayoutStyle = .pill
        settings.islandPlacement = IslandPlacement(mode: .custom, edge: .left)
        settings.statusIconDestination = .island
        let notices = [IslandNotice(id: "media-active-left", title: "Music"),
                       IslandNotice(id: "browser-download-left", title: "Download")]
        #expect(SideNoticeLayoutEngine.selectedCompactStatusPriority(for: notices,
                                                                     settings: settings, systemMonitorAvailable: true) == .browserDownload)
        settings.compactStatusPriority = CompactStatusPriority.normalized([.systemMonitor, .media])
        #expect(SideNoticeLayoutEngine.selectedCompactStatusPriority(for: notices,
                                                                     settings: settings, systemMonitorAvailable: true) == .systemMonitor)
        #expect(SideNoticeLayoutEngine.selectedCompactStatusPriority(for: notices,
                                                                     settings: settings) == .media)
        #expect(SideNoticeLayoutEngine.selectedCompactStatusPriority(for: [],
                                                                     settings: settings, systemMonitorAvailable: true) == .systemMonitor)
        #expect(SideNoticeLayoutEngine.selectedCompactStatusPriority(for: [], settings: settings) == nil)

        settings.systemMonitorEnabled = false
        #expect(SideNoticeLayoutEngine.selectedCompactStatusPriority(for: notices,
                                                                     settings: settings, systemMonitorAvailable: true) == .media)
        settings.systemMonitorEnabled = true
        settings.statusIconDestination = .menuBar
        #expect(SideNoticeLayoutEngine.selectedCompactStatusPriority(for: notices,
                                                                     settings: settings, systemMonitorAvailable: true) == .media)
        settings.statusIconDestination = .island
        settings.islandPlacement = IslandPlacement()
        #expect(SideNoticeLayoutEngine.selectedCompactStatusPriority(for: notices,
                                                                     settings: settings, systemMonitorAvailable: true) == .media)
    }

    @Test
    func timeSensitiveNoticesOverrideMonitorPriority() {
        var settings = FeatureSettings.default
        settings.islandLayoutStyle = .pill
        settings.islandPlacement = IslandPlacement(mode: .custom, edge: .left)
        settings.statusIconDestination = .island
        settings.compactStatusPriority = CompactStatusPriority.normalized([.systemMonitor])
        for notice in [IslandNotice(id: "focus-transition", title: "Focus"),
                       IslandNotice(id: LowBatteryNoticeController.noticeID, title: "Battery")] {
            #expect(SideNoticeLayoutEngine.selectedCompactStatusPriority(for: [notice],
                                                                         settings: settings, systemMonitorAvailable: true) == .transient)
        }
    }

    @Test
    func focusCountdownUsesCompactContentAlongsideMediaAndAI() {
        let media = IslandNotice(id: "media-active-left", title: "正在播放", side: .left)
        let countdown = IslandNotice(
            id: "focus-countdown-left",
            title: "专注倒计时",
            detail: "00:29:28",
            side: .left
        )
        let ai = IslandNotice(id: "ai-active-codex", title: "Codex", side: .left)

        let presentations = engine.compactPillPresentations(for: [media, countdown, ai], settings: .default)
        #expect(presentations.map(\.notice) == [countdown, ai, media])
    }

    @Test(arguments: [IslandLayoutStyle.notch, .pill], [false, true])
    func countdownReservesProgressClearanceAndKeepsCameraControlsOutsideTheNotch(
        style: IslandLayoutStyle, progressEnabled: Bool
    ) throws {
        let screen = physicalNotchScreen()
        let notice = IslandNotice(id: "focus-countdown-layout", title: "Focus", detail: "00:24:57", progress: 0.5)
        var settings = FeatureSettings(islandLayoutStyle: style)
        settings.collapsedProgressGlowEnabled = progressEnabled
        let frame = try #require(engine.compactBarFrame(for: screen, notices: [notice], settings: settings))
        let layoutFrame = try #require(engine.compactBarFrame(
            for: ScreenLayoutEngine(configuration: settings.islandScreenConfiguration).layout(for: screen),
            notices: [notice], settings: settings
        ))
        #expect(frame == layoutFrame)
        let notchWidth = ScreenLayoutEngine().layout(for: screen).topology.anchorFrame.width
        #expect(frame.width == (style == .pill
                ? max(ScreenLayoutConfiguration.cameraPillCenterWidth, notchWidth) : notchWidth) + 240)
        let sizing = try #require(engine.compactBarSizing(for: [notice], settings: settings))
        #expect(sizing.progressGlowEnabled == progressEnabled)
        if style == .notch {
            #expect(frame.height == engine.compactWingHeight(for: screen) + (progressEnabled ? 2 : 0))
        } else {
            #expect(sizing.compactStatusSideWidth == 120)
        }
        let ai = IslandNotice(id: "ai-active-layout", title: "AI")
        settings.compactStatusPriority = CompactStatusPriority.normalized([.aiActivity, .focusCountdown])
        #expect(engine.compactBarSizing(for: [notice, ai], settings: settings)?.progressGlowEnabled == false)
    }

    @Test(arguments: IslandEdge.allCases, ["00:24:57", "100:00:00"])
    func countdownPillsReserveTwoButtonsWithoutShrinkingTheTime(edge: IslandEdge, clock: String) throws {
        let notice = IslandNotice(id: "focus-countdown-layout", title: "Focus", detail: clock)
        let settings = FeatureSettings(islandLayoutStyle: .pill,
                                       islandPlacement: IslandPlacement(mode: .custom, edge: edge))
        let presentation = try #require(engine.compactBarSizing(for: [notice], settings: settings)?.customPillPresentation)
        let textLength = edge.isVertical
            ? CGFloat(CompactPillStatusPresentation.verticalTextRows(clock, availableWidth: 32, availableHeight: 168).count) * 14
            : ceil((clock as NSString).size(withAttributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)]).width)
        #expect(presentation.length(thickness: 32, edge: edge)
            == 24 + 24 + 12 + CompactPillStatusPresentation.pomodoroControlsLength + textLength,
            "The clock's actual font and both 24pt buttons must fit without shrinking the time")
    }

    @Test @MainActor
    func cliNoticeAndMessageShareTheStatusBarAndKeepTheirContents() throws {
        let date = Date(timeIntervalSinceReferenceDate: 0)
        let parsedNotice = try CLIParser.parse(
            arguments: ["notify", "--title", "Backup complete", "--detail", "Archive.zip", "--kind", "success", "--side", "left"],
            now: date
        )
        let parsedMessage = try CLIParser.parse(
            arguments: ["message", "--app", "Messages", "--sender", "Jing", "--content", "The build is ready",
                        "--app-bundle-id", "com.apple.MobileSMS"], now: date.addingTimeInterval(1)
        )
        guard case .notify(let notice) = parsedNotice, case .message(let event) = parsedMessage else {
            Issue.record("CLI commands must produce notices")
            return
        }
        let queue = SideNoticeQueue()
        defer { queue.removeAll() }
        queue.enqueue(notice, expiresAfter: nil)
        let pair = event.makeNotices()
        queue.enqueue(pair.left, expiresAfter: nil)
        queue.enqueue(pair.right, expiresAfter: nil)
        let message = try #require(engine.compactBarSizing(for: queue.left + queue.right, settings: .default)?.customPillPresentation)
        #expect(message.priority == .transient)
        #expect(message.text == "Messages · Jing · The build is ready")
        #expect(message.notice.appBundleIdentifier == "com.apple.MobileSMS")
        #expect(message.dismissalIDs == [pair.left.id, pair.right.id])
        for id in message.dismissalIDs { queue.remove(id: id) }

        let restored = try #require(engine.compactBarSizing(for: queue.left + queue.right, settings: .default)?.customPillPresentation)
        #expect(restored.priority == .transient)
        #expect(restored.text == "Backup complete · Archive.zip")
        #expect(restored.notice.kind == .success)
        #expect(restored.notice.side == .left)
        #expect(restored.dismissalIDs == [notice.id])
    }

    @Test
    func urgentNoticePreemptsANewerReminderAndUserPriorityCanPreferMedia() throws {
        let date = Date(timeIntervalSinceReferenceDate: 0)
        let focus = IslandNotice(id: "focus-transition", title: "Focus mode changed", createdAt: date)
        let usage = IslandNotice(id: "system-av-microphone-in-use", title: "Microphone in Use", createdAt: date.addingTimeInterval(1))
        let media = IslandNotice(id: "media-active-left", title: "Music")
        var settings = FeatureSettings.default
        #expect(engine.compactBarSizing(for: [focus, usage, media], settings: settings)?.customPillPresentation?.notice == focus)
        #expect(engine.compactBarSizing(for: [usage, media], settings: settings)?.customPillPresentation?.notice == usage)
        settings.compactStatusPriority = [.media, .transient]
        #expect(engine.compactBarSizing(for: [usage, media], settings: settings)?.customPillPresentation?.notice == media)
        #expect(engine.compactBarSizing(for: [usage], settings: settings)?.customPillPresentation?.notice == usage)
    }
    @Test
    func physicalNotchUsesOneContinuousFullNavigationBar() {
        let screen = ScreenSnapshot(
            displayID: 42,
            frame: CGRect(x: 0, y: 0, width: 1_512, height: 982),
            visibleFrame: CGRect(x: 0, y: 0, width: 1_512, height: 950),
            safeAreaInsets: ScreenInsets(top: 32),
            auxiliaryTopLeftArea: CGRect(x: 0, y: 950, width: 716, height: 32),
            auxiliaryTopRightArea: CGRect(x: 796, y: 950, width: 716, height: 32)
        )
        let frame = engine.compactBarFrame(for: screen, extendsForFocusCountdown: true)
        let anchor = ScreenLayoutEngine().layout(for: screen).topology.anchorFrame

        #expect(frame == CGRect(x: 636, y: anchor.minY, width: 240, height: anchor.height))
        #expect(frame.maxY == screen.frame.maxY)
        #expect(frame.minY == screen.frame.maxY - frame.height)
        #expect(frame.height == anchor.height)
    }

    @Test
    func compactBarFlushesAnUnreservedFullscreenTopEdge() {
        let screen = ScreenSnapshot(
            displayID: 7,
            frame: CGRect(x: 0, y: 0, width: 1_440, height: 900),
            visibleFrame: CGRect(x: 0, y: 0, width: 1_440, height: 900),
            menuBarHeightFallback: 24
        )

        #expect(engine.compactBarFrame(for: screen) == CGRect(x: 600, y: 876, width: 240, height: 24))
        #expect(engine.compactBarFrame(for: screen).maxY == screen.frame.maxY)
    }

    @Test
    func physicalNotchCompactBarUsesTheFullNavigationBar() {
        let screen = ScreenSnapshot(
            displayID: 42,
            frame: CGRect(x: 0, y: 0, width: 1_512, height: 982),
            visibleFrame: CGRect(x: 0, y: 0, width: 1_512, height: 946),
            safeAreaInsets: ScreenInsets(top: 32),
            auxiliaryTopLeftArea: CGRect(x: 0, y: 950, width: 716, height: 32),
            auxiliaryTopRightArea: CGRect(x: 796, y: 950, width: 716, height: 32)
        )

        let frame = engine.compactBarFrame(for: screen, extendsForFocusCountdown: true)
        let anchor = ScreenLayoutEngine().layout(for: screen).topology.anchorFrame
        let expectedHeight = max(anchor.height, screen.topBarHeight - 1)

        #expect(
            frame == CGRect(
                x: 636,
                y: screen.frame.maxY - expectedHeight,
                width: 240,
                height: expectedHeight
            )
        )
        #expect(frame.maxY == screen.frame.maxY)
        #expect(frame.height >= anchor.height)
        #expect(engine.compactWingHeight(for: screen) == frame.height)
    }

    @Test
    func compactBarContourMatchesPhysicalNotchDirection() {
        let contour = CompactBarContourMetrics(size: CGSize(width: 176, height: 32))

        #expect(contour.topInset == 14)
        #expect(contour.bottomInset == 0)
        #expect(contour.topWidth == 148)
        #expect(contour.bottomWidth == 176)
        #expect(contour.topWidth < contour.bottomWidth)
    }

    @Test
    func mediaBarMatchesThePhysicalOrSimulatedIsland() {
        let physical = ScreenSnapshot(
            displayID: 42,
            frame: CGRect(x: 0, y: 0, width: 1_512, height: 982),
            visibleFrame: CGRect(x: 0, y: 0, width: 1_512, height: 950),
            safeAreaInsets: ScreenInsets(top: 32),
            auxiliaryTopLeftArea: CGRect(x: 0, y: 950, width: 716, height: 32),
            auxiliaryTopRightArea: CGRect(x: 796, y: 950, width: 716, height: 32)
        )
        let media = IslandNotice(
            id: "media-active-left",
            title: "QQ音乐",
            detail: "Track",
            side: .left
        )
        #expect(engine.compactPillPresentations(for: [media], settings: .default).first?.notice == media)
        let anchor = ScreenLayoutEngine().layout(for: physical).topology.anchorFrame
        #expect(engine.compactWingHeight(for: physical) == anchor.height)
        #expect(
            engine.compactBarFrame(for: physical)
                == CGRect(x: 676, y: anchor.minY, width: 160, height: anchor.height)
        )

        let external = ScreenSnapshot(
            displayID: 7,
            frame: CGRect(x: 0, y: 0, width: 1_440, height: 900),
            visibleFrame: CGRect(x: 0, y: 0, width: 1_440, height: 875)
        )
        #expect(engine.compactBarFrame(for: external, notices: [media], settings: .default) != nil)
        #expect(
            engine.compactBarFrame(for: external)
                == CGRect(x: 600, y: 875, width: 240, height: 25)
        )
    }

    @Test
    func focusCountdownIsTheOnlyCompactStatusThatExtendsTheBar() {
        let screen = ScreenSnapshot(
            displayID: 42,
            frame: CGRect(x: 0, y: 0, width: 1_512, height: 982),
            visibleFrame: CGRect(x: 0, y: 0, width: 1_512, height: 950),
            safeAreaInsets: ScreenInsets(top: 32),
            auxiliaryTopLeftArea: CGRect(x: 0, y: 950, width: 716, height: 32),
            auxiliaryTopRightArea: CGRect(x: 796, y: 950, width: 716, height: 32)
        )

        let countdown = IslandNotice(
            id: "focus-countdown-left",
            title: "专注倒计时",
            detail: "01:00:00",
            side: .left
        )
        let ai = IslandNotice(id: "ai-active-codex", title: "Codex", side: .left)
        let selected = engine.compactBarSizing(for: [countdown, ai], settings: .default)
        let aiOnly = engine.compactBarSizing(for: [ai], settings: .default)
        #expect(selected?.customPillPresentation?.priority == .focusCountdown)
        #expect(selected?.sideExtension == 80)
        #expect(aiOnly?.sideExtension == 0)
        #expect(engine.compactBarFrame(for: screen).width == 160)
    }

    @Test
    func voiceProcessingKeepsTheCompactBarShortAndMovesThePetBesideIt() throws {
        let screen = ScreenSnapshot(
            displayID: 42,
            frame: CGRect(x: 0, y: 0, width: 1_512, height: 982),
            visibleFrame: CGRect(x: 0, y: 0, width: 1_512, height: 950),
            safeAreaInsets: ScreenInsets(top: 32),
            auxiliaryTopLeftArea: CGRect(x: 0, y: 950, width: 716, height: 32),
            auxiliaryTopRightArea: CGRect(x: 796, y: 950, width: 716, height: 32)
        )
        let layout = ScreenLayoutEngine().layout(for: screen)
        let notices = [
            IslandNotice(
                id: "voice-processing-left",
                title: "正在整理语音",
                side: .left,
                style: .status
            )
        ]
        let settings = FeatureSettings()

        let barFrame = try #require(
            engine.compactBarFrame(for: screen, notices: notices, settings: settings)
        )
        let petAnchorFrame = try #require(
            engine.compactBarFrame(for: layout, notices: notices, settings: settings)
        )
        let petFrame = CollapsedPetLayout.frame(for: layout, compactBarFrame: petAnchorFrame)

        #expect(barFrame == petAnchorFrame)
        #expect(barFrame == engine.compactBarFrame(for: screen))
        #expect(barFrame.width == 160)
        #expect(petFrame.minX == barFrame.minX - CollapsedPetLayout.sideSlotWidth)
    }

    @Test
    func detailedMediaStyleWidensTheCompactBarOnBothTopologies() {
        let notched = ScreenSnapshot(
            displayID: 42,
            frame: CGRect(x: 0, y: 0, width: 1_512, height: 982),
            visibleFrame: CGRect(x: 0, y: 0, width: 1_512, height: 950),
            safeAreaInsets: ScreenInsets(top: 32),
            auxiliaryTopLeftArea: CGRect(x: 0, y: 950, width: 716, height: 32),
            auxiliaryTopRightArea: CGRect(x: 796, y: 950, width: 716, height: 32)
        )
        let simulated = ScreenSnapshot(
            displayID: 7,
            frame: CGRect(x: 0, y: 0, width: 1_440, height: 900),
            visibleFrame: CGRect(x: 0, y: 0, width: 1_440, height: 900),
            menuBarHeightFallback: 24
        )
        let notchWidth = ScreenLayoutEngine().layout(for: notched).topology.anchorFrame.width

        let notchedDetailed = engine.compactBarFrame(for: notched, expandsForDetailedMedia: true)
        #expect(notchedDetailed.width == notchWidth + 320)
        #expect(notchedDetailed.maxY == notched.frame.maxY)
        // When detailed and countdown-extended states conflict, detailed wins so extensions do not stack.
        #expect(
            engine.compactBarFrame(
                for: notched,
                extendsForFocusCountdown: true,
                expandsForDetailedMedia: true
            ).width == notchedDetailed.width
        )

        let simulatedDetailed = engine.compactBarFrame(for: simulated, expandsForDetailedMedia: true)
        #expect(simulatedDetailed.width == 380)
        #expect(simulatedDetailed.minX == 530)
        #expect(simulatedDetailed.maxX == 910)
        #expect(simulatedDetailed.midX == simulated.frame.midX)
        #expect(simulatedDetailed.maxY == simulated.frame.maxY)
        #expect(
            engine.compactBarFrame(
                for: ScreenLayoutEngine().layout(for: simulated),
                expandsForDetailedMedia: true
            ).width == 380
        )
        // Compact state keeps the original narrow bar; new parameters must not affect it.
        #expect(engine.compactBarFrame(for: simulated).width == 240)
    }

    @Test
    func detailedMediaOnlyExpandsWhenItIsTheVisibleCompactStatus() {
        let media = IslandNotice(
            id: "media-active-left", title: "QQ音乐", side: .left,
            metadata: [SideNoticeLayoutEngine.mediaSyncedLyricsMetadataKey: "1"]
        )
        let ai = IslandNotice(id: "ai-active-codex", title: "Codex", side: .left)

        let settings = FeatureSettings(mediaCompactStyle: .detailed)
        #expect(engine.compactBarSizing(for: [media], settings: settings)?.expandsForDetailedStatus == true)
        #expect(engine.compactBarSizing(for: [media, ai], settings: settings)?.expandsForDetailedStatus == false)
    }

    @Test
    func backgroundSoundUsesTheDefaultCompactBarInDetailedMediaMode() throws {
        let screen = ScreenSnapshot(
            displayID: 7,
            frame: CGRect(x: 0, y: 0, width: 1_440, height: 900),
            visibleFrame: CGRect(x: 0, y: 0, width: 1_440, height: 900),
            menuBarHeightFallback: 24
        )
        let backgroundSound = IslandNotice(
            id: "background-sound-left",
            title: "棕色噪声",
            side: .left
        )
        var settings = FeatureSettings()
        settings.mediaCompactStyle = .detailed

        let frame = try #require(
            engine.compactBarFrame(
                for: screen,
                notices: [backgroundSound],
                settings: settings
            )
        )

        #expect(frame == engine.compactBarFrame(for: screen))
    }

    @Test
    func musicStillUsesTheDetailedCompactBarWhenDetailedModeIsSelected() throws {
        let screen = ScreenSnapshot(
            displayID: 7,
            frame: CGRect(x: 0, y: 0, width: 1_440, height: 900),
            visibleFrame: CGRect(x: 0, y: 0, width: 1_440, height: 900),
            menuBarHeightFallback: 24
        )
        let media = IslandNotice(
            id: "media-active-left", title: "QQ音乐", side: .left,
            metadata: [SideNoticeLayoutEngine.mediaSyncedLyricsMetadataKey: "1"]
        )
        var settings = FeatureSettings()
        settings.mediaCompactStyle = .detailed

        let frame = try #require(
            engine.compactBarFrame(for: screen, notices: [media], settings: settings)
        )

        #expect(frame.width == 380)
    }

    @Test
    func progressGlowClearanceRequiresEnabledSelectedProgressStatus() throws {
        let screen = physicalNotchScreen()
        let baselineHeight = engine.compactBarFrame(for: screen).height
        let media = IslandNotice(id: "media-active-left", title: "QQ音乐", side: .left)
        let browser = IslandNotice(id: "browser-download-left", title: "report.pdf", side: .left)
        let video = IslandNotice(id: "video-download-left", title: "YouTube", side: .left)
        var settings = FeatureSettings()
        settings.collapsedProgressGlowEnabled = false

        for notice in [media, browser, video] {
            let frame = try #require(engine.compactBarFrame(
                for: screen,
                notices: [notice],
                settings: settings
            ))
            #expect(frame.height == baselineHeight)
        }

        settings.collapsedProgressGlowEnabled = true
        for notice in [media, browser, video] {
            let frame = try #require(engine.compactBarFrame(
                for: screen,
                notices: [notice],
                settings: settings
            ))
            #expect(frame.height == baselineHeight + SideNoticeLayoutEngine.compactProgressClearance)
        }
    }

    @Test
    func nonProgressStatusesDoNotReceiveGlowClearance() throws {
        let screen = physicalNotchScreen()
        let baselineHeight = engine.compactBarFrame(for: screen).height
        let notices = [
            IslandNotice(id: "background-sound-left", title: "棕色噪声", side: .left),
            IslandNotice(id: "ai-active-codex", title: "Codex", side: .left),
            IslandNotice(id: "mail-notification-left", title: "邮件", side: .left),
            IslandNotice(id: "focus-mode-left", title: "专注", side: .left),
            IslandNotice(id: "toolbox-reminder-left", title: "提醒", side: .left),
            IslandNotice(id: "update-available-left", title: "更新", side: .left),
            IslandNotice(id: "voice-processing-left", title: "正在整理语音", side: .left),
            IslandNotice(id: "focus-transition", title: "工作", side: .left),
            IslandNotice(id: "headphone-connection", title: "AirPods", side: .left, style: .headphone),
        ]
        var settings = FeatureSettings()
        settings.collapsedProgressGlowEnabled = true

        for notice in notices {
            let frame = try #require(engine.compactBarFrame(
                for: screen,
                notices: [notice],
                settings: settings
            ))
            #expect(frame.height == baselineHeight)
        }
    }

    @Test
    func higherPriorityNonProgressStatusPreventsQueuedMediaClearance() throws {
        let screen = physicalNotchScreen()
        let baselineHeight = engine.compactBarFrame(for: screen).height
        let media = IslandNotice(id: "media-active-left", title: "QQ音乐", side: .left)
        let ai = IslandNotice(id: "ai-active-codex", title: "Codex", side: .left)
        var settings = FeatureSettings()
        settings.collapsedProgressGlowEnabled = true

        let frame = try #require(engine.compactBarFrame(
            for: screen,
            notices: [media, ai],
            settings: settings
        ))

        #expect(frame.height == baselineHeight)
    }

    @Test
    func snapshotAndOverlayLayoutApplyTheSameProgressClearance() throws {
        let screen = physicalNotchScreen()
        let layout = ScreenLayoutEngine().layout(for: screen)
        let media = IslandNotice(id: "media-active-left", title: "QQ音乐", side: .left)
        var settings = FeatureSettings()
        settings.collapsedProgressGlowEnabled = true

        let snapshotFrame = try #require(engine.compactBarFrame(
            for: screen,
            notices: [media],
            settings: settings
        ))
        let layoutFrame = try #require(engine.compactBarFrame(
            for: layout,
            notices: [media],
            settings: settings
        ))

        #expect(snapshotFrame == layoutFrame)
        #expect(engine.compactWingHeight(for: screen) + SideNoticeLayoutEngine.compactProgressClearance
            == engine.compactWingHeight(for: screen, progressGlowEnabled: true))
    }

    private func compactBarFrame(
        forAIStatusCount count: Int,
        screen: ScreenSnapshot,
        settings: FeatureSettings
    ) -> CGRect? {
        engine.compactBarFrame(
            for: screen,
            notices: aiNotices(count: count),
            settings: settings
        )
    }

    private func aiNotices(count: Int) -> [IslandNotice] {
        (0..<count).map { index in
            IslandNotice(
                id: "ai-active-codex-\(index)",
                title: "Codex",
                side: .left
            )
        }
    }

    private func physicalNotchScreen() -> ScreenSnapshot {
        ScreenSnapshot(
            displayID: 42,
            frame: CGRect(x: 0, y: 0, width: 1_512, height: 982),
            visibleFrame: CGRect(x: 0, y: 0, width: 1_512, height: 950),
            safeAreaInsets: ScreenInsets(top: 32),
            auxiliaryTopLeftArea: CGRect(x: 0, y: 950, width: 716, height: 32),
            auxiliaryTopRightArea: CGRect(x: 796, y: 950, width: 716, height: 32)
        )
    }

    @Test
    func headphoneNoticeGetsExtraClearanceWithoutWideningOtherTransientNotices() throws {
        let referenceDate = Date(timeIntervalSinceReferenceDate: 0)
        let notched = ScreenSnapshot(
            displayID: 42,
            frame: CGRect(x: 0, y: 0, width: 1_512, height: 982),
            visibleFrame: CGRect(x: 0, y: 0, width: 1_512, height: 950),
            safeAreaInsets: ScreenInsets(top: 32),
            auxiliaryTopLeftArea: CGRect(x: 0, y: 950, width: 716, height: 32),
            auxiliaryTopRightArea: CGRect(x: 796, y: 950, width: 716, height: 32)
        )
        let headphone = IslandNotice(
            id: "headphone-connection",
            title: "AirPods Pro",
            side: .left,
            createdAt: referenceDate,
            style: .headphone
        )
        let focusTransition = IslandNotice(
            id: "focus-transition",
            title: "工作",
            side: .left,
            createdAt: referenceDate.addingTimeInterval(1),
            style: .status
        )
        let simulated = ScreenSnapshot(
            displayID: 7,
            frame: CGRect(x: 0, y: 0, width: 1_440, height: 900),
            visibleFrame: CGRect(x: 0, y: 0, width: 1_440, height: 900),
            menuBarHeightFallback: 24
        )
        let layout = ScreenLayoutEngine().layout(for: notched)
        let settings = FeatureSettings()

        let selectedPriority = SideNoticeLayoutEngine.selectedCompactStatusPriority(
            for: [headphone],
            settings: settings
        )

        #expect(selectedPriority == .transient)

        let headphoneFrame = try #require(engine.compactBarFrame(
            for: notched,
            notices: [headphone],
            settings: settings
        ))
        let focusTransitionFrame = try #require(engine.compactBarFrame(
            for: notched,
            notices: [focusTransition],
            settings: settings
        ))
        let simulatedHeadphoneFrame = try #require(engine.compactBarFrame(
            for: simulated,
            notices: [headphone],
            settings: settings
        ))
        let petAnchorFrame = try #require(engine.compactBarFrame(
            for: layout,
            notices: [headphone],
            settings: settings
        ))
        let latestFocusFrame = try #require(engine.compactBarFrame(
            for: notched,
            notices: [headphone, focusTransition],
            settings: settings
        ))

        #expect(focusTransitionFrame.width == 240)
        #expect(headphoneFrame.width > focusTransitionFrame.width)
        #expect(headphoneFrame.width < 380, "A short device name must not keep the old fixed-width wings")
        #expect(petAnchorFrame == headphoneFrame)
        #expect(latestFocusFrame == focusTransitionFrame)
        #expect(simulatedHeadphoneFrame.width < engine.compactBarFrame(for: simulated).width)
    }

    @Test(arguments: [false, true], [IslandLayoutStyle.notch, .pill])
    func headphoneNamesExpandTheCompactFrameOnlyWhileTheNoticeIsSelected(physical: Bool, style: IslandLayoutStyle) throws {
        let screen = physical ? physicalNotchScreen() : ScreenSnapshot(displayID: 7,
                                                                       frame: CGRect(x: 1_512, y: -120, width: 1_440, height: 900),
                                                                       visibleFrame: CGRect(x: 1_512, y: -120, width: 1_440, height: 876))
        let referenceDate = Date(timeIntervalSinceReferenceDate: 0)
        let short = IslandNotice(id: "headphone-short", title: "AirPods", createdAt: referenceDate,
                                 style: .headphone, batteryLevels: [
                                     NoticeBatteryLevel(label: "左", level: 100),
                                     NoticeBatteryLevel(label: "右", level: 98),
                                     NoticeBatteryLevel(label: "盒", level: 99),
                                 ])
        var long = short
        long.title = "三年后的 AirPods Pro 第二代"
        let settings = FeatureSettings(islandLayoutStyle: style)
        let idle = ScreenLayoutEngine(configuration: settings.islandScreenConfiguration).layout(for: screen)
        let shortFrame = try #require(engine.compactBarFrame(for: screen, notices: [short], settings: settings))
        let longFrame = try #require(engine.compactBarFrame(for: screen, notices: [long], settings: settings))
        #expect(longFrame.width > shortFrame.width,
                "A longer headphone name must receive more space before the label is scaled or truncated")
        #expect(longFrame.maxY == shortFrame.maxY)
        #expect(longFrame.height == shortFrame.height)
        #expect(longFrame.midX == idle.collapsedFrame.midX)
        #expect(longFrame == engine.compactBarFrame(for: idle, notices: [long], settings: settings))
        let focus = IslandNotice(id: "focus-transition", title: "Work",
                                 createdAt: referenceDate.addingTimeInterval(1))
        #expect(engine.compactBarFrame(for: screen, notices: [long, focus], settings: settings)
            == engine.compactBarFrame(for: screen, notices: [focus], settings: settings),
            "A queued headphone notice must not keep another status wide")
        let voice = IslandNotice(id: "voice-processing-left", title: "Processing")
        #expect(engine.compactBarFrame(for: screen, notices: [long, voice], settings: settings)
            == engine.compactBarFrame(for: screen, notices: [voice], settings: settings))
        var mediaFirst = settings
        mediaFirst.compactStatusPriority = [.media, .transient]
        let media = IslandNotice(id: "media-active-fixture", title: "Music")
        #expect(engine.compactBarFrame(for: screen, notices: [long, media], settings: mediaFirst)
            == engine.compactBarFrame(for: screen, notices: [media], settings: mediaFirst))
        #expect(engine.compactBarFrame(for: screen, notices: [], settings: settings) == nil)
    }

    @Test
    func emptyHeadphoneIdentityStillFitsThreeBatteryRingsOutsideTheNotch() throws {
        let screen = physicalNotchScreen()
        let notice = IslandNotice(id: "headphone-empty", title: "", detail: "", style: .headphone,
                                  batteryLevels: (0..<3).map { NoticeBatteryLevel(label: String($0), level: 100) })
        let frame = try #require(engine.compactBarFrame(for: screen, notices: [notice], settings: FeatureSettings()))
        let anchor = ScreenLayoutEngine().layout(for: screen).topology.anchorFrame
        let wingWidth = (frame.width - anchor.width) / 2
        let minimumWingWidth: CGFloat = 20 * 3 + 4 * 2 + 6
        #expect(wingWidth >= minimumWingWidth,
                "Missing identity text cannot let the battery row overlap the physical notch")
        #expect(wingWidth < 80, "An empty name must not reserve a minimum text column")
        #expect(frame == engine.compactBarFrame(for: ScreenLayoutEngine().layout(for: screen),
                                                notices: [notice], settings: FeatureSettings()))
    }

    @Test(arguments: [false, true])
    func headphoneStyleDoesNotExpandAnUnrelatedSelectedStatus(physical: Bool) throws {
        let screen = physical ? physicalNotchScreen() : ScreenSnapshot(displayID: 7,
                                                                       frame: CGRect(x: 0, y: 0, width: 1_440, height: 900),
                                                                       visibleFrame: CGRect(x: 0, y: 0, width: 1_440, height: 876))
        var settings = FeatureSettings()
        settings.compactStatusPriority = [.aiActivity, .transient]
        let normal = IslandNotice(id: "ai-active-fixture", title: String(repeating: "长", count: 100))
        var headphoneStyled = normal
        headphoneStyled.style = .headphone
        let expected = try #require(engine.compactBarFrame(for: screen, notices: [normal], settings: settings))
        #expect(engine.compactBarFrame(for: screen, notices: [headphoneStyled], settings: settings) == expected,
                "A notice's style cannot override the configured selected status")
        #expect(engine.compactBarFrame(for: ScreenLayoutEngine().layout(for: screen),
                                       notices: [headphoneStyled], settings: settings) == expected)
    }

    @Test(arguments: [false, true], [IslandLayoutStyle.notch, .pill])
    func headphoneNamesRemainBoundedByTheScreenAndExistingCompactLimit(physical: Bool, style: IslandLayoutStyle) throws {
        let notice = IslandNotice(id: "headphone-long", title: String(repeating: "长", count: 1_000),
                                  style: .headphone)
        for screenWidth in [CGFloat(180), 320, 1_512] {
            let screen = ScreenSnapshot(displayID: 42,
                                        frame: CGRect(x: -screenWidth, y: -200, width: screenWidth, height: 982),
                                        visibleFrame: CGRect(x: -screenWidth, y: -200, width: screenWidth, height: 950),
                                        safeAreaInsets: ScreenInsets(top: physical ? 32 : 0),
                                        auxiliaryTopLeftArea: physical ? CGRect(x: -screenWidth, y: 750,
                                                                                width: screenWidth / 2 - 40, height: 32) : nil,
                                        auxiliaryTopRightArea: physical ? CGRect(x: -screenWidth / 2 + 40, y: 750,
                                                                                 width: screenWidth / 2 - 40, height: 32) : nil)
            let settings = FeatureSettings(islandLayoutStyle: style)
            let frame = try #require(engine.compactBarFrame(for: screen, notices: [notice], settings: settings))
            #expect(frame.width <= min(screenWidth, ScreenLayoutConfiguration.quickActionRowWidth),
                    "Even a very long device name must not expand beyond the existing compact layout limit")
            #expect(screen.frame.contains(frame))
            #expect(frame == engine.compactBarFrame(for: ScreenLayoutEngine(configuration: settings.islandScreenConfiguration).layout(for: screen),
                                                    notices: [notice], settings: settings))
        }
    }

    @Test
    func externalHeadphoneNoticeFitsTheBatteryRowAndKeepsItsTopAnchor() throws {
        let notice = IslandNotice(id: "headphone-connection", title: "AirPods Pro", side: .left, style: .headphone)
        for menuHeight in [CGFloat(18), 22, 24, 25, 28, 32, 34, 48] {
            for reservesMenuBar in [false, true] {
                let screenFrame = CGRect(x: 1_512, y: -120, width: 1_440, height: 900)
                let screen = ScreenSnapshot(displayID: 7, frame: screenFrame,
                                            visibleFrame: CGRect(x: screenFrame.minX, y: screenFrame.minY, width: screenFrame.width,
                                                                 height: screenFrame.height - (reservesMenuBar ? menuHeight : 0)),
                                            menuBarHeightFallback: menuHeight)
                let idle = engine.compactBarFrame(for: screen)
                let actual = try #require(engine.compactBarFrame(for: screen, notices: [notice], settings: FeatureSettings()))
                let overlay = try #require(engine.compactBarFrame(for: ScreenLayoutEngine().layout(for: screen),
                                                                  notices: [notice], settings: FeatureSettings()))
                #expect(actual.height == max(36, menuHeight))
                #expect(actual.maxY == screenFrame.maxY)
                #expect(actual.midX == idle.midX)
                #expect(actual.width < idle.width, "The short connection row must tighten its unused horizontal space")
                #expect(actual == overlay)
                #expect(idle.height == menuHeight)
            }
        }
    }

    @Test
    func headphoneRowHeightAppliesOnlyWhileItWinsOnANotchlessDisplay() throws {
        let referenceDate = Date(timeIntervalSinceReferenceDate: 0)
        let headphone = IslandNotice(id: "headphone-connection", title: "AirPods Pro", side: .left,
                                     createdAt: referenceDate, style: .headphone)
        let laterFocus = IslandNotice(id: "focus-transition", title: "Work", side: .left,
                                      createdAt: referenceDate.addingTimeInterval(1), style: .status)
        let voice = IslandNotice(id: "voice-processing-left", title: "Processing", side: .left)
        let external = ScreenSnapshot(displayID: 7,
                                      frame: CGRect(x: 0, y: 0, width: 1_440, height: 900),
                                      visibleFrame: CGRect(x: 0, y: 0, width: 1_440, height: 876))
        let idle = engine.compactBarFrame(for: external)
        for notices in [[laterFocus], [headphone, laterFocus], [headphone, voice]] {
            let frame = try #require(engine.compactBarFrame(for: external, notices: notices, settings: FeatureSettings()))
            #expect(frame.height == idle.height)
            #expect(frame.maxY == idle.maxY)
        }
        let physical = physicalNotchScreen()
        let physicalIdle = engine.compactBarFrame(for: physical)
        let physicalHeadphone = try #require(engine.compactBarFrame(for: physical, notices: [headphone], settings: FeatureSettings()))
        #expect(physicalHeadphone.height == physicalIdle.height)
        #expect(physicalHeadphone.maxY == physicalIdle.maxY)
        #expect(physicalHeadphone.width > physicalIdle.width)
        #expect(physicalHeadphone.width < 380)
    }

    @Test
    func headphoneMinimumHeightNeverExtendsOutsideItsDisplay() throws {
        let notice = IslandNotice(id: "headphone-connection", title: "AirPods Pro", side: .left, style: .headphone)
        for screenHeight in [CGFloat(18), 24, 30, 34, 900] {
            let screen = ScreenSnapshot(displayID: 7,
                                        frame: CGRect(x: -1_440, y: -screenHeight, width: 1_440, height: screenHeight),
                                        visibleFrame: CGRect(x: -1_440, y: -screenHeight, width: 1_440, height: screenHeight),
                                        menuBarHeightFallback: 24)
            let actual = try #require(engine.compactBarFrame(for: screen, notices: [notice], settings: FeatureSettings()))
            let overlay = try #require(engine.compactBarFrame(for: ScreenLayoutEngine().layout(for: screen),
                                                              notices: [notice], settings: FeatureSettings()))
            #expect(actual.height == min(36, screenHeight))
            #expect(actual.minY >= screen.frame.minY)
            #expect(actual.maxY == screen.frame.maxY)
            #expect(actual == overlay)
        }
    }

    @Test
    func mediaNoticeHasSyncedLyricsRespectsItemOverrideAndMetadataFlags() {
        let noLyrics = NowPlayingSnapshot(title: "Track", artist: "Artist", album: nil, artworkData: nil,
                                          duration: 60, elapsedTime: 0, isPlaying: true, isVideo: false, lyrics: nil)
        let emptyLyrics = NowPlayingSnapshot(title: "Track", artist: "Artist", album: nil, artworkData: nil,
                                             duration: 60, elapsedTime: 0, isPlaying: true, isVideo: false,
                                             lyrics: SyncedLyrics(lines: []))
        let syncedLyrics = NowPlayingSnapshot(title: "Track", artist: "Artist", album: nil, artworkData: nil,
                                              duration: 60, elapsedTime: 0, isPlaying: true, isVideo: false,
                                              lyrics: SyncedLyrics(lines: [.init(time: 10, text: "Later")]))
        let videoWithLyrics = NowPlayingSnapshot(title: "Video", artist: "Channel", album: nil, artworkData: nil,
                                                 duration: 60, elapsedTime: 0, isPlaying: true, isVideo: true,
                                                 lyrics: SyncedLyrics(lines: [.init(time: 0, text: "Subtitle")]))
        let staleFlagOff = IslandNotice(
            id: "media-active-left", title: "Music",
            metadata: [SideNoticeLayoutEngine.mediaSyncedLyricsMetadataKey: "0", "compactLyric": "stale"]
        )
        let flagOn = IslandNotice(
            id: "media-active-left", title: "Music",
            metadata: [SideNoticeLayoutEngine.mediaSyncedLyricsMetadataKey: "1"]
        )
        let legacyLyric = IslandNotice(id: "media-active-left", title: "Music", metadata: ["compactLyric": "Legacy"])
        let blankLegacy = IslandNotice(id: "media-active-left", title: "Music", metadata: ["compactLyric": "   "])
        let bareNotice = IslandNotice(id: "media-active-left", title: "Music")
        let background = IslandNotice(
            id: "background-sound-left", title: "Rain",
            metadata: [SideNoticeLayoutEngine.mediaSyncedLyricsMetadataKey: "1"]
        )

        #expect(!SideNoticeLayoutEngine.mediaNoticeHasSyncedLyrics(staleFlagOff))
        #expect(SideNoticeLayoutEngine.mediaNoticeHasSyncedLyrics(flagOn))
        #expect(SideNoticeLayoutEngine.mediaNoticeHasSyncedLyrics(legacyLyric))
        #expect(!SideNoticeLayoutEngine.mediaNoticeHasSyncedLyrics(blankLegacy))
        #expect(!SideNoticeLayoutEngine.mediaNoticeHasSyncedLyrics(bareNotice))
        #expect(!SideNoticeLayoutEngine.mediaNoticeHasSyncedLyrics(flagOn, item: noLyrics))
        #expect(!SideNoticeLayoutEngine.mediaNoticeHasSyncedLyrics(flagOn, item: emptyLyrics))
        #expect(SideNoticeLayoutEngine.mediaNoticeHasSyncedLyrics(staleFlagOff, item: syncedLyrics))
        #expect(!SideNoticeLayoutEngine.mediaNoticeHasSyncedLyrics(flagOn, item: videoWithLyrics))
        #expect(!SideNoticeLayoutEngine.mediaNoticeHasSyncedLyrics(background, item: syncedLyrics))
    }

    @Test
    func detailedMediaFallsBackToCompactAcrossSurfacesWithoutMutatingSetting() throws {
        let simulated = ScreenSnapshot(
            displayID: 7,
            frame: CGRect(x: 0, y: 0, width: 1_440, height: 900),
            visibleFrame: CGRect(x: 0, y: 0, width: 1_440, height: 900),
            menuBarHeightFallback: 24
        )
        let physical = physicalNotchScreen()
        let introLyrics = SyncedLyrics(lines: [.init(time: 10, text: "Later")])
        let fallbackItems: [NowPlayingSnapshot?] = [
            nil,
            NowPlayingSnapshot(title: "Song", artist: "Artist", album: nil, artworkData: nil,
                               duration: 60, elapsedTime: 0, isPlaying: true, isVideo: false, lyrics: nil),
            NowPlayingSnapshot(title: "Song", artist: "Artist", album: nil, artworkData: nil,
                               duration: 60, elapsedTime: 0, isPlaying: true, isVideo: false,
                               lyrics: SyncedLyrics(lines: [])),
            NowPlayingSnapshot(title: "Video", artist: "Channel", album: nil, artworkData: nil,
                               duration: 60, elapsedTime: 0, isPlaying: true, isVideo: true, lyrics: nil),
            NowPlayingSnapshot(title: "Video", artist: "Channel", album: nil, artworkData: nil,
                               duration: 60, elapsedTime: 0, isPlaying: true, isVideo: true, lyrics: introLyrics),
        ]
        let syncedItem = NowPlayingSnapshot(title: "Song", artist: "Artist", album: nil, artworkData: nil,
                                            duration: 60, elapsedTime: 0, isPlaying: true, isVideo: false,
                                            lyrics: introLyrics)
        let notice = IslandNotice(id: "media-active-left", title: "Music", side: .left,
                                  metadata: [SideNoticeLayoutEngine.mediaSyncedLyricsMetadataKey: "0",
                                             "compactLyric": "stale"])

        for screen in [simulated, physical] {
            var detailed = FeatureSettings(mediaCompactStyle: .detailed, islandLayoutStyle: .notch)
            detailed.mediaShowLyricsAndInfo = true
            let compact = FeatureSettings(mediaCompactStyle: .compact, islandLayoutStyle: .notch)
            let expectedCompact = try #require(engine.compactBarFrame(for: screen, notices: [notice], settings: compact))
            for item in fallbackItems {
                let frame = try #require(engine.compactBarFrame(for: screen, notices: [notice],
                                                                settings: detailed, mediaItem: item))
                #expect(frame == expectedCompact)
                let sizing = try #require(engine.compactBarSizing(for: [notice], settings: detailed, mediaItem: item))
                #expect(!sizing.expandsForDetailedStatus)
                #expect(sizing.customPillPresentation?.showsMediaIdentity == false)
                #expect(sizing.customPillPresentation?.text == "")
                #expect(detailed.mediaCompactStyle == .detailed)
            }
            let introSizing = try #require(engine.compactBarSizing(for: [notice], settings: detailed, mediaItem: syncedItem))
            #expect(introSizing.expandsForDetailedStatus)
            #expect(introSizing.customPillPresentation?.showsMediaIdentity == true)
            let introFrame = try #require(engine.compactBarFrame(for: screen, notices: [notice],
                                                                 settings: detailed, mediaItem: syncedItem))
            #expect(introFrame.width > expectedCompact.width)
            #expect(detailed.mediaCompactStyle == .detailed)

            var cameraDetailed = FeatureSettings(mediaCompactStyle: .detailed, islandLayoutStyle: .pill,
                                                 islandPlacement: IslandPlacement(mode: .camera))
            cameraDetailed.mediaShowLyricsAndInfo = true
            let cameraCompact = FeatureSettings(mediaCompactStyle: .compact, islandLayoutStyle: .pill,
                                                islandPlacement: IslandPlacement(mode: .camera))
            let expectedCamera = try #require(engine.compactBarFrame(for: screen, notices: [notice], settings: cameraCompact))
            for item in fallbackItems {
                let frame = try #require(engine.compactBarFrame(for: screen, notices: [notice],
                                                                settings: cameraDetailed, mediaItem: item))
                #expect(frame == expectedCamera)
                #expect(cameraDetailed.mediaCompactStyle == .detailed)
            }
            let cameraIntro = try #require(engine.compactBarFrame(for: screen, notices: [notice],
                                                                  settings: cameraDetailed, mediaItem: syncedItem))
            #expect(cameraIntro.width == 240)
            #expect(cameraIntro.width > expectedCamera.width)
        }

        for edge in IslandEdge.allCases {
            for visualization in [MediaVisualizationStyle.waveform, .glow] {
                var detailed = FeatureSettings(islandLayoutStyle: .pill,
                                               islandPlacement: IslandPlacement(mode: .custom, edge: edge))
                detailed.mediaCompactStyle = .detailed
                detailed.mediaShowLyricsAndInfo = true
                detailed.mediaVisualizationStyle = visualization
                var compact = detailed
                compact.mediaCompactStyle = .compact
                let expectedCompact = try #require(engine.compactBarFrame(for: simulated, notices: [notice], settings: compact))
                for item in fallbackItems {
                    let frame = try #require(engine.compactBarFrame(for: simulated, notices: [notice],
                                                                    settings: detailed, mediaItem: item))
                    #expect(frame == expectedCompact)
                    let sizing = try #require(engine.compactBarSizing(for: [notice], settings: detailed, mediaItem: item))
                    #expect(!sizing.expandsForDetailedStatus)
                    #expect(sizing.customPillPresentation?.showsMediaIdentity == false)
                    #expect(sizing.customPillPresentation?.text == "")
                    #expect(detailed.mediaCompactStyle == .detailed)
                }
                let introSizing = try #require(engine.compactBarSizing(for: [notice], settings: detailed, mediaItem: syncedItem))
                #expect(introSizing.expandsForDetailedStatus)
                #expect(introSizing.customPillPresentation?.showsMediaIdentity == true)
            }
        }
    }
}
