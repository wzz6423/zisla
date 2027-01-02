import AppKit
import CoreGraphics
import ZislaCore

extension IslandNotice {
    public var isMicrophoneUsage: Bool { id == "system-av-microphone-in-use" }
}

public enum CompactStatusVisibilityPolicy {
    /// Selected persistent quota and voice processing stay visible independently of ordinary activity display durations.
    public static func mustRemainVisible(
        notices: [IslandNotice],
        selectedNotice: IslandNotice? = nil,
        activityDuration: ActivityNoticeDisplayDuration,
        focusDuration: FocusModeNoticeDisplayDuration
    ) -> Bool {
        let hasActivity = notices.contains {
            $0.id.hasPrefix("ai-active-") || $0.id.hasPrefix("media-active-")
                || $0.id.hasPrefix("background-sound-")
        }
        let hasFocusMode = notices.contains { $0.id.hasPrefix("focus-mode-") }
        let hasVoiceProcessing = notices.contains { $0.id.hasPrefix("voice-processing-") }
        return hasVoiceProcessing || selectedNotice?.id == AIAccountBalanceNoticeController.pinnedID
            || notices.contains { $0.id.hasPrefix(MeetingCountdown.noticePrefix) }
            || (hasActivity && activityDuration == .always)
            || (hasFocusMode && focusDuration == .always)
    }
}

public struct CompactBarContourMetrics: Equatable, Sendable {
    public static let maximumTopInset: CGFloat = 14

    public let topInset: CGFloat
    public let bottomInset: CGFloat
    public let bottomRadius: CGFloat
    public let topWidth: CGFloat
    public let bottomWidth: CGFloat

    public init(size: CGSize) {
        let width = max(0, size.width)
        let height = max(0, size.height)
        topInset = min(Self.maximumTopInset, width / 2)
        bottomInset = 0
        // Flat-top Dynamic-Island contour: a straight top edge that bleeds into
        // the screen frame, and bottom corners flared with the same proportion
        // (~40%) as the physical MacBook notch's bottom radius.
        bottomRadius = min(12, height * 0.4)
        topWidth = max(0, width - topInset * 2)
        bottomWidth = width
    }
}

public struct CompactHeadphoneConnectionLayout {
    public static let outerInset: CGFloat = 6
    public static let centerInset: CGFloat = 4
    public static let glyphWidth: CGFloat = 42
    public static let identitySpacing: CGFloat = 8
    public static let batterySpacing: CGFloat = 4
    public static let batteryRingWidth: CGFloat = 20

    public let identityWidth: CGFloat
    public let batteryWidth: CGFloat

    public init(notice: IslandNotice, locale: Locale = AppLocalization.currentLanguage.locale) {
        let titleWidth = ceil((notice.title as NSString).size(withAttributes: [
            .font: NSFont.systemFont(ofSize: 10, weight: .semibold)
        ]).width)
        let detail = AppLocalization.string(notice.detail ?? "已连接", locale: locale)
        let detailWidth = ceil((detail as NSString).size(withAttributes: [
            .font: NSFont.systemFont(ofSize: 8, weight: .medium)
        ]).width)
        identityWidth = Self.glyphWidth + Self.identitySpacing + max(titleWidth, detailWidth)
        let levels = notice.batteryLevels ?? []
        let batteryCount = notice.symbolName == "headphones" ? 1 : levels.isEmpty ? 2 : min(3, levels.count)
        batteryWidth = CGFloat(batteryCount) * Self.batteryRingWidth
            + CGFloat(batteryCount - 1) * Self.batterySpacing
    }

    public var sideWidth: CGFloat {
        max(identityWidth, batteryWidth) + Self.outerInset + Self.centerInset
    }

    public func length(centerWidth: CGFloat) -> CGFloat {
        let desiredWidth = centerWidth > 0 ? centerWidth + sideWidth * 2
            : identityWidth + Self.identitySpacing + batteryWidth + Self.outerInset * 2
        return min(ScreenLayoutConfiguration.quickActionRowWidth, desiredWidth)
    }
}

public struct SideNoticeLayoutEngine: Equatable, Sendable {
    public static let compactStatusWingWidth: CGFloat = 40
    public static let mediaSyncedLyricsMetadataKey = "hasSyncedLyrics"
    private static let compactStatusAdditionalDigitWidth: CGFloat = 8
    static let compactProgressClearance: CGFloat = 2

