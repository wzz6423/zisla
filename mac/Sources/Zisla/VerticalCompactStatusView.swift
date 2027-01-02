import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

struct VerticalStatusText: View {
    let text: String
    let availableWidth: CGFloat
    let availableHeight: CGFloat
    let scrollProgress: Double?
    let scrollsAutomatically: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var automaticScrollProgress: CGFloat = 0

    init(text: String, availableWidth: CGFloat = 24, availableHeight: CGFloat,
         scrollProgress: Double? = nil, scrollsAutomatically: Bool = false) {
        self.text = text
        self.availableWidth = availableWidth
        self.availableHeight = availableHeight
        self.scrollProgress = scrollProgress
        self.scrollsAutomatically = scrollsAutomatically
    }

    var body: some View {
        let usesScrolling = scrollProgress != nil || scrollsAutomatically
        let rows = CompactPillStatusPresentation.verticalTextRows(text, availableWidth: availableWidth,
                                                                  availableHeight: usesScrolling ? CGFloat(text.count) * 14 : availableHeight)
        let travel = max(0, CGFloat(rows.count) * 14 - 1 - availableHeight)
        let content = VStack(spacing: 1) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                Text(row.text)
                    .font(.system(size: 11, weight: .medium))
                    .rotationEffect(.degrees(row.rotatesClockwise ? 90 : 0))
                    .frame(height: 13)
            }
        }
        Group {
            if usesScrolling {
                content
                    .fixedSize(horizontal: false, vertical: true)
                    .offset(y: -travel * CGFloat(min(max(scrollProgress ?? Double(automaticScrollProgress), 0), 1)))
                    .frame(width: availableWidth, height: availableHeight, alignment: .top)
                    .clipped()
            } else {
                content
            }
        }
        .task {
            automaticScrollProgress = 0
            guard scrollsAutomatically, !reduceMotion else { return }
            withAnimation(.linear(duration: Double(travel) / TransientNoticeMetrics.pointsPerSecond)) {
                automaticScrollProgress = 1
            }
        }
        .id(AutomaticAnimationIdentity(text: text, width: availableWidth, height: availableHeight,
                                       scrollsAutomatically: scrollsAutomatically, usesExternalProgress: scrollProgress != nil,
                                       reduceMotion: reduceMotion))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }

    private struct AutomaticAnimationIdentity: Hashable {
        let text: String
        let width: CGFloat
        let height: CGFloat
        let scrollsAutomatically: Bool
        let usesExternalProgress: Bool
        let reduceMotion: Bool
    }
}

struct CompactPillStatusContent: View {
    let presentation: CompactPillStatusPresentation
    let text: String
    let edge: IslandEdge
    let visualizationStyle: MediaVisualizationStyle
    let item: NowPlayingSnapshot?
    let date: Date
    var leadingInset: CGFloat = CompactPillStatusPresentation.trailingInset
    var controlRegionThickness: CGFloat? = nil
    var onJoinMeeting: (String) -> Void = { _ in }
    var onOpenIMNotifications: () -> Void = {}
    var queue: SideNoticeQueue?
    var centerInset: CGFloat = 0
    var onOpenNoticeApp: ((String) -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection

    nonisolated static func transientPresentation(message: String) -> CompactPillStatusPresentation {
        CompactPillStatusPresentation(priority: .transient,
                                      notice: IslandNotice(id: "app-transient", title: message, symbolName: "exclamationmark.triangle.fill"),
                                      text: message)
    }

    nonisolated static func displayText(
        for presentation: CompactPillStatusPresentation,
        settings: FeatureSettings,
        item: NowPlayingSnapshot?,
        at date: Date
    ) -> String {
        if presentation.isMedia, settings.mediaCompactStyle == .detailed,
           settings.mediaShowLyricsAndInfo, let item {
            guard item.hasSyncedLyrics else { return "" }
            return item.lyrics?.currentLine(at: item.elapsedTime(at: date) ?? 0)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        }
        return presentation.text
    }

    private var lyricScrollProgress: Double? {
        guard presentation.isMedia, let item, !item.isVideo, let lyrics = item.lyrics else { return nil }
        return lyrics.currentLineProgress(at: item.elapsedTime(at: date) ?? 0, duration: item.duration) ?? 0
    }

    var body: some View {
        Group {
            if presentation.priority == .meeting, let id = presentation.notice.metadata?["eventID"] {
                Button { onJoinMeeting(id) } label: { content }
                    .buttonStyle(.plain)
                    .accessibilityLabel(AppLocalization.text("加入会议：%@ · %@", presentation.notice.title, text))
            } else {
                content
            }
        }
        .background {
            if presentation.priority == .focusCountdown {
                CompactIslandControlRegion()
                    .frame(width: edge.isVertical ? controlRegionThickness : nil,
                           height: edge.isVertical ? nil : controlRegionThickness)
            }
        }
    }

    private var showsDismissButton: Bool {
        queue != nil && !presentation.dismissalIDs.isEmpty
    }

    private var dismissButton: some View {
        Button {
            for id in presentation.dismissalIDs { queue?.dismiss(id: id) }
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 9, weight: .semibold))
                .frame(width: CompactPillStatusPresentation.dismissButtonLength,
                       height: CompactPillStatusPresentation.dismissButtonLength)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .background { CompactIslandControlRegion() }
        .accessibilityIdentifier("notice.dismiss")
        .accessibilityLabel(AppLocalization.text("关闭"))
        .help(AppLocalization.text("关闭"))
    }

    private var content: some View {
        GeometryReader { proxy in
            if presentation.notice.isMicrophoneUsage && !edge.isVertical {
                HStack(spacing: 0) {
                    statusIcon(size: max(0, proxy.size.height - 8))
                    Spacer(minLength: centerInset)
                    Text(text).font(.system(size: 11, weight: .medium)).fixedSize()
                }
                .padding(.leading, leadingInset)
                .padding(.trailing, CompactPillStatusPresentation.trailingInset)
                .frame(height: proxy.size.height)
                .environment(\.layoutDirection, .leftToRight)
            } else if presentation.isAccountBalance {
                CompactAIAccountBalanceBar(notice: presentation.notice,
                                           height: edge.isVertical ? proxy.size.width : proxy.size.height, edge: edge,
                                           leadingInset: leadingInset)
            } else if showsDismissButton && !edge.isVertical && centerInset > 0 {
                let wing = CGSize(width: max(0, (proxy.size.width - centerInset) / 2), height: proxy.size.height)
                HStack(spacing: 0) {
                    if presentation.notice.side == .left {
                        statusRow(size: wing, includesDismissButton: false)
                    } else {
                        dismissButton.frame(width: wing.width, height: wing.height, alignment: .leading)
                    }
                    Spacer(minLength: centerInset)
                    if presentation.notice.side == .right {
                        statusRow(size: wing, includesDismissButton: false)
                    } else {
                        dismissButton.frame(width: wing.width, height: wing.height, alignment: .trailing)
                    }
                }
                .environment(\.layoutDirection, .leftToRight)
            } else {
                statusRow(size: proxy.size, includesDismissButton: showsDismissButton)
            }
        }
        .foregroundStyle(.white)
        .accessibilityElement(children: presentation.priority == .focusCountdown || showsDismissButton ? .contain : .ignore)
        .accessibilityLabel(accessibilityDescription)
        .help(accessibilityDescription)
        .onHover { hovered in
            for id in presentation.dismissalIDs { queue?.setHovered(hovered, id: id) }
        }
        .id(showsDismissButton ? presentation.notice.id : nil)
    }

    private var openableAppBundleID: String? {
        guard presentation.notice.style == .message,
              onOpenNoticeApp != nil,
              let bundleID = presentation.notice.appBundleIdentifier,
              !bundleID.isEmpty
        else { return nil }
        return bundleID
    }