    public static func mediaNoticeHasSyncedLyrics(
        _ notice: IslandNotice,
        item: NowPlayingSnapshot? = nil
    ) -> Bool {
        guard notice.id.hasPrefix("media-active-") else { return false }
        if let item {
            return item.hasSyncedLyrics
        }
        if let flag = notice.metadata?[mediaSyncedLyricsMetadataKey] {
            return flag == "1"
        }
        if let lyric = notice.metadata?["compactLyric"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !lyric.isEmpty {
            return true
        }
        return false
    }

    public static func usesDetailedMediaStyle(
        for notice: IslandNotice,
        settings: FeatureSettings,
        item: NowPlayingSnapshot? = nil
    ) -> Bool {
        settings.mediaCompactStyle == .detailed && mediaNoticeHasSyncedLyrics(notice, item: item)
    }

    public static func compactStatusWingWidth(forCount count: Int) -> CGFloat {
        let digitCount = String(max(0, count)).count
        return compactStatusWingWidth
            + CGFloat(max(0, digitCount - 2)) * compactStatusAdditionalDigitWidth
    }

    private static func microphoneUsageWingWidth(for presentation: CompactPillStatusPresentation, height: CGFloat) -> CGFloat {
        let textWidth = ceil((presentation.text as NSString).size(withAttributes: [
            .font: NSFont.systemFont(ofSize: 11, weight: .medium)
        ]).width)
        return max(height - 8, textWidth) + CompactPillStatusPresentation.trailingInset
    }

    enum Layout {
        static let compactWingWidth = SideNoticeLayoutEngine.compactStatusWingWidth
        /// Countdown expanded bar aligned to the simulated 240 pt island width for notch-less devices,
        /// ensuring `HH:MM:SS` is not squeezed by the notch's corner radii and masks.
        static let compactBarSideExtension: CGFloat = 40
        /// Accessory status keeps the device identity and battery readings outside the physical notch.
        static let compactBarAccessoryAdditionalSideExtension: CGFloat = 70
        /// The music detail view needs to fit cover art + title/artist (left) or waveform + scrolling lyrics (right),
        /// requiring wider wings than the countdown expanded bar.
        static let compactBarMediaDetailSideWidth: CGFloat = 160
        /// Notch-less devices render one continuous media row and do not need the physical-notch center gap.
        static let compactBarMediaDetailSimulatedWidth: CGFloat = 380
        static let defaultCompactWingHeight: CGFloat = 34
        static let compactBarNavigationInset: CGFloat = 1
        static let compactOverlap: CGFloat = 0
    }

    public init() {}

    public static func isDismissibleCompactNotice(_ notice: IslandNotice) -> Bool {
        let dedicatedPrefixes = [
            "ai-active-", "update-available-", "media-active-", "background-sound-", "focus-countdown-",
            MeetingCountdown.noticePrefix, "focus-mode-", "focus-transition", "mail-notification-", "toolbox-reminder-",
            "browser-download-", "video-download-", "voice-processing-", "screen-recording-operation-",
            DevPortsScanner.noticeIDPrefix,
        ]
        return notice.style != .headphone
            && !notice.isMicrophoneUsage
            && !LowBatteryNoticeController.isLowBatteryNotice(notice)
            && !AIAccountBalanceNoticeController.isBalanceNotice(notice)
            && !dedicatedPrefixes.contains(where: notice.id.hasPrefix)
    }

    private static func isUrgentTransient(_ notice: IslandNotice) -> Bool {
        notice.id.hasPrefix("focus-transition") || LowBatteryNoticeController.isLowBatteryNotice(notice)
            || AIAccountBalance.isLowBalanceNotice(notice)
    }

    public static func transientCompactPresentation(for notices: [IslandNotice]) -> CompactPillStatusPresentation? {
        let hasUrgentNotice = notices.contains(where: isUrgentTransient)
        let selected = notices.filter {
            isUrgentTransient($0) || $0.style == .headphone
                || (!hasUrgentNotice && (isDismissibleCompactNotice($0) || $0.isMicrophoneUsage))
        }.max { $0.createdAt < $1.createdAt }
        guard let selected else { return nil }
        if isDismissibleCompactNotice(selected) {
            if selected.style == .message {
                let suffix = "-" + selected.side.rawValue
                if selected.id.hasSuffix(suffix) {
                    let otherSide = selected.side == .left ? NoticeSide.right : .left
                    let prefix = selected.id.dropLast(selected.side.rawValue.count)
                    if let paired = notices.first(where: { $0.id == prefix + otherSide.rawValue && $0.style == .message && $0.side == otherSide }) {
                        let sender = selected.side == .left ? selected : paired
                        let message = selected.side == .right ? selected : paired
                        let text = distinctNonEmptyTextParts([selected.appName, sender.title, message.title]).joined(separator: " · ")
                        return CompactPillStatusPresentation(priority: .transient, notice: sender, text: text,
                                                             dismissalIDs: [sender.id, message.id])
                    }
                }
                let text = distinctNonEmptyTextParts([selected.appName, selected.title, selected.detail]).joined(separator: " · ")
                return CompactPillStatusPresentation(priority: .transient, notice: selected, text: text,
                                                     dismissalIDs: [selected.id])
            }
            let text = [selected.title, selected.detail].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
            return CompactPillStatusPresentation(priority: .transient, notice: selected, text: text,
                                                 dismissalIDs: [selected.id])
        }

        let batteries = selected.batteryLevels?.compactMap { battery in
            battery.level.map { "\(battery.label) \($0)%" }
        }.joined(separator: " ") ?? ""
        let detail = batteries.isEmpty ? selected.detail ?? "" : batteries
        let text = selected.style == .headphone
            ? [selected.title, detail].filter { !$0.isEmpty }.joined(separator: " ")
            : detail
        return CompactPillStatusPresentation(priority: .transient, notice: selected, text: text)
    }

    private static func distinctNonEmptyTextParts(_ rawParts: [String?]) -> [String] {
        var result: [String] = []
        for raw in rawParts {
            guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { continue }
            if let last = result.last, last.caseInsensitiveCompare(trimmed) == .orderedSame { continue }
            result.append(trimmed)
        }
        return result
    }

    /// Urgent transitions take precedence over the user's normal collapsed-status ordering.
    public static func selectedCompactStatusPriority(
        for notices: [IslandNotice],
        settings: FeatureSettings,
        systemMonitorAvailable: Bool = false
    ) -> CompactStatusPriority? {
        if notices.contains(where: isUrgentTransient) { return .transient }
        return CompactStatusPriority.normalized(settings.compactStatusPriority).first {
            compactStatusIsAvailable($0, notices: notices,
                                     systemMonitorAvailable: systemMonitorAvailable && settings.systemMonitorEnabled
                                         && settings.effectiveStatusIconDestination == .island)
        }
    }

    public static func screenRecordingOperationNotice(
        for notices: [IslandNotice], settings: FeatureSettings
    ) -> IslandNotice? {
        guard settings.sideNoticesEnabled,
              !notices.contains(where: { $0.id.hasPrefix("voice-processing-") }),
              selectedCompactStatusPriority(for: notices, settings: settings) != .transient else { return nil }
        return notices.first { $0.id.hasPrefix("screen-recording-operation-") }
    }

    public static func devPortsBadgeNotice(
        for notices: [IslandNotice],
        settings: FeatureSettings,
        systemMonitorAvailable: Bool = false
    ) -> IslandNotice? {
        guard settings.sideNoticesEnabled,
              settings.devPortsEnabled,
              settings.devPortsSettings.showCollapsedBadge,
              selectedCompactStatusPriority(
                  for: notices,
                  settings: settings,
                  systemMonitorAvailable: systemMonitorAvailable
              ) == nil else { return nil }
        return notices.first { $0.id.hasPrefix(DevPortsScanner.noticeIDPrefix) }
    }

    public func compactWingHeight(
        for screen: ScreenSnapshot,
        progressGlowEnabled: Bool = false
    ) -> CGFloat {
        let layout = ScreenLayoutEngine().layout(for: screen)
        guard layout.topology.hasPhysicalNotch else { return 0 }
        return compactBarHeight(
            for: screen,
            anchor: layout.topology.anchorFrame,
            progressGlowEnabled: progressGlowEnabled
        )
    }

    public func compactBarFrame(
        for screen: ScreenSnapshot,
        extendsForFocusCountdown: Bool = false,
        expandsForDetailedMedia: Bool = false
    ) -> CGRect {
        compactBarFrame(
            for: screen,
            sideExtension: extendsForFocusCountdown ? Layout.compactBarSideExtension : 0,
            expandsForDetailedMedia: expandsForDetailedMedia,
            progressGlowEnabled: false,
            compactPresentation: nil
        )
    }

    private func compactBarFrame(
        for screen: ScreenSnapshot,
        sideExtension: CGFloat,
        expandsForDetailedMedia: Bool,
        progressGlowEnabled: Bool,
        compactPresentation: CompactPillStatusPresentation?,
        compactWingWidth: CGFloat = Layout.compactWingWidth,
        minimumSimulatedHeight: CGFloat = 0
    ) -> CGRect {
        compactBarFrame(
            for: ScreenLayoutEngine().layout(for: screen),
            sideExtension: sideExtension,
            expandsForDetailedMedia: expandsForDetailedMedia,
            progressGlowEnabled: progressGlowEnabled,
            compactPresentation: compactPresentation,
            compactWingWidth: compactWingWidth,
            minimumSimulatedHeight: minimumSimulatedHeight
        )
    }

    public func compactBarFrame(
        for screen: ScreenSnapshot,
        notices: [IslandNotice],
        settings: FeatureSettings,
        browserDownloadCount: Int = 0,
        systemMonitorAvailable: Bool = false,
        mediaItem: NowPlayingSnapshot? = nil
    ) -> CGRect? {
        guard let sizing = compactBarSizing(
            for: notices,
            settings: settings,
            browserDownloadCount: browserDownloadCount,
            systemMonitorAvailable: systemMonitorAvailable,
            mediaItem: mediaItem
        ) else { return nil }
        if settings.islandLayoutStyle == .pill {
            var configuration = settings.islandScreenConfiguration
            configuration.expandsForDetailedStatus = sizing.expandsForDetailedStatus
            configuration.compactStatusLength = sizing.customPillLength
            configuration.compactStatusSideWidth = sizing.compactStatusSideWidth
            return ScreenLayoutEngine(configuration: configuration).layout(for: screen).collapsedFrame
        }
        return compactBarFrame(
            for: screen,
            sideExtension: sizing.sideExtension,
            expandsForDetailedMedia: sizing.expandsForDetailedStatus,
            progressGlowEnabled: sizing.progressGlowEnabled,
            compactPresentation: sizing.customPillPresentation,
            compactWingWidth: sizing.compactWingWidth,
            minimumSimulatedHeight: sizing.minimumSimulatedHeight
        )
    }

    /// Mirrors `compactBarFrame(for: ScreenSnapshot, ...)` for overlays that already own a screen layout.
    public func compactBarFrame(
        for layout: ScreenOverlayLayout,
        extendsForFocusCountdown: Bool = false,
        expandsForDetailedMedia: Bool = false
    ) -> CGRect {
        compactBarFrame(
            for: layout,
            sideExtension: extendsForFocusCountdown ? Layout.compactBarSideExtension : 0,
            expandsForDetailedMedia: expandsForDetailedMedia,
            progressGlowEnabled: false,
            compactPresentation: nil
        )
    }

    private func compactBarFrame(
        for layout: ScreenOverlayLayout,
        sideExtension: CGFloat,
        expandsForDetailedMedia: Bool,
        progressGlowEnabled: Bool,
        compactPresentation: CompactPillStatusPresentation?,
        compactWingWidth: CGFloat = Layout.compactWingWidth,
        minimumSimulatedHeight: CGFloat = 0
    ) -> CGRect {
        if layout.style == .pill {
            return ScreenLayoutEngine.compactPillFrame(
                layout.collapsedFrame, edge: layout.edge, bounds: layout.placementBounds,
                center: layout.edge.isVertical ? layout.collapsedFrame.midY : layout.collapsedFrame.midX,
                physicalOcclusionFrame: layout.physicalOcclusionFrame,
                placementMode: layout.placementMode,
                screenFrame: layout.screenFrame,
                inwardDistance: ScreenLayoutEngine.edgeDistance(
                    of: layout.collapsedFrame, in: layout.screenFrame, edge: layout.edge
                ),
                expandsForDetailedStatus: expandsForDetailedMedia
            )
        }
        let anchor = layout.topology.anchorFrame
        let baseWidth: CGFloat
        if layout.topology.hasPhysicalNotch {
            let visibleWingWidth = expandsForDetailedMedia
                ? Layout.compactBarMediaDetailSideWidth - Layout.compactOverlap
                : compactWingWidth
                + max(0, sideExtension)
                - Layout.compactOverlap
            baseWidth = anchor.width + visibleWingWidth * 2
        } else {
            baseWidth = expandsForDetailedMedia
                ? Layout.compactBarMediaDetailSimulatedWidth
                : anchor.width
        }
        let height = layout.topology.hasPhysicalNotch
            ? compactBarHeight(
                topBarHeight: layout.topBarHeight,
                anchor: anchor,
                screenHeight: layout.screenFrame.height,
                progressGlowEnabled: progressGlowEnabled
            )
            : min(layout.screenFrame.height, max(anchor.height, minimumSimulatedHeight))
        let contentWidth: CGFloat
        if let compactPresentation, compactPresentation.priority == .transient,
           compactPresentation.notice.style == .headphone {
            contentWidth = CompactHeadphoneConnectionLayout(notice: compactPresentation.notice)
                .length(centerWidth: layout.topology.hasPhysicalNotch ? anchor.width : 0)
        } else if let compactPresentation, compactPresentation.notice.isMicrophoneUsage {
            contentWidth = layout.topology.hasPhysicalNotch
                ? anchor.width + Self.microphoneUsageWingWidth(for: compactPresentation, height: height) * 2
                : max(anchor.width, compactPresentation.length(thickness: height, edge: .top))
        } else if let compactPresentation, compactPresentation.isAccountBalance {
            contentWidth = layout.topology.hasPhysicalNotch
                ? anchor.width + compactPresentation.accountBalanceSideWidth(thickness: height) * 2
                : compactPresentation.length(thickness: height, edge: .top)
        } else if let compactPresentation, !compactPresentation.dismissalIDs.isEmpty {
            let length = compactPresentation.length(thickness: height, edge: .top)
            contentWidth = layout.topology.hasPhysicalNotch ? anchor.width + length * 2 : max(anchor.width, length)
        } else {
            contentWidth = baseWidth
        }
        let width = min(layout.screenFrame.width, contentWidth)
        let x = min(
            max(layout.screenFrame.minX, anchor.midX - width / 2),
            layout.screenFrame.maxX - width
        )
        let topEdge = layout.topology.hasPhysicalNotch ? layout.screenFrame.maxY : anchor.maxY
        return CGRect(
            x: x,
            y: topEdge - height,
            width: width,
            height: height
        )
    }

    public func compactBarFrame(
        for layout: ScreenOverlayLayout,
        notices: [IslandNotice],
        settings: FeatureSettings,
        browserDownloadCount: Int = 0,
        mediaItem: NowPlayingSnapshot? = nil
    ) -> CGRect? {
        if settings.effectiveStatusIconDestination == .island { return layout.collapsedFrame }
        guard let sizing = compactBarSizing(
            for: notices,
            settings: settings,
            browserDownloadCount: browserDownloadCount,
            mediaItem: mediaItem
        ) else { return nil }
        if layout.style == .pill {
            let initial = layout.collapsedFrame
            let center: CGFloat
            if layout.placementMode == .custom {
                center = layout.edge.isVertical
                    ? layout.screenFrame.minY + layout.screenFrame.height * settings.islandPlacement.offset
                    : layout.screenFrame.minX + layout.screenFrame.width * settings.islandPlacement.offset
            } else {
                center = initial.midX
            }
            return ScreenLayoutEngine.compactPillFrame(
                initial, edge: layout.edge, bounds: layout.placementBounds,
                center: center,
                physicalOcclusionFrame: layout.physicalOcclusionFrame,
                placementMode: layout.placementMode,
                screenFrame: layout.screenFrame,
                inwardDistance: CGFloat(settings.islandPlacement.inwardDistance),
                expandsForDetailedStatus: sizing.expandsForDetailedStatus,
                compactStatusLength: sizing.customPillLength,
                compactStatusSideWidth: sizing.compactStatusSideWidth
            )
        }
        return compactBarFrame(
            for: layout,
            sideExtension: sizing.sideExtension,
            expandsForDetailedMedia: sizing.expandsForDetailedStatus,
            progressGlowEnabled: sizing.progressGlowEnabled,
            compactPresentation: sizing.customPillPresentation,
            compactWingWidth: sizing.compactWingWidth,
            minimumSimulatedHeight: sizing.minimumSimulatedHeight
        )
    }

    /// Sizes the selected compact presentation; a queued balance cannot widen a newer unrelated transient.
    /// Detailed quota shares the existing expansion path while headphone and camera-gap geometry remain independent.
    public func compactBarSizing(
        for notices: [IslandNotice],
        settings: FeatureSettings,
        browserDownloadCount: Int = 0,
        systemMonitorAvailable: Bool = false,
        mediaItem: NowPlayingSnapshot? = nil
    ) -> (
        sideExtension: CGFloat,
        expandsForDetailedStatus: Bool,
        progressGlowEnabled: Bool,
        compactWingWidth: CGFloat,
        minimumSimulatedHeight: CGFloat,
        customPillLength: CGFloat,
        compactStatusSideWidth: CGFloat?,
        customPillPresentation: CompactPillStatusPresentation?
    )? {
        let thickness = settings.islandLayoutStyle == .pill && settings.islandPlacement.mode == .custom
            ? max(CGFloat(settings.islandPillHeight), CompactPillStatusPresentation.minimumThickness)
            : CGFloat(settings.islandPillHeight)
        if let notice = notices.first(where: { $0.id.hasPrefix("voice-processing-") }) {
            let presentation = CompactPillStatusPresentation(priority: nil, notice: notice,
                                                             text: notice.detail ?? "")
            return (0, false, false, Layout.compactWingWidth, 0,
                    presentation.length(thickness: thickness, edge: settings.islandPlacement.edge), nil, presentation)
        }
        if Self.screenRecordingOperationNotice(for: notices, settings: settings) != nil {
            return (0, false, settings.collapsedProgressGlowEnabled, Layout.compactWingWidth, 0,
                    thickness * 2 + 6 + CompactPillStatusPresentation.trailingInset * 2, nil, nil)
        }
        let selectedPriority = Self.selectedCompactStatusPriority(
            for: notices,
            settings: settings,
            systemMonitorAvailable: systemMonitorAvailable
        )
        guard let selectedPriority else {
            guard let badge = Self.devPortsBadgeNotice(
                for: notices,
                settings: settings,
                systemMonitorAvailable: systemMonitorAvailable
            ) else { return nil }
            let count = Int(badge.detail ?? "") ?? 0
            let presentation = CompactPillStatusPresentation(priority: nil, notice: badge, text: badge.detail ?? "")
            return (0, false, false, Self.compactStatusWingWidth(forCount: count), 0,
                    presentation.length(thickness: thickness, edge: settings.islandPlacement.edge), nil, presentation)
        }
        if selectedPriority == .systemMonitor { return nil }
        let selectedPresentation = compactPillPresentation(
            for: selectedPriority, notices: notices, settings: settings, mediaItem: mediaItem
        )
        let expandsForDetailedStatus = switch selectedPriority {
        case .media:
            selectedPresentation.map { Self.usesDetailedMediaStyle(for: $0.notice, settings: settings, item: mediaItem) } == true
        case .mail:
            settings.mailCompactStyle == .detailed
        case .transient, .aiAccountBalance:
            settings.aiAccountBalanceCompactStyle == .detailed && selectedPresentation?.isAccountBalance == true
        default:
            false
        }
        let displayedTransientNotice = selectedPriority == .transient ? selectedPresentation?.notice : nil
        let displaysHeadphone = selectedPriority == .transient
            && displayedTransientNotice?.style == .headphone
        let displaysAccessoryBattery = displayedTransientNotice.map {
            LowBatteryNoticeController.isLowBatteryNotice($0) && $0.batteryLevels != nil
        } == true
        let sideExtension: CGFloat
        if expandsForDetailedStatus {
            sideExtension = 0
        } else if displaysHeadphone || displaysAccessoryBattery {
            sideExtension = Layout.compactBarSideExtension
                + Layout.compactBarAccessoryAdditionalSideExtension
        } else if selectedPriority == .focusCountdown {
            sideExtension = Layout.compactBarSideExtension + Layout.compactWingWidth
        } else if selectedPriority == .transient || selectedPriority == .meeting {
            sideExtension = Layout.compactBarSideExtension
        } else {
            sideExtension = 0
        }
        let selectedStatusSupportsProgressGlow = switch selectedPriority {
        case .media:
            notices.contains { $0.id.hasPrefix("media-active-") }
        case .browserDownload, .videoDownload, .focusCountdown:
            true
        default:
            false
        }
        let progressGlowEnabled = settings.collapsedProgressGlowEnabled
            && selectedStatusSupportsProgressGlow
        let compactWingWidth = switch selectedPriority {
        case .aiActivity:
            Self.compactStatusWingWidth(forCount: notices.count(where: { $0.id.hasPrefix("ai-active-") }))
        case .browserDownload:
            Self.compactStatusWingWidth(forCount: browserDownloadCount)
        default:
            Layout.compactWingWidth
        }
        let presentation = selectedPresentation
        let cameraSideWidth: CGFloat?
        if settings.islandLayoutStyle != .pill || settings.islandPlacement.mode != .camera {
            cameraSideWidth = nil
        } else if selectedPriority == .focusCountdown {
            cameraSideWidth = Layout.compactWingWidth + sideExtension
        } else if let presentation, presentation.notice.isMicrophoneUsage {
            cameraSideWidth = Self.microphoneUsageWingWidth(for: presentation, height: ScreenLayoutConfiguration.cameraPillHeight)
        } else if let presentation, presentation.isAccountBalance {
            cameraSideWidth = presentation.accountBalanceSideWidth(thickness: ScreenLayoutConfiguration.cameraPillHeight)
        } else if let presentation, !presentation.dismissalIDs.isEmpty {
            cameraSideWidth = presentation.length(thickness: ScreenLayoutConfiguration.cameraPillHeight, edge: .top)
        } else {
            cameraSideWidth = displaysHeadphone
                ? displayedTransientNotice.map { CompactHeadphoneConnectionLayout(notice: $0).sideWidth } : nil
        }
        return (
            sideExtension,
            expandsForDetailedStatus,
            progressGlowEnabled,
            compactWingWidth,
            displaysHeadphone ? Layout.defaultCompactWingHeight + 2 : 0,
            presentation?.length(thickness: thickness, edge: settings.islandPlacement.edge) ?? thickness,
            cameraSideWidth,
            presentation
        )
    }

    public func compactPillPresentations(
        for notices: [IslandNotice], settings: FeatureSettings, mediaItem: NowPlayingSnapshot? = nil
    ) -> [CompactPillStatusPresentation] {
        CompactStatusPriority.normalized(settings.compactStatusPriority).flatMap { priority in
            if priority == .focusCountdown {
                return Self.orderedFocusCountdownNotices(for: notices).prefix(2).map {
                    CompactPillStatusPresentation(priority: priority, notice: $0, text: $0.detail ?? "")
                }
            }
            return compactPillPresentation(
                for: priority, notices: notices, settings: settings, mediaItem: mediaItem
            ).map { [$0] } ?? []
        }
    }

    public static func orderedFocusCountdownNotices(for notices: [IslandNotice]) -> [IslandNotice] {
        var keys: Set<String> = []
        return notices.enumerated()
            .filter { $0.element.id.hasPrefix("focus-countdown-") }
            .sorted {
                let left = Int($0.element.metadata?["timerOrder"] ?? "") ?? 0
                let right = Int($1.element.metadata?["timerOrder"] ?? "") ?? 0
                return left == right ? $0.offset < $1.offset : left < right
            }
            .map(\.element)
            .filter { keys.insert($0.metadata?["timerKey"] ?? $0.id).inserted }
    }

    /// Selects the latest transient consistently with sizing and restricts persistent quota to custom placement.
    private func compactPillPresentation(
        for selectedPriority: CompactStatusPriority,
        notices: [IslandNotice],
        settings: FeatureSettings,
        mediaItem: NowPlayingSnapshot? = nil
    ) -> CompactPillStatusPresentation? {
        if selectedPriority == .transient { return Self.transientCompactPresentation(for: notices) }
        let selectedNotice: IslandNotice? = switch selectedPriority {
        case .transient: nil
        case .updateAvailable: notices.first { $0.id.hasPrefix("update-available-") }
        case .mail: notices.filter { $0.id.hasPrefix("mail-notification-") }.max { $0.createdAt < $1.createdAt }
        case .videoDownload: notices.first { $0.id.hasPrefix("video-download-") }
        case .browserDownload: notices.first { $0.id.hasPrefix("browser-download-") }
        case .focusCountdown: Self.orderedFocusCountdownNotices(for: notices).first
        case .meeting: notices.first { $0.id.hasPrefix(MeetingCountdown.noticePrefix) }
        case .toolboxReminder: notices.first { $0.id.hasPrefix("toolbox-reminder-") }
        case .aiActivity: notices.first { $0.id.hasPrefix("ai-active-") }
        case .aiAccountBalance: settings.islandPlacement.mode == .custom && settings.aiAccountBalancePinnedInCustomIsland
            ? notices.first { $0.id == AIAccountBalanceNoticeController.pinnedID } : nil
        case .media: notices.first { $0.id.hasPrefix("media-active-") }
            ?? notices.first { $0.id.hasPrefix("background-sound-") }
        case .focusMode: notices.first { $0.id.hasPrefix("focus-mode-") }
        case .systemMonitor: nil
        }
        let detailedMedia = selectedNotice.map {
            Self.usesDetailedMediaStyle(for: $0, settings: settings, item: mediaItem)
        } == true
        let aiNotices = selectedPriority == .aiActivity ? notices.filter { $0.id.hasPrefix("ai-active-") } : []
        let aiCount = aiNotices.count
        let text: String
        switch selectedPriority {
        case .aiActivity:
            text = aiCount > 999 ? "999+" : String(aiCount)
        case .media:
            text = detailedMedia && settings.mediaShowLyricsAndInfo
                ? selectedNotice?.metadata?["compactLyric"] ?? "" : ""
        case .mail:
            text = settings.mailCompactStyle == .detailed
                ? [selectedNotice?.title, selectedNotice?.detail].compactMap { $0 }.joined(separator: " ") : ""
        case .browserDownload, .videoDownload:
            if let progress = selectedNotice?.progress, progress.isFinite {
                text = "\(Int(min(1, max(0, progress)) * 100))%"
            } else {
                text = selectedNotice?.detail ?? ""
            }
        default:
            text = selectedNotice?.detail ?? ""
        }
        return selectedNotice.map {
            CompactPillStatusPresentation(priority: selectedPriority, notice: $0, text: text,
                                          aiCount: aiCount, aiNotices: aiNotices,
                                          showsWaveform: selectedPriority == .media && $0.id.hasPrefix("media-active-")
                                              && settings.mediaVisualizationStyle == .waveform,
                                          showsMediaIdentity: selectedPriority == .media && $0.id.hasPrefix("media-active-")
                                              && detailedMedia && settings.mediaShowLyricsAndInfo)
        }
    }

    /// Resolves ordinary priority availability; urgent quota and battery alerts are selected before this ordering.
    private static func compactStatusIsAvailable(
        _ priority: CompactStatusPriority,
        notices: [IslandNotice],
        systemMonitorAvailable: Bool
    ) -> Bool {
        return switch priority {
        case .transient:
            notices.contains { $0.style == .headphone || $0.isMicrophoneUsage || isDismissibleCompactNotice($0) }
        case .updateAvailable:
            notices.contains { $0.id.hasPrefix("update-available-") }
        case .mail:
            notices.contains { $0.id.hasPrefix("mail-notification-") }
        case .videoDownload:
            notices.contains { $0.id.hasPrefix("video-download-") }
        case .browserDownload:
            notices.contains { $0.id.hasPrefix("browser-download-") }
        case .focusCountdown:
            notices.contains { $0.id.hasPrefix("focus-countdown-") }
        case .meeting:
            notices.contains { $0.id.hasPrefix(MeetingCountdown.noticePrefix) }
        case .toolboxReminder:
            notices.contains { $0.id.hasPrefix("toolbox-reminder-") }
        case .aiActivity:
            notices.contains { $0.id.hasPrefix("ai-active-") }
        case .aiAccountBalance:
            notices.contains { $0.id == AIAccountBalanceNoticeController.pinnedID }
        case .media:
            notices.contains {
                $0.id.hasPrefix("media-active-") || $0.id.hasPrefix("background-sound-")
            }
        case .focusMode:
            notices.contains { $0.id.hasPrefix("focus-mode-") }
        case .systemMonitor:
            systemMonitorAvailable
        }
    }

    private func compactBarHeight(
        for screen: ScreenSnapshot,
        anchor: CGRect,
        progressGlowEnabled: Bool
    ) -> CGFloat {
        compactBarHeight(
            topBarHeight: screen.topBarHeight,
            anchor: anchor,
            screenHeight: screen.frame.height,
            progressGlowEnabled: progressGlowEnabled
        )
    }

    private func compactBarHeight(
        topBarHeight: CGFloat,
        anchor: CGRect,
        screenHeight: CGFloat,
        progressGlowEnabled: Bool
    ) -> CGFloat {
        let progressClearance = progressGlowEnabled ? Self.compactProgressClearance : 0
        let baseHeight = max(
            anchor.height,
            max(0, topBarHeight) - Layout.compactBarNavigationInset
        )
        return min(max(0, screenHeight), baseHeight + progressClearance)
    }
}