    private func statusRow(size: CGSize, includesDismissButton: Bool) -> some View {
        let thickness = edge.isVertical ? size.width : size.height
        let iconSize = max(0, thickness - 8)
        let countdownName = presentation.priority == .focusCountdown ? presentation.notice.metadata?["timerName"] ?? "" : ""
        let textBudget = max(0, (edge.isVertical ? size.height : size.width)
            - iconSize - (presentation.showsWaveform ? iconSize + 6 : 0) - 6
            - CompactPillStatusPresentation.trailingInset - leadingInset
            - (includesDismissButton ? CompactPillStatusPresentation.dismissButtonLength + 6 : 0)
            - (presentation.priority == .focusCountdown
                ? CompactPillStatusPresentation.pomodoroControlsLength + 6 : 0))
        let identityLength = min(textBudget, presentation.mediaIdentityLength(
            thickness: thickness, edge: edge, text: text, item: item
        ))
        let textLength = max(0, textBudget - identityLength - (identityLength > 0 && !text.isEmpty ? 6 : 0))
        let layout = edge.isVertical
            ? AnyLayout(VStackLayout(spacing: 6))
            : AnyLayout(HStackLayout(spacing: 6))
        let mainTarget = layout {
            if presentation.priority == .updateAvailable {
                ForEach([NoticeSide.left, .right], id: \.self) { side in
                    CompactUpdateWing(notice: presentation.notice, side: side, height: thickness,
                                      usesTransparentBackground: true)
                        .frame(width: edge.isVertical ? thickness : iconSize,
                               height: edge.isVertical ? iconSize : thickness)
                }
            } else {
                statusIcon(size: iconSize)
                    .frame(width: edge.isVertical ? thickness : iconSize,
                           height: edge.isVertical ? iconSize : thickness)
            }
            if let item, identityLength > 0 {
                mediaIdentity(item, length: identityLength, thickness: thickness)
                    .frame(width: edge.isVertical ? thickness : identityLength,
                           height: edge.isVertical ? identityLength : thickness)
            }
            if presentation.showsWaveform, identityLength > 0 {
                waveform(size: iconSize, thickness: thickness)
            }
            if !text.isEmpty {
                Group {
                    if presentation.priority == .focusCountdown {
                        CompactCountdownText(name: countdownName, clock: text, edge: edge,
                                             length: textLength, thickness: thickness)
                            .frame(width: edge.isVertical ? thickness : textLength,
                                   height: edge.isVertical ? textLength : thickness)
                    } else if edge.isVertical {
                        VerticalStatusText(text: text, availableWidth: thickness, availableHeight: textLength,
                                           scrollProgress: lyricScrollProgress, scrollsAutomatically: showsDismissButton)
                            .frame(width: thickness, height: textLength, alignment: .top)
                    } else {
                        MarqueeText(text, font: .system(size: 11, weight: .medium),
                                    textColor: .white, pointsPerSecond: TransientNoticeMetrics.pointsPerSecond,
                                    repeats: false, scrollProgress: lyricScrollProgress)
                            .frame(width: textLength, height: thickness, alignment: .leading)
                    }
                }
                .background {
                    if showsDismissButton && openableAppBundleID == nil && !presentation.notice.id.hasPrefix(IMNotificationService.noticeIDPrefix) {
                        CompactIslandControlRegion()
                    }
                }
            }
        }
        return layout {
            if let bundleID = openableAppBundleID, let onOpenNoticeApp {
                Button {
                    onOpenNoticeApp(bundleID)
                    for id in presentation.dismissalIDs { queue?.dismiss(id: id) }
                } label: {
                    mainTarget.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .background { CompactIslandControlRegion() }
                .accessibilityIdentifier("notice.open-app")
                .accessibilityLabel(AppLocalization.text("打开 %@", presentation.notice.appName ?? presentation.notice.title))
                .help(AppLocalization.text("打开 %@", presentation.notice.appName ?? presentation.notice.title))
            } else if presentation.notice.id.hasPrefix(IMNotificationService.noticeIDPrefix) {
                Button {
                    for id in presentation.dismissalIDs { queue?.remove(id: id) }
                    onOpenIMNotifications()
                } label: {
                    mainTarget.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .background { CompactIslandControlRegion() }
                .accessibilityIdentifier("notice.open-im")
                .accessibilityLabel(AppLocalization.text("打开 %@", AppLocalization.text(IMNotificationsPlugin.titleKey)))
            } else {
                mainTarget
            }
            if presentation.showsWaveform, identityLength == 0 {
                waveform(size: iconSize, thickness: thickness)
            }
            if includesDismissButton { dismissButton }
            if presentation.priority == .focusCountdown {
                CompactPomodoroControls(edge: edge, notice: presentation.notice)
                    .frame(width: edge.isVertical ? thickness : CompactPillStatusPresentation.pomodoroControlsLength,
                           height: edge.isVertical ? CompactPillStatusPresentation.pomodoroControlsLength : thickness)
            }
        }
        .padding(edge.isVertical ? .top : .leading, leadingInset)
        .padding(edge.isVertical ? .bottom : .trailing, CompactPillStatusPresentation.trailingInset)
        .frame(width: size.width, height: size.height)
        .environment(\.layoutDirection, presentation.priority == .focusCountdown ? .leftToRight : layoutDirection)
    }

    nonisolated static func accessibilityDescription(
        for presentation: CompactPillStatusPresentation,
        item: NowPlayingSnapshot?,
        text: String,
        showsDismissButton: Bool
    ) -> String {
        if presentation.priority == .updateAvailable {
            return AppLocalization.text("%@有可用更新", presentation.notice.title)
        }
        if showsDismissButton { return text }
        let identity = presentation.showsMediaIdentity && item?.hasSyncedLyrics == true
            ? item.map(MediaTextFormatting.titleArtistText) : nil
        let title: String
        if let identity {
            title = identity
        } else if presentation.isMedia {
            let trimmedItemTitle = item?.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let trimmedDetail = presentation.notice.detail?.trimmingCharacters(in: .whitespacesAndNewlines)
            if let trimmedItemTitle, !trimmedItemTitle.isEmpty {
                title = trimmedItemTitle
            } else if let trimmedDetail, !trimmedDetail.isEmpty {
                title = trimmedDetail
            } else {
                title = presentation.notice.title
            }
        } else {
            title = presentation.notice.title
        }
        return [title, text].filter { !$0.isEmpty }.joined(separator: " ")
    }

    private var accessibilityDescription: String {
        Self.accessibilityDescription(
            for: presentation,
            item: item,
            text: text,
            showsDismissButton: showsDismissButton
        )
    }

    @ViewBuilder
    private func mediaIdentity(_ item: NowPlayingSnapshot, length: CGFloat, thickness: CGFloat) -> some View {
        if edge.isVertical {
            let artist = item.artist.trimmingCharacters(in: .whitespacesAndNewlines)
            let width = artist.isEmpty ? thickness : thickness / 2
            HStack(spacing: 0) {
                VerticalStatusText(text: item.title, availableWidth: width,
                                   availableHeight: length, scrollsAutomatically: true)
                    .frame(width: width, height: length, alignment: .top)
                if !artist.isEmpty {
                    VerticalStatusText(text: artist, availableWidth: width,
                                       availableHeight: length, scrollsAutomatically: true)
                        .frame(width: width, height: length, alignment: .top)
                        .opacity(0.62)
                }
            }
        } else {
            CompactMediaIdentityText(item: item)
        }
    }

    private func waveform(size: CGFloat, thickness: CGFloat) -> some View {
        MediaWaveformView(artworkData: item?.artworkData ?? presentation.notice.artworkData,
                          width: size, height: min(18, size), isActive: item?.isPlaying ?? true)
            .frame(width: edge.isVertical ? thickness : size,
                   height: edge.isVertical ? size : thickness)
    }

    @ViewBuilder
    private func statusIcon(size: CGFloat) -> some View {
        if presentation.isMedia {
            CompactMediaArtwork(
                artworkData: item?.artworkData ?? presentation.notice.artworkData,
                sourceIconData: item?.sourceIconData, size: size,
                visualizationStyle: visualizationStyle,
                isActive: item?.isPlaying ?? true
            )
        } else if presentation.priority == .aiActivity {
            AIMascotStack(notices: presentation.aiNotices.isEmpty ? [presentation.notice] : presentation.aiNotices,
                          size: size, edge: edge)
        } else if presentation.notice.style == .headphone {
            HeadphoneGlyph(
                productID: presentation.notice.headphoneProductID,
                isPresented: !reduceMotion,
                isSingleUnit: presentation.notice.symbolName == "headphones",
                reduceMotion: reduceMotion
            )
            .frame(width: size, height: size)
        } else if presentation.notice.style == .message {
            MessageAppIcon(
                bundleIdentifier: presentation.notice.appBundleIdentifier,
                size: size,
                fallbackSymbolName: presentation.notice.symbolName ?? "message.fill"
            )
        } else if let image = MediaArtworkImageCache.image(from: presentation.notice.artworkData) {
            Image(nsImage: image).resizable().scaledToFit().frame(width: size, height: size)
        } else {
            CompactNoticeSymbol(notice: presentation.notice, fallback: defaultSymbol)
                .foregroundStyle(noticeColor)
                .font(.system(size: size * 0.64, weight: .semibold))
                .frame(width: size, height: size)
        }
    }

    private var noticeColor: Color {
        guard showsDismissButton else { return .white }
        return switch presentation.notice.kind {
        case .info: .zislaInfo
        case .success: .green
        case .warning: .orange
        case .error: .red
        }
    }

    private var defaultSymbol: String {
        if showsDismissButton {
            return switch presentation.notice.kind {
            case .info: "info.circle.fill"
            case .success: "checkmark.circle.fill"
            case .warning: "exclamationmark.triangle.fill"
            case .error: "xmark.octagon.fill"
            }
        }
        return switch presentation.priority {
        case .aiActivity: "sparkles"
        case .browserDownload, .videoDownload: "arrow.down.circle.fill"
        case .focusCountdown: "clock"
        case .meeting: "video.fill"
        case .focusMode: "moon.fill"
        case .mail: "envelope.fill"
        case .updateAvailable: "arrow.down.app.fill"
        case .toolboxReminder: "display"
        default: "waveform"
        }
    }
}
