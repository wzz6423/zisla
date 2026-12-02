import AppKit
@preconcurrency import AVFoundation
import QuartzCore
import ZislaCore
import ZislaKit
import SwiftUI

@MainActor
final class SideNoticeDisplayState: ObservableObject {
    @Published var noticesEnabled = true
    @Published var islandLayoutStyle: IslandLayoutStyle?
    @Published var islandEdge: IslandEdge = .top
    @Published var placementMode: IslandPlacementMode = .camera
    @Published var compactWingsEnabled = true
    @Published var compactWingHeight: CGFloat = 34
    @Published var reserveCompactWing = false
    @Published var compactStatusHidden = false
    @Published var aiAttentionBadge: CompactAIAttentionBadge?
    @Published var isIdleNotch = false
    var compactStatusIDs: Set<String> = []
    /// Physical notch width; the detailed music layout must leave a gap here in the center. 0 on simulated-island devices.
    @Published var compactBarCenterInset: CGFloat = 0
    /// Voice-processing status is scoped to the display where the recording happened; every
    /// other display hides it so the collapsed pill (and the pet slot) stays in its normal place.
    @Published var hidesVoiceProcessingIndicator = false
    @Published var statusIcons: [IslandStatusIcon] = []
    @Published var systemMonitorAvailable = false
    @Published var compactLayout: CompactStatusBarLayout?

    func update<Value: Equatable>(_ keyPath: ReferenceWritableKeyPath<SideNoticeDisplayState, Value>, to value: Value) {
        if self[keyPath: keyPath] != value { self[keyPath: keyPath] = value }
    }
}

struct CompactStatusBarLayout: Equatable {
    let frame: CGRect
    let panelFrame: CGRect
    let animation: Animation?
}

struct CompactStatusBarSurface<Content: View>: View, Animatable {
    var frame: CGRect
    let panelFrame: CGRect
    private let content: (CGSize) -> Content

    init(frame: CGRect, panelFrame: CGRect, @ViewBuilder content: @escaping (CGSize) -> Content) {
        self.frame = frame
        self.panelFrame = panelFrame
        self.content = content
    }

    nonisolated var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get { .init(.init(frame.origin.x, frame.origin.y), .init(frame.width, frame.height)) }
        set {
            frame = CGRect(x: newValue.first.first, y: newValue.first.second,
                           width: newValue.second.first, height: newValue.second.second)
        }
    }

    var body: some View {
        // Screen coordinates keep the animation continuous when its window grows or tightens.
        content(frame.size)
            .position(x: frame.midX - panelFrame.minX, y: panelFrame.maxY - frame.midY)
            .animation(nil, value: panelFrame)
    }
}

private enum CompactStatusMetrics {
    static let wingWidth: CGFloat = 40
    static let horizontalContentInset: CGFloat = 5

    static func statusCountWingWidth(for count: Int) -> CGFloat {
        SideNoticeLayoutEngine.compactStatusWingWidth(forCount: count)
    }
}

private struct CompactNotchBackground: View {
    var style: IslandNotchBackground
    let cornerRadius: CGFloat?

    @ViewBuilder
    var body: some View {
        switch style {
        case .black:
            Color.black
        case .frosted:
            VisualEffectBackground(alphaValue: 0.92, material: .popover)
        case .liquidGlass:
            IslandCollapsedMaterial(style: .liquidGlass, cornerRadius: cornerRadius)
        }
    }
}

struct SideNoticeRootView: View {
    @ObservedObject var queue: SideNoticeQueue
    @ObservedObject var displayState: SideNoticeDisplayState
    var side: NoticeSide

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let presentation = SideNoticeLayoutEngine().presentation(
            for: notices,
            compactWingsEnabled: displayState.compactWingsEnabled,
            compactWingHeight: displayState.compactWingHeight,
            reserveCompactWing: displayState.reserveCompactWing
        )
        let activeAINotices = displayState.compactWingsEnabled ? compactAINotices : []

        VStack(alignment: side == .left ? .trailing : .leading, spacing: 6) {
            if let voiceProcessingNotice = presentation.activeVoiceProcessingNotice {
                CompactVoiceProcessingWing(
                    notice: voiceProcessingNotice,
                    side: side,
                    height: presentation.compactWingHeight
                )
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.82)))
            } else if let mediaNotice = presentation.activeMediaNotice {
                CompactMediaWing(
                    notice: mediaNotice,
                    side: side,
                    height: presentation.compactWingHeight
                )
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.82)))
            } else if let backgroundSoundNotice = presentation.activeBackgroundSoundNotice {
                CompactBackgroundSoundWing(
                    notice: backgroundSoundNotice,
                    side: side,
                    height: presentation.compactWingHeight
                )
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.82)))
            } else if let focusCountdownNotice = presentation.activeFocusCountdownNotice {
                CompactFocusCountdownWing(
                    notice: focusCountdownNotice,
                    side: side,
                    height: presentation.compactWingHeight
                )
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.82)))
            } else if let focusModeNotice = presentation.activeFocusModeNotice {
                CompactFocusModeWing(
                    notice: focusModeNotice,
                    side: side,
                    height: presentation.compactWingHeight
                )
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.82)))
            } else if let transientNotice = presentation.activeTransientNotice {
                CompactTransientWing(
                    notice: transientNotice,
                    side: side,
                    height: presentation.compactWingHeight
                )
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.82)))
            } else if let toolboxNotice = presentation.activeToolboxNotice {
                CompactToolboxWing(
                    notice: toolboxNotice,
                    side: side,
                    height: presentation.compactWingHeight
                )
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.82)))
            } else if !activeAINotices.isEmpty {
                CompactAIWing(
                    notices: activeAINotices,
                    count: activeAINotices.count,
                    side: side,
                    height: presentation.compactWingHeight,
                    role: side == .left ? .identity : .status
                )
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.82)))
            } else if presentation.compactPlaceholder {
                CompactPlaceholderWing(
                    side: side,
                    height: presentation.compactWingHeight
                )
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.82)))
            }

            ForEach(presentation.ordinaryNotices) { notice in
                NoticeRow(notice: notice, side: side) {
                    queue.remove(id: notice.id)
                }
                .onHover { queue.setHovered($0, id: notice.id) }
                .transition(
                    reduceMotion
                        ? .opacity
                        : .move(edge: side == .left ? .leading : .trailing)
                        .combined(with: .opacity)
                )
            }
        }
        .frame(
            width: presentation.panelSize.width,
            height: presentation.panelSize.height,
            alignment: side == .left ? .topTrailing : .topLeading
        )
        .environment(\.colorScheme, .dark)
        .animation(reduceMotion ? nil : .snappy(duration: 0.22), value: presentation)
    }

    private var notices: [IslandNotice] {
        let own = side == .left ? queue.left : queue.right
        return displayState.hidesVoiceProcessingIndicator
            ? own.filter { !$0.id.hasPrefix("voice-processing-") }
            : own
    }

    private var compactMediaNotice: IslandNotice? {
        let own = side == .left ? queue.left : queue.right
        let opposite = side == .left ? queue.right : queue.left
        return (own + opposite).first { $0.id.hasPrefix("media-active-") }
    }

    private var compactAINotices: [IslandNotice] {
        (queue.left + queue.right)
            .filter { $0.id.hasPrefix("ai-active-") }
            .sorted { $0.createdAt > $1.createdAt }
    }
}

struct CompactStatusBarView: View {
    @ObservedObject var queue: SideNoticeQueue
    @ObservedObject var displayState: SideNoticeDisplayState
    @ObservedObject var media: NowPlayingService
    @ObservedObject var browserDownloads: BrowserDownloadMonitor
    @ObservedObject var settingsStore: FeatureSettingsStore
    @ObservedObject var resultSweep: AIResultSweepController
    var pomodoro: PomodoroService
    var onStatusHidden: () -> Void
    var onCompactLengthChanged: (CGFloat) -> Void = { _ in }
    var onJoinMeeting: (String) -> Void = { _ in }
    var onOpenAIAttention: () -> Void = {}

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection

    private var height: CGFloat { displayState.compactWingHeight }
    private var isSweeping: Bool { displayState.noticesEnabled && resultSweep.current != nil }

    private var settings: FeatureSettings {
        var settings = settingsStore.settings
        if let style = displayState.islandLayoutStyle {
            settings.islandLayoutStyle = style
            settings.islandPlacement.mode = displayState.placementMode
            settings.islandPlacement.edge = displayState.islandEdge
        }
        return settings
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: reduceMotion ? 1 : 1.0 / 30.0,
                                paused: pausesCompactTimeline)) { context in
            statusBarContent(at: context.date, animatesLogo: true)
        }
    }

    var pausesCompactTimeline: Bool {
        displayState.compactStatusHidden || (!isPlaybackProgressActive && !showsCustomLyrics)
    }

    @ViewBuilder
    func statusBarContent(at date: Date, animatesLogo: Bool = false) -> some View {
        GeometryReader { geometry in
            let layout = displayState.compactLayout ?? CompactStatusBarLayout(
                frame: CGRect(origin: .zero, size: geometry.size),
                panelFrame: CGRect(origin: .zero, size: geometry.size), animation: nil
            )
            CompactStatusBarSurface(frame: layout.frame, panelFrame: layout.panelFrame) { size in
                if displayState.isIdleNotch, displayState.aiAttentionBadge == nil {
                    CompactIslandShape(layoutStyle: settings.islandLayoutStyle)
                        .fill(.black)
                        .frame(width: size.width, height: size.height)
                        .ignoresSafeArea(edges: .top)
                } else {
                    compactSurfaceContent(size: size, at: date, animatesLogo: animatesLogo)
                        .environmentObject(pomodoro)
                        .environment(\.layoutDirection, layoutDirection)
                }
            }
            .animation(reduceMotion ? nil : layout.animation, value: layout.frame)
            .environment(\.layoutDirection, .leftToRight)
        }
    }

    private func compactSurfaceContent(size: CGSize, at date: Date, animatesLogo: Bool) -> some View {
        let information = compactInformation(at: date)
        let progressPriority = compactProgressPriority(for: information)
        let pillCornerRadius: CGFloat? = information.map { $0.rowCount > 1 } == true
            ? VoiceRecordingIslandGeometry.bottomCornerRadius : nil
        let shape = CompactIslandShape(layoutStyle: settings.islandLayoutStyle,
                                       pillCornerRadius: pillCornerRadius)
        return Group {
            if let badge = displayState.aiAttentionBadge {
                let regions = badge.divide(CGRect(origin: .zero, size: size), flipped: true)
                ZStack {
                    if !displayState.isIdleNotch {
                        compactRegularContent(information: information, progressPriority: progressPriority,
                                              size: regions.status.size, at: date,
                                              animatesLogo: animatesLogo, pillCornerRadius: pillCornerRadius)
                            .position(x: regions.status.midX, y: regions.status.midY)
                    }
                    CompactAIAttentionButton(badge: badge, action: onOpenAIAttention)
                        .frame(width: regions.badge.width, height: regions.badge.height)
                        .position(x: regions.badge.midX, y: regions.badge.midY)
                }
                .frame(width: size.width, height: size.height)
            } else {
                compactRegularContent(information: information, progressPriority: progressPriority, size: size,
                                      at: date, animatesLogo: animatesLogo, pillCornerRadius: pillCornerRadius)
            }
        }
        .background(compactStatusBackground(cornerRadius: pillCornerRadius))
        .clipShape(shape)
        .contentShape(shape)
        // SwiftUI's top safe area would push the bar away from the physical notch.
        .ignoresSafeArea(edges: .top)
        .environment(\.colorScheme, .dark)
        .environment(\.mediaVisualizationStyle, settingsStore.settings.mediaVisualizationStyle)
        .simultaneousGesture(
            DragGesture(minimumDistance: CompactStatusBarSwipeRecognizer.minimumDistance)
                .onEnded { gesture in
                    let vertical = displayState.islandEdge.isVertical
                    guard CompactStatusBarSwipeRecognizer.hidesStatusContent(
                        startLocation: vertical ? CGPoint(x: gesture.startLocation.y, y: gesture.startLocation.x) : gesture.startLocation,
                        translation: vertical ? CGSize(width: gesture.translation.height, height: gesture.translation.width) : gesture.translation,
                        containerWidth: vertical ? size.height : size.width
                    ) else { return }
                    displayState.compactStatusHidden = true
                    onStatusHidden()
                }
        )
    }

    private func compactRegularContent(
        information: FloatingIslandInformationLayout?, progressPriority: CompactStatusPriority?, size: CGSize,
        at date: Date, animatesLogo: Bool, pillCornerRadius: CGFloat?
    ) -> some View {
        ZStack {
            if let information {
                FloatingIslandInformationView(layout: information,
                                              visualizationStyle: settingsStore.settings.mediaVisualizationStyle, item: media.snapshot, date: date,
                                              animatesLogo: animatesLogo, onJoinMeeting: onJoinMeeting)
                    .onChange(of: information.size, initial: true) { _, size in
                        onCompactLengthChanged(displayState.islandEdge.isVertical ? size.height : size.width)
                    }
            } else if !displayState.statusIcons.isEmpty {
                IslandStatusIconStrip(icons: displayState.statusIcons, edge: displayState.islandEdge,
                                      date: date, animatesLogo: animatesLogo)
            } else if usesCustomPill, displayState.compactStatusHidden, !isSweeping,
                      settingsStore.settings.islandAppIconEnabled {
                IslandParticleLogo(side: min(18, height), time: animatesLogo ? nil : date.timeIntervalSinceReferenceDate)
            } else if !displayState.compactStatusHidden || isSweeping {
                if usesCustomPill {
                    customStatusContent(at: date, animatesLogo: animatesLogo)

                } else {
                    compactStatusContent
                        .padding(.horizontal, settings.islandLayoutStyle == .pill
                            && !(selectedCompactStatusPriority == .transient
                                && (transientNotice?.style == .headphone
                                    || transientNotice.map(AIAccountBalance.isLowBalanceNotice) == true)) ? 10 : 0)
                        .background {
                            if selectedCompactStatusPriority == .focusCountdown {
                                HStack(spacing: 0) {
                                    CompactPomodoroControlRegion()
                                    Color.clear.frame(width: displayState.compactBarCenterInset)
                                    CompactPomodoroControlRegion()
                                }
                            }
                        }
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .overlay {
            if displayState.noticesEnabled {
                AIResultSweepOverlay(controller: resultSweep, edge: displayState.islandEdge)
            }
        }
        .overlay {
            if displayState.statusIcons.isEmpty || information != nil,
               settingsStore.settings.collapsedProgressGlowEnabled,
               let progress = compactProgress(at: date, priority: progressPriority) {
                CollapsedProgressGlow(
                    progress: progress,
                    tint: compactProgressTint(for: progressPriority),
                    layoutStyle: settings.islandLayoutStyle,
                    pillCornerRadius: pillCornerRadius,
                    usesBottomTrack: true,
                    animatesProgress: progressPriority != .media
                )
            }
        }
    }

    private var isPlaybackProgressActive: Bool {
        let information = compactInformation(at: .now)
        guard settingsStore.settings.collapsedProgressGlowEnabled,
              compactProgressPriority(for: information) == .media,
              mediaNotice != nil,
              let snapshot = media.snapshot else {
            return false
        }
        return CollapsedProgress.playbackFraction(for: snapshot, at: .now) != nil
    }

    private func compactInformation(at date: Date) -> FloatingIslandInformationLayout? {
        guard !isSweeping else { return nil }
        return FloatingIslandInformationLayout(
            notices: displayState.compactStatusHidden ? [] : presentationNotices,
            icons: displayState.statusIcons, settings: settings, item: media.snapshot, at: date
        )
    }

    private func compactProgressPriority(for information: FloatingIslandInformationLayout?) -> CompactStatusPriority? {
        guard let information else { return selectedCompactStatusPriority }
        if information.secondary?.presentation.isMedia == true
            || information.primary.contains(where: { $0.presentation.isMedia }) {
            return .media
        }
        return selectedCompactStatusPriority
    }

    private func compactProgress(at date: Date, priority: CompactStatusPriority?) -> Double? {
        guard settingsStore.settings.collapsedProgressGlowEnabled else { return nil }
        if let recordingOperationNotice { return recordingOperationNotice.progress }
        switch priority {
        case .media:
            guard mediaNotice != nil, let snapshot = media.snapshot else { return nil }
            return CollapsedProgress.playbackFraction(for: snapshot, at: date)
        case .browserDownload:
            return browserDownloadNotice?.progress
        case .videoDownload:
            return videoDownloadNotice?.progress
        case .focusCountdown:
            return displayState.compactStatusHidden ? nil : focusCountdownNotice?.progress
        default:
            return nil
        }
    }

    private func compactProgressTint(for priority: CompactStatusPriority?) -> Color {
        if recordingOperationNotice != nil { return .green }
        if priority == .focusCountdown { return .zislaWarning }
        guard priority == .media else { return .green }
        let artworkData = detailedMediaItem?.artworkData ?? mediaNotice?.artworkData
        return MediaWaveformView.tintColor(for: artworkData)
    }

    private var usesCustomPill: Bool {
        settings.islandLayoutStyle == .pill && displayState.placementMode == .custom
    }

    private var showsCustomLyrics: Bool {
        usesCustomPill && (selectedCompactStatusPriority == .media
            || (settingsStore.settings.islandShowMoreInformation && mediaNotice != nil))
            && settingsStore.settings.mediaCompactStyle == .detailed
            && settingsStore.settings.mediaShowLyricsAndInfo
            && media.snapshot?.isPlaying == true
    }

    @ViewBuilder
    private func customStatusContent(at date: Date, animatesLogo: Bool) -> some View {
        let sizing = SideNoticeLayoutEngine().compactBarSizing(
            for: presentationNotices,
            settings: settings,
            browserDownloadCount: settingsStore.settings.showsBrowserDownloadProgress
                ? browserDownloads.snapshots.count : 0
        )
        if let notice = recordingOperationNotice {
            let layout = displayState.islandEdge.isVertical
                ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 6))
            layout {
                CompactScreenRecordingOperationWing(notice: notice, side: .left, height: height,
                                                    usesTransparentBackground: true, usesCustomPillSlot: true)
                CompactScreenRecordingOperationWing(notice: notice, side: .right, height: height,
                                                    usesTransparentBackground: true, usesCustomPillSlot: true)
            }
            .padding(displayState.islandEdge.isVertical ? .vertical : .horizontal,
                     CompactPillStatusPresentation.trailingInset)
        } else if let presentation = sizing?.customPillPresentation {
            let thickness = !isSweeping ? height
                : max(CGFloat(settingsStore.settings.islandPillHeight), CompactPillStatusPresentation.minimumThickness)
            let text = CompactPillStatusContent.displayText(
                for: presentation, settings: settings, item: media.snapshot, at: date
            )
            let length = presentation.length(
                thickness: thickness, edge: displayState.islandEdge, text: text, item: media.snapshot
            )
            CompactPillStatusContent(
                presentation: presentation, text: text, edge: displayState.islandEdge,
                visualizationStyle: settingsStore.settings.mediaVisualizationStyle,
                item: presentation.isMedia ? media.snapshot : nil, date: date,
                onJoinMeeting: onJoinMeeting
            )
            .frame(width: displayState.islandEdge.isVertical ? thickness : nil,
                   height: displayState.islandEdge.isVertical ? nil : thickness)
            .onChange(of: length, initial: true) { _, value in onCompactLengthChanged(value) }
        } else if !isSweeping, settingsStore.settings.islandAppIconEnabled {
            IslandParticleLogo(side: min(18, height), time: animatesLogo ? nil : date.timeIntervalSinceReferenceDate)
        }
    }

    @ViewBuilder
    private func compactStatusBackground(cornerRadius: CGFloat?) -> some View {
        if reduceTransparency {
            Color.black
        } else {
            CompactNotchBackground(style: settingsStore.settings.islandNotchBackground, cornerRadius: cornerRadius)
        }
    }

    private var compactWingsUseTransparentBackground: Bool {
        settingsStore.settings.islandNotchBackground != .black && !reduceTransparency
    }

    private var presentationNotices: [IslandNotice] {
        guard displayState.noticesEnabled else { return [] }
        let notices = resultSweep.presentationNotices(from: queue.left + queue.right).filter {
            $0.id != AIAccountBalanceNoticeController.pinnedID || settings.supportsStatusIconsInIsland
        }
        return displayState.hidesVoiceProcessingIndicator
            ? notices.filter { !$0.id.hasPrefix("voice-processing-") } : notices
    }

    private var mediaNotice: IslandNotice? {
        presentationNotices.first { $0.id.hasPrefix("media-active-") }
    }

    private var backgroundSoundNotice: IslandNotice? {
        presentationNotices.first { $0.id.hasPrefix("background-sound-") }
    }

    private var transientNotice: IslandNotice? {
        presentationNotices
            .filter(SideNoticeLayoutEngine.isTransientCompactNotice)
            .max { $0.createdAt < $1.createdAt }
    }

    /// Detailed mode needs a live snapshot (lyrics advance with playback); the notice strip only carries a static cover and title.
    private var detailedMediaItem: NowPlayingSnapshot? {
        guard settingsStore.settings.mediaCompactStyle == .detailed,
              mediaNotice != nil,
              let snapshot = media.snapshot,
              snapshot.isPlaying
        else { return nil }
        return snapshot
    }

    private var toolboxNotice: IslandNotice? {
        presentationNotices.first { $0.id.hasPrefix("toolbox-reminder-") }
    }

    private var browserDownloadNotice: IslandNotice? {
        presentationNotices.first { $0.id.hasPrefix("browser-download-") }
    }

    private var videoDownloadNotice: IslandNotice? {
        presentationNotices.first { $0.id.hasPrefix("video-download-") }
    }

    var recordingOperationNotice: IslandNotice? {
        SideNoticeLayoutEngine.screenRecordingOperationNotice(for: presentationNotices,
                                                              settings: settings)
    }

    private var focusCountdownNotice: IslandNotice? {
        SideNoticeLayoutEngine.orderedFocusCountdownNotices(for: presentationNotices).first
    }

    private var meetingNotice: IslandNotice? {
        presentationNotices.first { $0.id.hasPrefix(MeetingCountdown.noticePrefix) }
    }

    private var focusModeNotice: IslandNotice? {
        presentationNotices.first { $0.id.hasPrefix("focus-mode-") }
    }

    private var mailNotices: [IslandNotice] {
        presentationNotices
            .filter { $0.id.hasPrefix("mail-notification-") }
    }

    private var mailLeftNotice: IslandNotice? {
        mailNotices.first { $0.side == .left }
    }

    private var mailRightNotice: IslandNotice? {
        mailNotices.first { $0.side == .right }
    }

    var activeAINotices: [IslandNotice] {
        presentationNotices
            .filter { $0.id.hasPrefix("ai-active-") }
            .sorted { $0.createdAt > $1.createdAt }
    }

    private var voiceProcessingNotice: IslandNotice? {
        guard !displayState.hidesVoiceProcessingIndicator else { return nil }
        return presentationNotices.first { $0.id.hasPrefix("voice-processing-") }
    }

    private var updateNotice: IslandNotice? {
        presentationNotices.first { $0.id.hasPrefix("update-available-") }
    }

    var selectedCompactStatusPriority: CompactStatusPriority? {
        SideNoticeLayoutEngine.selectedCompactStatusPriority(
            for: presentationNotices,
            settings: settings,
            systemMonitorAvailable: displayState.systemMonitorAvailable
        )
    }

    @ViewBuilder
    private var compactStatusContent: some View {
        // Voice processing is a short, user-initiated status; it takes precedence over the configured priority list.
        if let voiceProcessingNotice {
            HStack(spacing: 0) {
                CompactVoiceProcessingWing(
                    notice: voiceProcessingNotice,
                    side: .left,
                    height: height,
                    usesTransparentBackground: compactWingsUseTransparentBackground
                )
                Spacer(minLength: 0)
                CompactVoiceProcessingWing(
                    notice: voiceProcessingNotice,
                    side: .right,
                    height: height,
                    usesTransparentBackground: compactWingsUseTransparentBackground
                )
            }
        } else if let recordingOperationNotice {
            HStack(spacing: 0) {
                CompactScreenRecordingOperationWing(notice: recordingOperationNotice, side: .left,
                                                    height: height, usesTransparentBackground: compactWingsUseTransparentBackground)
                Spacer(minLength: 0)
                CompactScreenRecordingOperationWing(notice: recordingOperationNotice, side: .right,
                                                    height: height, usesTransparentBackground: compactWingsUseTransparentBackground)
            }
        } else {
            configuredCompactStatusContent
        }
    }

    @ViewBuilder
    private var configuredCompactStatusContent: some View {
        switch selectedCompactStatusPriority {
        case .transient:
            if let transientNotice {
                if LowBatteryNoticeController.isLowBatteryNotice(transientNotice) {
                    CompactLowBatteryBar(
                        notice: transientNotice,
                        height: height,
                        centerInset: displayState.compactBarCenterInset
                    )
                } else if AIAccountBalance.isLowBalanceNotice(transientNotice) {
                    CompactAIAccountBalanceBar(notice: transientNotice, height: height,
                                               centerInset: displayState.compactBarCenterInset, edge: displayState.islandEdge)
                } else if transientNotice.style == .headphone {
                    CompactHeadphoneConnectionBar(
                        notice: transientNotice,
                        height: height,
                        centerInset: displayState.compactBarCenterInset
                    )
                } else {
                    CompactFocusTransitionBar(notice: transientNotice, height: height)
                }
            }
        case .updateAvailable:
            if let updateNotice {
                HStack(spacing: 0) {
                    CompactUpdateWing(
                        notice: updateNotice,
                        side: .left,
                        height: height,
                        usesTransparentBackground: compactWingsUseTransparentBackground
                    )
                    Spacer(minLength: 0)
                    CompactUpdateWing(
                        notice: updateNotice,
                        side: .right,
                        height: height,
                        usesTransparentBackground: compactWingsUseTransparentBackground
                    )
                }
            }
        case .mail:
            if let resolvedLeftNotice = mailLeftNotice ?? mailRightNotice {
                let resolvedRightNotice = mailRightNotice ?? resolvedLeftNotice
                if settingsStore.settings.mailCompactStyle == .detailed {
                    DetailedMailBar(
                        leftNotice: resolvedLeftNotice,
                        rightNotice: resolvedRightNotice,
                        height: height,
                        centerInset: displayState.compactBarCenterInset
                    )
                } else {
                    HStack(spacing: 0) {
                        CompactMailWing(
                            notice: resolvedLeftNotice,
                            side: .left,
                            height: height,
                            usesTransparentBackground: compactWingsUseTransparentBackground
                        )
                        Spacer(minLength: 0)
                        CompactMailWing(
                            notice: resolvedRightNotice,
                            side: .right,
                            height: height,
                            usesTransparentBackground: compactWingsUseTransparentBackground
                        )
                    }
                }
            }
        case .videoDownload:
            if let videoDownloadNotice {
                HStack(spacing: 0) {
                    CompactVideoDownloadWing(
                        notice: videoDownloadNotice,
                        side: .left,
                        height: height,
                        usesTransparentBackground: compactWingsUseTransparentBackground
                    )
                    Spacer(minLength: 0)
                    CompactVideoDownloadWing(
                        notice: videoDownloadNotice,
                        side: .right,
                        height: height,
                        usesTransparentBackground: compactWingsUseTransparentBackground
                    )
                }
            }
        case .browserDownload:
            if let browserDownloadNotice {
                HStack(spacing: 0) {
                    CompactBrowserDownloadWing(
                        notice: browserDownloadNotice,
                        snapshots: browserDownloads.snapshots,
                        uniqueAgents: browserDownloads.uniqueAgents,
                        side: .left,
                        height: height,
                        usesTransparentBackground: compactWingsUseTransparentBackground
                    )
                    Spacer(minLength: 0)
                    CompactBrowserDownloadWing(
                        notice: browserDownloadNotice,
                        snapshots: browserDownloads.snapshots,
                        uniqueAgents: browserDownloads.uniqueAgents,
                        side: .right,
                        height: height,
                        usesTransparentBackground: compactWingsUseTransparentBackground
                    )
                }
            }
        case .focusCountdown:
            if let focusCountdownNotice {
                CompactFocusCountdownBar(notice: focusCountdownNotice, height: height,
                                         centerInset: displayState.compactBarCenterInset)
            }
        case .meeting:
            if let meetingNotice {
                CompactMeetingCountdownBar(notice: meetingNotice, height: height,
                                           centerWidth: displayState.compactBarCenterInset) {
                    if let id = meetingNotice.metadata?["eventID"] { onJoinMeeting(id) }
                }
            }
        case .toolboxReminder:
            if let toolboxNotice {
                HStack(spacing: 0) {
                    CompactToolboxWing(
                        notice: toolboxNotice,
                        side: .left,
                        height: height,
                        usesTransparentBackground: compactWingsUseTransparentBackground
                    )
                    Spacer(minLength: 0)
                    CompactToolboxWing(
                        notice: toolboxNotice,
                        side: .right,
                        height: height,
                        usesTransparentBackground: compactWingsUseTransparentBackground
                    )
                }
            }
        case .aiActivity:
            if !activeAINotices.isEmpty {
                HStack(spacing: 0) {
                    CompactAIWing(
                        notices: activeAINotices,
                        count: activeAINotices.count,
                        side: .left,
                        height: height,
                        role: .identity,
                        usesTransparentBackground: compactWingsUseTransparentBackground
                    )
                    Spacer(minLength: 0)
                    CompactAIWing(
                        notices: activeAINotices,
                        count: activeAINotices.count,
                        side: .right,
                        height: height,
                        role: .status,
                        usesTransparentBackground: compactWingsUseTransparentBackground
                    )
                }
            }
        case .media:
            if let mediaNotice {
                if let item = detailedMediaItem {
                    DetailedMediaBar(
                        item: item,
                        lyrics: item.lyrics,
                        height: height,
                        centerInset: displayState.compactBarCenterInset
                    )
                } else {
                    HStack(spacing: 0) {
                        CompactMediaWing(
                            notice: mediaNotice,
                            side: .left,
                            height: height,
                            usesTransparentBackground: compactWingsUseTransparentBackground
                        )
                        Spacer(minLength: 0)
                        CompactMediaWing(
                            notice: mediaNotice,
                            side: .right,
                            height: height,
                            usesTransparentBackground: compactWingsUseTransparentBackground
                        )
                    }
                }
            } else if let backgroundSoundNotice {
                HStack(spacing: 0) {
                    CompactBackgroundSoundWing(
                        notice: backgroundSoundNotice,
                        side: .left,
                        height: height,
                        usesTransparentBackground: compactWingsUseTransparentBackground
                    )
                    Spacer(minLength: 0)
                    CompactBackgroundSoundWing(
                        notice: backgroundSoundNotice,
                        side: .right,
                        height: height,
                        usesTransparentBackground: compactWingsUseTransparentBackground
                    )
                }
            }
        case .focusMode:
            if let focusModeNotice {
                HStack(spacing: 0) {
                    CompactFocusModeWing(
                        notice: focusModeNotice,
                        side: .left,
                        height: height,
                        usesTransparentBackground: compactWingsUseTransparentBackground
                    )
                    Spacer(minLength: 0)
                    CompactFocusModeWing(
                        notice: focusModeNotice,
                        side: .right,
                        height: height,
                        usesTransparentBackground: compactWingsUseTransparentBackground
                    )
                }
            }
        case .aiAccountBalance:
            if let notice = presentationNotices.first(where: { $0.id == AIAccountBalanceNoticeController.pinnedID }) {
                CompactAIAccountBalanceBar(notice: notice, height: height, edge: displayState.islandEdge)
            }
        case .systemMonitor, nil:
            EmptyView()
        }
    }
}

private struct NoticeRow: View {
    var notice: IslandNotice
    var side: NoticeSide
    var onDismiss: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isMessage: Bool { notice.style == .message }
    private var isStatus: Bool { notice.style == .status }
    private var isHeadphone: Bool { notice.style == .headphone }

    var body: some View {
        Group {
            if isMessage {
                messageBody
            } else if isStatus {
                statusBody
            } else if isHeadphone {
                HeadphoneConnectionNotice(notice: notice, onDismiss: onDismiss)
            } else {
                standardBody
            }
        }
        .padding(.horizontal, 11)
        .frame(width: 252, height: 54)
        .background(.regularMaterial, in: NoticeWingShape(side: side))
        .overlay {
            NoticeWingShape(side: side)
                .strokeBorder(color.opacity(0.3), lineWidth: 1)
        }
        .contentShape(NoticeWingShape(side: side))
    }

    @ViewBuilder
    private var statusBody: some View {
        if notice.side == .left {
            HStack(spacing: 9) {
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(color)
                    .frame(width: 24)

                Text(notice.title)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .minimumScaleFactor(0.86)
                    .layoutPriority(1)

                Spacer(minLength: 2)
                dismissButton
            }
        } else {
            HStack(spacing: 8) {
                Text(notice.title)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(.green)
                    .monospaced()

                Spacer(minLength: 2)
                dismissButton
            }
        }
    }

    private var standardBody: some View {
        HStack(spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 2) {
                Text(notice.title)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .minimumScaleFactor(0.86)

                if let detail = notice.detail, !detail.isEmpty {
                    Text(detail)
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .truncationMode(.tail)
                }
            }
            .layoutPriority(1)

            Spacer(minLength: 2)

            dismissButton
        }
    }

    @ViewBuilder
    private var messageBody: some View {
        if notice.side == .left {
            HStack(spacing: 9) {
                MessageAppIcon(bundleIdentifier: notice.appBundleIdentifier)
                    .frame(width: 28, height: 28)

                VStack(alignment: .leading, spacing: 2) {
                    Text(notice.title)
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .minimumScaleFactor(0.86)

                    if let appName = notice.appName ?? notice.detail, !appName.isEmpty {
                        Text(appName)
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                            .fitsSingleLine()
                            .truncationMode(.tail)
                    }
                }
                .layoutPriority(1)

                Spacer(minLength: 2)
                dismissButton
            }
        } else {
            HStack(spacing: 8) {
                MessageScrollingText(
                    text: notice.title,
                    reduceMotion: reduceMotion
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                .clipped()

                dismissButton
            }
        }
    }

    private var dismissButton: some View {
        Button(action: onDismiss) {
            Image(systemName: "xmark")
                .font(.system(size: 9, weight: .bold))
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .help(AppLocalization.text("关闭"))
    }

    private var symbol: String {
        if let symbolName = notice.symbolName, !symbolName.isEmpty { return symbolName }
        return switch notice.kind {
        case .info: "info.circle.fill"
        case .success: "checkmark.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .error: "xmark.octagon.fill"
        }
    }

    private var color: Color {
        if isMessage { return .blue }
        if isStatus { return notice.side == .right ? .green : .indigo }
        return switch notice.kind {
        case .info: .cyan
        case .success: .green
        case .warning: .orange
        case .error: .red
        }
    }
}

private struct HeadphoneConnectionNotice: View {
    var notice: IslandNotice
    var onDismiss: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale
    @State private var isPresented = false

    var body: some View {
        HStack(spacing: 9) {
            HeadphoneGlyph(
                productID: notice.headphoneProductID,
                isPresented: isPresented,
                isSingleUnit: isSingleUnit,
                reduceMotion: reduceMotion
            )
            .frame(width: 42, height: 34)

            VStack(alignment: .leading, spacing: 2) {
                Text(notice.title)
                    .font(.system(size: 11, weight: .semibold))
                    .fitsSingleLine()
                    .truncationMode(.tail)
                Text(connectionDetail)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .frame(minWidth: 54, maxWidth: .infinity, alignment: .leading)

            HeadphoneBatteryLevels(
                levels: notice.batteryLevels ?? [],
                isSingleUnit: isSingleUnit
            )
            .frame(width: 64, alignment: .trailing)

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .frame(width: 20, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help(BatteryLocalization.string("关闭", locale: locale))
        }
        .onAppear {
            guard !reduceMotion else { return }
            isPresented = true
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityDescription))
    }

    private var accessibilityDescription: String {
        let connected = BatteryLocalization.string("已连接", locale: locale)
        let unknownLevel = BatteryLocalization.string("电量未知", locale: locale)
        if isSingleUnit {
            let level = notice.batteryLevels?.first?.level.map { "\($0)%" } ?? unknownLevel
            let headphones = BatteryLocalization.string("耳机", locale: locale)
            return "\(notice.title) \(connected), \(headphones) \(level)"
        }
        let batteries = (notice.batteryLevels ?? []).map { level in
            let label = BatteryLocalization.metadataText(level.label, locale: locale)
            return "\(label) \(level.level.map { "\($0)%" } ?? unknownLevel)"
        }
        return (["\(notice.title) \(connected)"] + batteries).joined(separator: ", ")
    }

    private var connectionDetail: String {
        BatteryLocalization.metadataText(notice.detail ?? "已连接", locale: locale)
    }

    private var isSingleUnit: Bool {
        notice.symbolName == "headphones"
    }
}

struct HeadphoneSystemAsset: Equatable, Sendable {
    let imageURL: URL
    let animationURL: URL?
}

struct HeadphoneSystemAssetLocator: Sendable {
    static let system = HeadphoneSystemAssetLocator(
        coreBluetoothUIResourcesURL: URL(
            fileURLWithPath: "/System/Library/PrivateFrameworks/CoreBluetoothUI.framework/Versions/A/Resources"
        ),
        bluetoothUIServiceResourcesURL: URL(
            fileURLWithPath: "/System/Library/CoreServices/BluetoothUIService.app/Contents/Resources"
        )
    )

    let coreBluetoothUIResourcesURL: URL
    let bluetoothUIServiceResourcesURL: URL

    func asset(for productID: UInt32?) -> HeadphoneSystemAsset? {
        guard let productID,
              let imageName = imageName(for: productID)
        else { return nil }
        let imageURL = coreBluetoothUIResourcesURL.appendingPathComponent(imageName)
        guard FileManager.default.fileExists(atPath: imageURL.path) else { return nil }

        let animationDirectory = bluetoothUIServiceResourcesURL
            .appendingPathComponent("Banner-PID-\(productID)-mov", isDirectory: true)
        let animationURL = animationDirectory
            .appendingPathComponent("Banner-PID-\(productID)-Loop.mov")
        return HeadphoneSystemAsset(
            imageURL: imageURL,
            animationURL: FileManager.default.fileExists(atPath: animationURL.path) ? animationURL : nil
        )
    }

    private func imageName(for productID: UInt32) -> String? {
        guard let assetPaths = try? FileManager.default.contentsOfDirectory(
            at: coreBluetoothUIResourcesURL,
            includingPropertiesForKeys: nil
        ) else { return nil }

        for url in assetPaths where url.lastPathComponent.hasPrefix("AssetPaths")
            && url.pathExtension == "plist" {
            guard let data = try? Data(contentsOf: url),
                  let propertyList = try? PropertyListSerialization.propertyList(
                      from: data,
                      format: nil
                  ),
                  let paths = propertyList as? [String: [String: Any]],
                  let entry = paths.first(where: {
                      Self.productID(from: $0.key) == productID
                  })?.value,
                  let imageName = entry["ImageName"] as? String,
                  !imageName.isEmpty
            else { continue }
            return imageName
        }
        return nil
    }

    private static func productID(from value: String) -> UInt32? {
        let value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.lowercased().hasPrefix("0x") else { return nil }
        return UInt32(value.dropFirst(2), radix: 16)
    }
}

private struct HeadphoneConnectionAnimation: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> HeadphoneConnectionAnimationView {
        HeadphoneConnectionAnimationView(url: url)
    }

    func updateNSView(_ view: HeadphoneConnectionAnimationView, context: Context) {
        view.setAnimation(url)
    }

    static func dismantleNSView(_ view: HeadphoneConnectionAnimationView, coordinator: ()) {
        view.stop()
    }
}

@MainActor
private final class HeadphoneConnectionAnimationView: NSView {
    private let player = AVQueuePlayer()
    private let playerLayer = AVPlayerLayer()
    private var looper: AVPlayerLooper?
    private var currentURL: URL?

    init(url: URL) {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        playerLayer.player = player
        playerLayer.videoGravity = .resizeAspect
        playerLayer.backgroundColor = NSColor.clear.cgColor
        layer?.addSublayer(playerLayer)
        setAnimation(url)
    }

    required init?(coder: NSCoder) {
        nil
    }

    override func layout() {
        super.layout()
        playerLayer.frame = bounds
    }

    func setAnimation(_ url: URL) {
        guard currentURL != url else { return }
        currentURL = url
        player.pause()
        player.removeAllItems()
        looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
        player.play()
    }

    func stop() {
        player.pause()
        player.removeAllItems()
        looper = nil
    }
}

struct HeadphoneGlyph: View {
    var productID: UInt32?
    var isPresented: Bool
    var isSingleUnit: Bool
    var reduceMotion: Bool

    var body: some View {
        if let asset = HeadphoneSystemAssetLocator.system.asset(for: productID) {
            if !reduceMotion, let animationURL = asset.animationURL {
                HeadphoneConnectionAnimation(url: animationURL)
                    .aspectRatio(1, contentMode: .fit)
            } else if let image = NSImage(contentsOf: asset.imageURL) {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
            } else {
                fallbackSymbol
            }
        } else {
            fallbackSymbol
        }
    }

    private var fallbackSymbol: some View {
        Image(systemName: isSingleUnit ? "headphones" : "airpods.pro")
            .symbolEffect(
                .bounce.up.byLayer,
                options: .speed(0.7),
                value: isPresented
            )
            .font(.system(size: isSingleUnit ? 27 : 25, weight: .medium))
            .foregroundStyle(.white)
            .shadow(color: .cyan.opacity(0.22), radius: 5, y: 1)
    }
}

private struct HeadphoneBatteryLevels: View {
    var levels: [NoticeBatteryLevel]
    var isSingleUnit = false

    var body: some View {
        HStack(spacing: CompactHeadphoneConnectionLayout.batterySpacing) {
            ForEach(displayedLevels) { level in
                HeadphoneBatteryRing(level: level)
            }
        }
    }

    private var displayedLevels: [NoticeBatteryLevel] {
        if isSingleUnit {
            return [NoticeBatteryLevel(label: "耳机", level: levels.first?.level)]
        }
        let defaults = [
            NoticeBatteryLevel(label: "左", level: nil),
            NoticeBatteryLevel(label: "右", level: nil),
        ]
        return levels.isEmpty ? defaults : Array(levels.prefix(3))
    }
}

struct HeadphoneBatteryRing: View {
    var level: NoticeBatteryLevel

    @Environment(\.locale) private var locale

    var body: some View {
        VStack(spacing: 2) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.14), lineWidth: 2)
                if let level = level.level {
                    Circle()
                        .trim(from: 0, to: CGFloat(level) / 100)
                        .stroke(fillColor, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                Text(level.level.map(String.init) ?? "--")
                    .font(.system(size: 7, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(level.level == nil ? 0.42 : 0.9))
            }
            .frame(width: 20, height: 20)
            Text(BatteryLocalization.metadataText(level.label, locale: locale))
                .font(.system(size: 7, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .frame(width: 20)
    }

    private var fillColor: Color {
        guard let level = level.level else { return .clear }
        if level <= 15 { return .red }
        if level <= 35 { return .orange }
        return .green
    }
}

struct CompactHeadphoneConnectionBar: View {
    var notice: IslandNotice
    var height: CGFloat
    var centerInset: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale
    @State private var isPresented = false

    var body: some View {
        GeometryReader { geometry in
            let reservedCenterWidth = min(centerInset, geometry.size.width)
            let sideWidth = max(0, (geometry.size.width - reservedCenterWidth) / 2)

            if reservedCenterWidth > 0 {
                HStack(spacing: 0) {
                    headphoneIdentity
                        .padding(.leading, CompactHeadphoneConnectionLayout.outerInset)
                        .padding(.trailing, CompactHeadphoneConnectionLayout.centerInset)
                        .frame(width: sideWidth, height: height, alignment: .leading)

                    Spacer(minLength: 0)
                        .frame(width: reservedCenterWidth)

                    HeadphoneBatteryLevels(
                        levels: notice.batteryLevels ?? [],
                        isSingleUnit: isSingleUnit
                    )
                    .padding(.trailing, CompactHeadphoneConnectionLayout.outerInset)
                    .frame(width: sideWidth, height: height, alignment: .trailing)
                }
            } else {
                HStack(spacing: CompactHeadphoneConnectionLayout.identitySpacing) {
                    headphoneIdentity

                    HeadphoneBatteryLevels(
                        levels: notice.batteryLevels ?? [],
                        isSingleUnit: isSingleUnit
                    )
                }
                .padding(.horizontal, CompactHeadphoneConnectionLayout.outerInset)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            guard !reduceMotion else { return }
            isPresented = true
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(BatteryLocalization.string("耳机已连接：", locale: locale))\(notice.title)"))
    }

    private var headphoneIdentity: some View {
        HStack(spacing: CompactHeadphoneConnectionLayout.identitySpacing) {
            HeadphoneGlyph(
                productID: notice.headphoneProductID,
                isPresented: isPresented,
                isSingleUnit: isSingleUnit,
                reduceMotion: reduceMotion
            )
            .frame(width: CompactHeadphoneConnectionLayout.glyphWidth, height: height)

            VStack(alignment: .leading, spacing: 1) {
                Text(notice.title)
                    .font(.system(size: 10, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .truncationMode(.tail)
                Text(BatteryLocalization.metadataText(notice.detail ?? "已连接", locale: locale))
                    .font(.system(size: 8, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .frame(minWidth: 42, maxWidth: .infinity, alignment: .leading)
        }
    }

    private var isSingleUnit: Bool {
        notice.symbolName == "headphones"
    }
}

extension IslandNotice {
    var headphoneProductID: UInt32? {
        metadata?[HeadphoneConnection.productIDMetadataKey].flatMap(UInt32.init)
    }
}

private struct CompactFocusTransitionBar: View {
    var notice: IslandNotice
    var height: CGFloat

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: notice.symbolName ?? "moon.fill")
                .font(.system(size: min(15, height * 0.56), weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 1) {
                Text(notice.title)
                    .font(.system(size: 10, weight: .semibold))
                    .fitsSingleLine()
                Text(notice.detail ?? AppLocalization.text("状态已更新"))
                    .font(.system(size: 8, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(notice.kind == .success ? "ON" : "OFF")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .monospaced()
                .foregroundStyle(notice.kind == .success ? .green : .secondary)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(notice.title)\(notice.detail ?? "状态已更新")"))
    }
}

private struct MessageAppIcon: View {
    var bundleIdentifier: String?

    var body: some View {
        Group {
            if let image = resolvedIcon {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: "message.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.blue)
            }
        }
        .frame(width: 28, height: 28)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
    }

    private var resolvedIcon: NSImage? {
        guard let bundleIdentifier, !bundleIdentifier.isEmpty,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else {
            return nil
        }
        return NSWorkspace.shared.icon(forFile: url.path)
    }
}

struct MessageScrollingText: View {
    var text: String
    var reduceMotion: Bool

    @State private var textWidth: CGFloat = 0
    @State private var containerWidth: CGFloat = 0
    @State private var offset: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let available = geo.size.width
            Group {
                if reduceMotion {
                    Text(text)
                        .font(.system(size: 11, weight: .medium))
                        .fitsSingleLine()
                        .truncationMode(.tail)
                        .frame(width: available, alignment: .leading)
                } else {
                    Text(text)
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .background(
                            GeometryReader { textGeo in
                                Color.clear.preference(key: MessageTextWidthKey.self, value: textGeo.size.width)
                            }
                        )
                        .offset(x: textWidth <= available ? 0 : offset)
                        .frame(width: available, height: geo.size.height, alignment: .leading)
                        .clipped()
                }
            }
            .frame(width: available, height: geo.size.height, alignment: .leading)
            .clipped()
            .onAppear {
                containerWidth = available
                startScrollIfNeeded()
            }
            .onChange(of: available) { _, newValue in
                containerWidth = newValue
                startScrollIfNeeded()
            }
            .onPreferenceChange(MessageTextWidthKey.self) { width in
                textWidth = width
                startScrollIfNeeded()
            }
        }
        .frame(height: 20)
        .clipped()
        .mask {
            if !reduceMotion && textWidth > containerWidth {
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .black, location: 0.04),
                        .init(color: .black, location: 0.96),
                        .init(color: .clear, location: 1),
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            } else {
                Rectangle()
            }
        }
    }

    private func startScrollIfNeeded() {
        guard !reduceMotion, textWidth > containerWidth, containerWidth > 0 else {
            offset = 0
            return
        }
        let travel = textWidth - containerWidth + 16
        offset = 0
        withAnimation(.linear(duration: max(3, Double(travel) / 90)).repeatForever(autoreverses: true)) {
            offset = -travel
        }
    }
}

private struct MessageTextWidthKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private enum CompactAIWingRole {
    case identity
    case status
}

/// Collapsed-island wings shown while an AI model cleans up a recorded transcript:
/// the left wing carries a microphone glyph, the right wing one of the nine thinking-orb
/// animations (picked at random when processing starts).
private struct CompactVoiceProcessingWing: View {
    var notice: IslandNotice
    var side: NoticeSide
    var height: CGFloat
    var usesTransparentBackground = false

    private var orbState: ThinkingOrbState {
        ThinkingOrbState(rawValue: notice.metadata?["orbState"] ?? "") ?? .working
    }

    var body: some View {
        Group {
            if side == .left {
                Image(systemName: "mic.fill")
                    .font(.system(size: min(13, height * 0.44), weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.leading, CompactStatusMetrics.horizontalContentInset + 2)
                    .frame(
                        width: CompactStatusMetrics.wingWidth,
                        height: height,
                        alignment: .leading
                    )
            } else {
                ThinkingOrbView(
                    state: orbState,
                    size: min(22, height * 0.72),
                    tint: .white,
                    accessibilityLabel: "正在整理语音"
                )
                .padding(.trailing, CompactStatusMetrics.horizontalContentInset + 2)
                .frame(
                    width: CompactStatusMetrics.wingWidth,
                    height: height,
                    alignment: .trailing
                )
            }
        }
        .background(usesTransparentBackground ? Color.clear : Color.black, in: CompactAIWingShape(side: side))
        .contentShape(CompactAIWingShape(side: side))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(AppLocalization.text("正在整理语音")))
        .help(AppLocalization.text("正在整理语音…"))
    }
}

struct CompactUpdateWing: View {
    var notice: IslandNotice
    var side: NoticeSide
    var height: CGFloat
    var usesTransparentBackground: Bool

    private var isCLIUpdate: Bool { notice.id.hasPrefix("update-available-cli-") }

    var body: some View {
        Group {
            if side == .left {
                if isCLIUpdate {
                    AIMascotView(identity: AIMascotIdentity(noticeID: notice.id), size: min(20, height * 0.62))
                } else {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: min(19, height * 0.58), height: min(19, height * 0.58))
                }
            } else {
                Image(systemName: "arrow.up.circle")
                    .font(.system(size: min(14, height * 0.46), weight: .semibold))
                    .foregroundStyle(.cyan)
            }
        }
        .frame(width: CompactStatusMetrics.wingWidth, height: height)
        .background(
            usesTransparentBackground ? Color.clear : Color.black,
            in: CompactAIWingShape(side: side)
        )
        .contentShape(CompactAIWingShape(side: side))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(side == .left ? AppLocalization.text("%@有可用更新", notice.title) : AppLocalization.text("查看更新")))
    }
}

private struct CompactAIWing: View {
    var notices: [IslandNotice]
    var count: Int
    var side: NoticeSide
    var height: CGFloat
    var role: CompactAIWingRole
    var usesTransparentBackground = false

    @ViewBuilder
    var body: some View {
        wing
    }

    private var wing: some View {
        Group {
            if role == .identity {
                mascotStack
            } else {
                HStack(spacing: 0) {
                    Text("\(count)")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .foregroundStyle(.white)
            }
        }
        .frame(maxHeight: min(22, height * 0.72))
        .padding(.horizontal, CompactStatusMetrics.horizontalContentInset)
        .frame(
            width: CompactStatusMetrics.statusCountWingWidth(for: count),
            height: height,
            alignment: side == .left ? .leading : .trailing
        )
        .background(usesTransparentBackground ? Color.clear : Color.black, in: CompactAIWingShape(side: side))
        .contentShape(CompactAIWingShape(side: side))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(
            role == .identity ? AppLocalization.text("AI 任务图标") : AppLocalization.text("%ld 个 AI 任务%@%@", count, statusDescription, errorAccessibilityText)
        ))
    }

    @ViewBuilder
    private var mascotStack: some View {
        let identities = AIMascotIdentity.stackIdentities(for: notices)
        if identities.count == 1, let identity = identities.first {
            AIMascotView(identity: identity, size: min(22, height * 0.72))
        } else {
            HStack(spacing: -10) {
                ForEach(identities) { identity in
                    AIMascotView(identity: identity, size: min(16, height * 0.54))
                        .padding(1)
                        .background(Color.black, in: Circle())
                }
            }
        }
    }

    private var statusDescription: String {
        if notices.contains(where: { $0.kind == .error }) { return AppLocalization.text("有错误") }
        if notices.contains(where: { $0.kind == .warning }) { return AppLocalization.text("等待操作") }
        return AppLocalization.text("正在运行")
    }

    private var errorCount: Int {
        notices.count(where: { $0.kind == .error })
    }

    private var errorAccessibilityText: String {
        errorCount > 0 ? AppLocalization.text("，其中 %ld 个错误", errorCount) : ""
    }
}

private struct CompactMediaWing: View {
    var notice: IslandNotice
    var side: NoticeSide
    var height: CGFloat
    var usesTransparentBackground = false
    @Environment(\.mediaVisualizationStyle) private var visualizationStyle

    @ViewBuilder
    var body: some View {
        if side == .left {
            sourceIcon
        } else if visualizationStyle == .waveform {
            waveform
        } else {
            Color.clear.frame(width: CompactStatusMetrics.wingWidth, height: height)
        }
    }

    private var sourceIcon: some View {
        ZStack(alignment: .leading) {
            Group {
                if let artwork = MediaArtworkImageCache.image(from: notice.artworkData) {
                    Image(nsImage: artwork)
                        .resizable()
                        .scaledToFill()
                        .frame(width: artworkSize, height: artworkSize)
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                } else {
                    Image(systemName: sourceSymbol)
                        .font(.system(size: min(15, height * 0.56), weight: .semibold))
                        .foregroundStyle(.white)
                }
            }
            .background(alignment: .bottom) {
                if visualizationStyle == .glow {
                    MediaArtworkGlow(artworkData: notice.artworkData, width: artworkSize, height: artworkSize, isActive: true)
                }
            }
            .padding(.leading, CompactStatusMetrics.horizontalContentInset)
        }
        .frame(width: CompactStatusMetrics.wingWidth, height: height)
        .background(usesTransparentBackground ? Color.clear : Color.black, in: CompactAIWingShape(side: side))
        .contentShape(CompactAIWingShape(side: side))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(AppLocalization.text("正在播放 %@", notice.title)))
        .help(AppLocalization.text("正在播放：%@", notice.title))
    }

    private var artworkSize: CGFloat {
        max(18, min(24, height - 6))
    }

    private var waveform: some View {
        MediaWaveformView(
            artworkData: notice.artworkData,
            width: 20,
            height: min(18, height * 0.68),
            isActive: true
        )
        .padding(.horizontal, CompactStatusMetrics.horizontalContentInset)
        .frame(
            width: CompactStatusMetrics.wingWidth,
            height: height,
            alignment: .trailing
        )
        .background(usesTransparentBackground ? Color.clear : Color.black, in: CompactAIWingShape(side: side))
        .contentShape(CompactAIWingShape(side: side))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(AppLocalization.text("正在播放：%@", notice.detail ?? notice.title)))
        .help(AppLocalization.text("正在播放：%@", notice.detail ?? notice.title))
    }

    private var sourceSymbol: String {
        let source = notice.title.lowercased()
        if source.contains("bilibili") || source.contains("哔哩") {
            return "play.rectangle.fill"
        }
        if source.contains("apple") || source.contains("music") {
            return "music.note.list"
        }
        if source.contains("qq") || source.contains("网易") || source.contains("酷狗")
            || source.contains("酷我") {
            return "music.note"
        }
        if source.contains("youtube") || source.contains("优酷") || source.contains("腾讯")
            || source.contains("爱奇艺") || source.contains("芒果") {
            return "play.rectangle.fill"
        }
        return "music.note"
    }
}

private struct CompactBackgroundSoundWing: View {
    var notice: IslandNotice
    var side: NoticeSide
    var height: CGFloat
    var usesTransparentBackground = false

    @ViewBuilder
    var body: some View {
        if side == .left {
            Text(notice.title)
                .font(.system(size: min(11, height * 0.4), weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .allowsTightening(true)
                .truncationMode(.tail)
                .padding(.leading, CompactStatusMetrics.horizontalContentInset)
                .frame(width: CompactStatusMetrics.wingWidth, height: height, alignment: .leading)
                .background(usesTransparentBackground ? Color.clear : Color.black, in: CompactAIWingShape(side: side))
                .contentShape(CompactAIWingShape(side: side))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(AppLocalization.text("背景音正在播放：%@", notice.title)))
                .help(AppLocalization.text("背景音正在播放：%@", notice.title))
        } else {
            MediaWaveformView(
                artworkData: nil,
                width: 20,
                height: min(18, height * 0.68),
                isActive: true
            )
            .padding(.horizontal, CompactStatusMetrics.horizontalContentInset)
            .frame(width: CompactStatusMetrics.wingWidth, height: height, alignment: .trailing)
            .background(usesTransparentBackground ? Color.clear : Color.black, in: CompactAIWingShape(side: side))
            .contentShape(CompactAIWingShape(side: side))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(AppLocalization.text("背景音正在播放：%@", notice.title)))
            .help(AppLocalization.text("背景音正在播放：%@", notice.title))
        }
    }
}

struct CompactMediaIdentityText: View {
    let item: NowPlayingSnapshot

    var body: some View {
        let artist = item.artist.trimmingCharacters(in: .whitespacesAndNewlines)
        VStack(alignment: .leading, spacing: 1) {
            MarqueeText(item.title, font: .system(size: 10.5, weight: .semibold), textColor: .white)
            if !artist.isEmpty {
                MarqueeText(artist, font: .system(size: 8.5, weight: .medium), textColor: .white.opacity(0.62))
            }
        }
    }
}

/// Compact music detail bar: split around a physical notch, or rendered as one continuous row on other displays.
struct DetailedMediaBar: View {
    private static let maximumContentWidth: CGFloat = 160
    private static let inlineTrackWidth: CGFloat = 130

    var item: NowPlayingSnapshot
    var lyrics: SyncedLyrics?
    var height: CGFloat
    var centerInset: CGFloat
    @Environment(\.mediaVisualizationStyle) private var visualizationStyle

    var body: some View {
        GeometryReader { geometry in
            if centerInset > 0 {
                let reservedCenterWidth = min(centerInset, geometry.size.width)
                let sideWidth = min(
                    Self.maximumContentWidth,
                    max(0, (geometry.size.width - reservedCenterWidth) / 2)
                )
                let centerWidth = max(0, geometry.size.width - sideWidth * 2)
                HStack(spacing: 0) {
                    trackIdentity
                        .frame(width: sideWidth, height: height, alignment: .leading)
                    Spacer(minLength: 0)
                        .frame(width: centerWidth)
                    lyricsSection
                        .frame(width: sideWidth, height: height, alignment: .trailing)
                        .clipped()
                }
                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
            } else {
                inlineMediaBar
                    .frame(width: geometry.size.width, height: height, alignment: .leading)
                    .clipped()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(AppLocalization.text("正在播放 %@", MediaTextFormatting.titleArtistText(item))))
        .help(AppLocalization.text("正在播放：%@", MediaTextFormatting.titleArtistText(item)))
    }

    private var trackIdentity: some View {
        HStack(spacing: 7) {
            artwork
            CompactMediaIdentityText(item: item)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, CompactStatusMetrics.horizontalContentInset)
        .padding(.trailing, 8)
    }

    private var inlineMediaBar: some View {
        HStack(spacing: 7) {
            artwork
            CompactMediaIdentityText(item: item)
                .frame(width: Self.inlineTrackWidth, alignment: .leading)
            lyricLine
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, CompactStatusMetrics.horizontalContentInset)
    }

    private var lyricsSection: some View {
        HStack(spacing: 7) {
            waveform
            lyricLine
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 8)
        .padding(.trailing, CompactStatusMetrics.horizontalContentInset)
    }

    @ViewBuilder
    private var waveform: some View {
        if visualizationStyle == .waveform {
            MediaWaveformView(
                artworkData: item.artworkData,
                width: 20,
                height: min(18, height * 0.68),
                isActive: item.isPlaying
            )
        }
    }

    /// Advances lyrics with playback; freezes on the current line when paused.
    @ViewBuilder
    private var lyricLine: some View {
        if item.isPlaying {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: false)) { context in
                lyricMarquee(at: context.date)
            }
        } else {
            lyricMarquee(at: .now)
        }
    }

    @ViewBuilder
    private func lyricMarquee(at date: Date) -> some View {
        let elapsedTime = item.elapsedTime(at: date) ?? 0
        let scrollProgress = item.isVideo
            ? nil
            : lyrics?.currentLineProgress(at: elapsedTime, duration: item.duration)
        let text = item.isVideo
            ? MediaTextFormatting.videoSecondaryText(item)
            : MediaTextFormatting.lyricLine(item, lyrics: lyrics, date: date)
        let marquee = MarqueeText(
            text,
            font: .system(size: min(14, max(13, height * 0.42)), weight: .medium),
            textColor: .white.opacity(0.72),
            scrollDirection: .left,
            repeats: false,
            scrollProgress: scrollProgress,
            clipsOverflowWhenStatic: true
        )
        if centerInset > 0 {
            marquee
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 7) {
                    waveform
                    marquee.marqueeLabel
                }
                HStack(spacing: 7) {
                    waveform
                    marquee
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private var artworkSize: CGFloat {
        max(18, min(24, height - 6))
    }

    @ViewBuilder
    private var artwork: some View {
        artworkImage.background(alignment: .bottom) {
            if visualizationStyle == .glow {
                MediaArtworkGlow(artworkData: item.artworkData, width: artworkSize, height: artworkSize,
                                 isActive: item.isPlaying)
            }
        }
    }

    @ViewBuilder
    private var artworkImage: some View {
        if let image = MediaArtworkImageCache.image(
            from: item.artworkData,
            fallback: item.sourceIconData
        ) {
            Image(nsImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: artworkSize, height: artworkSize)
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(Color.white.opacity(0.12))
                Image(systemName: item.isVideo ? "play.rectangle.fill" : "music.note")
                    .font(.system(size: artworkSize * 0.5, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: artworkSize, height: artworkSize)
        }
    }
}

struct CompactNoticeSymbol: View {
    let notice: IslandNotice
    let fallback: String

    var body: some View {
        let symbol = notice.symbolName ?? fallback
        if let secondary = notice.metadata?[ToolboxReminder.secondarySymbolKey] {
            HStack(spacing: 1) {
                Image(systemName: symbol).resizable().scaledToFit()
                Image(systemName: secondary).resizable().scaledToFit()
            }
        } else {
            Image(systemName: symbol)
        }
    }
}

private struct CompactToolboxWing: View {
    var notice: IslandNotice
    var side: NoticeSide
    var height: CGFloat
    var usesTransparentBackground = false

    var body: some View {
        Group {
            if side == .left {
                CompactNoticeSymbol(notice: notice, fallback: "wrench.and.screwdriver.fill")
                    .font(.system(size: min(15, height * 0.56), weight: .semibold))
            } else {
                Text(notice.detail ?? AppLocalization.text("工具"))
                    .font(.system(size: compactFontSize, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, CompactStatusMetrics.horizontalContentInset)
        .frame(
            width: CompactStatusMetrics.wingWidth,
            height: height,
            alignment: side == .left ? .leading : .trailing
        )
        .background(usesTransparentBackground ? Color.clear : Color.black, in: CompactAIWingShape(side: side))
        .contentShape(CompactAIWingShape(side: side))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(AppLocalization.text("小工具：%@", notice.title)))
        .help(AppLocalization.text("小工具：%@", notice.title))
    }

    private var compactFontSize: CGFloat {
        (notice.detail?.count ?? 0) > 3 ? 8 : 10
    }
}

private struct CompactFocusCountdownWing: View {
    var notice: IslandNotice
    var side: NoticeSide
    var height: CGFloat
    var usesTransparentBackground = false

    var body: some View {
        Group {
            if side == .left {
                Image(systemName: "clock")
                    .font(.system(size: min(15, height * 0.56), weight: .semibold))
            } else {
                Text(notice.detail ?? "00:00:00")
                    .font(.system(size: 8, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, CompactStatusMetrics.horizontalContentInset)
        .frame(
            width: CompactStatusMetrics.wingWidth,
            height: height,
            alignment: side == .left ? .leading : .trailing
        )
        .background(usesTransparentBackground ? Color.clear : Color.black, in: CompactAIWingShape(side: side))
        .contentShape(CompactAIWingShape(side: side))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(AppLocalization.text("专注倒计时：%@", notice.detail ?? "00:00:00")))
        .help(AppLocalization.text("专注倒计时：%@", notice.detail ?? "00:00:00"))
    }
}

private struct CompactFocusModeWing: View {
    var notice: IslandNotice
    var side: NoticeSide
    var height: CGFloat
    var usesTransparentBackground = false

    var body: some View {
        Group {
            if side == .left {
                Image(systemName: notice.symbolName ?? "moon.fill")
                    .font(.system(size: min(15, height * 0.56), weight: .semibold))
            } else {
                Text("ON")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .monospaced()
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, CompactStatusMetrics.horizontalContentInset)
        .frame(
            width: CompactStatusMetrics.wingWidth,
            height: height,
            alignment: side == .left ? .leading : .trailing
        )
        .background(usesTransparentBackground ? Color.clear : Color.black, in: CompactAIWingShape(side: side))
        .contentShape(CompactAIWingShape(side: side))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(AppLocalization.text("专注模式：%@", notice.title)))
        .help(AppLocalization.text("专注模式：%@", notice.title))
    }
}

private struct CompactTransientWing: View {
    var notice: IslandNotice
    var side: NoticeSide
    var height: CGFloat
    var usesTransparentBackground = false

    var body: some View {
        Group {
            if side == .left {
                Image(systemName: notice.symbolName ?? "moon.fill")
                    .font(.system(size: min(15, height * 0.56), weight: .semibold))
            } else {
                Text(notice.kind == .success ? "ON" : "OFF")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .monospaced()
                    .foregroundStyle(notice.kind == .success ? .green : .secondary)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, CompactStatusMetrics.horizontalContentInset)
        .frame(
            width: CompactStatusMetrics.wingWidth,
            height: height,
            alignment: side == .left ? .leading : .trailing
        )
        .background(usesTransparentBackground ? Color.clear : Color.black, in: CompactAIWingShape(side: side))
        .contentShape(CompactAIWingShape(side: side))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(notice.title)\(notice.detail ?? "")"))
        .help("\(notice.title)\(notice.detail ?? "")")
    }
}

private struct CompactMailWing: View {
    var notice: IslandNotice
    var side: NoticeSide
    var height: CGFloat
    var usesTransparentBackground = false

    var body: some View {
        Group {
            if side == .left {
                Image(systemName: notice.symbolName ?? "envelope.fill")
                    .font(.system(size: min(15, height * 0.56), weight: .semibold))
            } else {
                Text(notice.title)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, CompactStatusMetrics.horizontalContentInset)
        .frame(
            width: CompactStatusMetrics.wingWidth,
            height: height,
            alignment: side == .left ? .leading : .trailing
        )
        .background(usesTransparentBackground ? Color.clear : Color.black, in: CompactAIWingShape(side: side))
        .contentShape(CompactAIWingShape(side: side))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(side == .left ? AppLocalization.text("新邮件") : AppLocalization.text("新邮件 %@ 封", notice.title)))
    }
}

private struct DetailedMailBar: View {
    private static let maximumContentWidth: CGFloat = 160

    var leftNotice: IslandNotice
    var rightNotice: IslandNotice
    var height: CGFloat
    var centerInset: CGFloat

    var body: some View {
        GeometryReader { geometry in
            let reservedCenterWidth = min(centerInset, geometry.size.width)
            let sideWidth = min(
                Self.maximumContentWidth,
                max(0, (geometry.size.width - reservedCenterWidth) / 2)
            )
            let centerWidth = max(0, geometry.size.width - sideWidth * 2)
            HStack(spacing: 0) {
                HStack(spacing: 7) {
                    Image(systemName: leftNotice.symbolName ?? "envelope.fill")
                        .font(.system(size: min(15, height * 0.56), weight: .semibold))
                    Text(leftNotice.title)
                        .font(.system(size: 10, weight: .semibold))
                        .fitsSingleLine()
                        .truncationMode(.tail)
                }
                .padding(.leading, CompactStatusMetrics.horizontalContentInset)
                .padding(.trailing, 8)
                .frame(width: sideWidth, height: height, alignment: .leading)

                Spacer(minLength: 0)
                    .frame(width: centerWidth)

                HStack(spacing: 6) {
                    Text(leftNotice.detail ?? AppLocalization.text("未知发件人"))
                        .font(.system(size: 9, weight: .medium))
                        .fitsSingleLine()
                        .truncationMode(.tail)
                    Text(rightNotice.title)
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .monospacedDigit()
                }
                .padding(.leading, 8)
                .padding(.trailing, CompactStatusMetrics.horizontalContentInset)
                .frame(width: sideWidth, height: height, alignment: .trailing)
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
        }
        .foregroundStyle(.white)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(AppLocalization.text("新邮件：%@，来自 %@，共 %@ 封", leftNotice.title, leftNotice.detail ?? AppLocalization.text("未知发件人"), rightNotice.title)))
    }
}

private struct CompactBrowserDownloadWing: View {
    var notice: IslandNotice
    var snapshots: [BrowserDownloadSnapshot]
    var uniqueAgents: [BrowserDownloadAgent]
    var side: NoticeSide
    var height: CGFloat
    var usesTransparentBackground = false

    private var isFinished: Bool { notice.kind == .success }
    private var downloadCount: Int { max(1, snapshots.count) }

    var body: some View {
        Group {
            if side == .left {
                leftContent
            } else {
                rightContent
            }
        }
        .padding(.horizontal, CompactStatusMetrics.horizontalContentInset)
        .frame(
            width: CompactStatusMetrics.statusCountWingWidth(for: downloadCount),
            height: height,
            alignment: side == .left ? .leading : .trailing
        )
        .background(usesTransparentBackground ? Color.clear : Color.black, in: CompactAIWingShape(side: side))
        .contentShape(CompactAIWingShape(side: side))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityLabel))
        .help(accessibilityLabel)
    }

    @ViewBuilder
    private var leftContent: some View {
        if downloadCount == 1, let agent = snapshots.first?.agent {
            singleBrowserIcon(agent)
        } else if !uniqueAgents.isEmpty {
            browserIconStack
        } else {
            fallbackIcon
        }
    }

    @ViewBuilder
    private var rightContent: some View {
        if isFinished {
            Image(systemName: "checkmark")
                .font(.system(size: min(15, height * 0.56), weight: .bold))
                .foregroundStyle(.green)
        } else if downloadCount == 1 {
            Text(notice.detail ?? "…")
                .font(.system(size: min(13, height * 0.5), weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .foregroundStyle(.white)
        } else if downloadCount == 2 {
            twoFileProgressStack
        } else {
            multiFileStatusCount
        }
    }

    private func singleBrowserIcon(_ agent: BrowserDownloadAgent) -> some View {
        Group {
            if let image = browserIcon(for: agent) {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: iconSize, height: iconSize)
            } else {
                Image(systemName: agent.symbolName)
                    .font(.system(size: min(15, height * 0.56), weight: .semibold))
                    .foregroundStyle(.white)
            }
        }
    }

    private var browserIconStack: some View {
        let agents = Array(uniqueAgents.prefix(3))
        return Group {
            if agents.count == 1, let agent = agents.first {
                singleBrowserIcon(agent)
            } else {
                HStack(spacing: -10) {
                    ForEach(agents, id: \.self) { agent in
                        Group {
                            if let image = browserIcon(for: agent) {
                                Image(nsImage: image)
                                    .resizable()
                                    .interpolation(.high)
                                    .aspectRatio(contentMode: .fit)
                                    .frame(width: stackIconSize, height: stackIconSize)
                            } else {
                                Image(systemName: agent.symbolName)
                                    .font(.system(size: stackIconSize * 0.7, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: stackIconSize, height: stackIconSize)
                            }
                        }
                        .padding(1)
                        .background(Color.black, in: Circle())
                    }
                }
            }
        }
    }

    private var fallbackIcon: some View {
        Image(systemName: notice.symbolName ?? "arrow.down.circle.fill")
            .font(.system(size: min(15, height * 0.56), weight: .semibold))
            .foregroundStyle(.white)
    }

    private var twoFileProgressStack: some View {
        VStack(spacing: 1) {
            ForEach(Array(snapshots.prefix(2))) { snapshot in
                Text(snapshot.progressText)
                    .font(.system(size: min(9, height * 0.35), weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .foregroundStyle(.white)
            }
        }
        .frame(maxHeight: min(22, height * 0.72))
    }

    private var multiFileStatusCount: some View {
        HStack(spacing: 0) {
            Text("\(downloadCount)")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .foregroundStyle(.white)
    }

    private var iconSize: CGFloat { max(16, min(22, height - 12)) }
    private var stackIconSize: CGFloat { max(14, min(16, height * 0.54)) }

    private func browserIcon(for agent: BrowserDownloadAgent) -> NSImage? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: agent.bundleIdentifier)
        else { return nil }
        return NSWorkspace.shared.icon(forFile: url.path)
    }

    private var accessibilityLabel: String {
        let source = notice.appName ?? AppLocalization.text("浏览器")
        guard isFinished else {
            if downloadCount == 1 {
                return AppLocalization.text("%@ 下载中 %@：%@", source, notice.detail ?? "", notice.title)
            } else {
                return AppLocalization.text("%@ 正在下载 %ld 个文件", source, downloadCount)
            }
        }
        return AppLocalization.text("%@ 下载完成：%@", source, notice.title)
    }
}

private struct CompactScreenRecordingOperationWing: View {
    var notice: IslandNotice
    var side: NoticeSide
    var height: CGFloat
    var usesTransparentBackground = false
    var usesCustomPillSlot = false

    var body: some View {
        Group {
            if side == .left {
                Image(systemName: notice.symbolName ?? "film")
                    .font(.system(size: min(15, height * 0.56), weight: .semibold))
                    .foregroundStyle(.white)
            } else if notice.kind == .success {
                Image(systemName: "checkmark").foregroundStyle(.green)
            } else if notice.kind == .error {
                Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Color.zislaError)
            } else if notice.progress != nil {
                Text(ScreenRecordingOperationNotice.progressText(for: notice))
                    .font(.system(size: min(13, height * 0.5), weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .foregroundStyle(.white)
            } else {
                ProgressView().controlSize(.mini)
            }
        }
        .padding(.horizontal, usesCustomPillSlot ? 0 : CompactStatusMetrics.horizontalContentInset)
        .frame(width: usesCustomPillSlot ? height : CompactStatusMetrics.wingWidth, height: height,
               alignment: side == .left ? .leading : .trailing)
        .background(usesTransparentBackground ? Color.clear : Color.black, in: CompactAIWingShape(side: side))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([notice.title, notice.detail, ScreenRecordingOperationNotice.progressText(for: notice)]
            .compactMap { $0 }.joined(separator: " · "))
        .help(notice.detail ?? notice.title)
    }
}

private struct CompactVideoDownloadWing: View {
    var notice: IslandNotice
    var side: NoticeSide
    var height: CGFloat
    var usesTransparentBackground = false

    private var isFinished: Bool { notice.kind == .success }

    var body: some View {
        Group {
            if side == .left {
                icon
            } else if isFinished {
                Image(systemName: "checkmark")
                    .font(.system(size: min(15, height * 0.56), weight: .bold))
                    .foregroundStyle(.green)
            } else {
                Text(notice.detail ?? "…")
                    .font(.system(size: min(13, height * 0.5), weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .foregroundStyle(.white)
            }
        }
        .padding(.horizontal, CompactStatusMetrics.horizontalContentInset)
        .frame(
            width: CompactStatusMetrics.wingWidth,
            height: height,
            alignment: side == .left ? .leading : .trailing
        )
        .background(usesTransparentBackground ? Color.clear : Color.black, in: CompactAIWingShape(side: side))
        .contentShape(CompactAIWingShape(side: side))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityLabel))
        .help(accessibilityLabel)
    }

    private var iconSize: CGFloat { max(16, min(22, height - 12)) }

    @ViewBuilder
    private var icon: some View {
        if let image = resolvedIcon {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: iconSize, height: iconSize)
        } else {
            Image(systemName: notice.symbolName ?? "arrow.down.circle.fill")
                .font(.system(size: min(15, height * 0.56), weight: .semibold))
                .foregroundStyle(.white)
        }
    }

    /// Bundled offline logos take priority; sites without one use favicon bytes pre-fetched by AppModel.
    private var resolvedIcon: NSImage? {
        if let platform = VideoDownloadPlatform(rawValue: notice.appBundleIdentifier ?? ""),
           let url = platform.bundledIconURL {
            return VideoDownloadIconCache.shared.image(
                for: "platform|\(platform.rawValue)",
                url: url
            )
        }
        guard let data = notice.artworkData, !data.isEmpty else { return nil }
        return NSImage(data: data)
    }

    private var accessibilityLabel: String {
        let source = notice.appName ?? AppLocalization.text("视频")
        guard isFinished else {
            return AppLocalization.text("%@ 下载中 %@：%@", source, notice.detail ?? "", notice.title)
        }
        return AppLocalization.text("%@ 下载完成：%@", source, notice.title)
    }
}

/// SVG decoding is not cheap; cache once per resource key.
@MainActor
private final class VideoDownloadIconCache {
    static let shared = VideoDownloadIconCache()

    private var values: [String: NSImage?] = [:]

    func image(for key: String, url: URL) -> NSImage? {
        if let value = values[key] { return value }
        let image = NSImage(contentsOf: url)
        values[key] = image
        return image
    }
}

private struct CompactFocusCountdownBar: View {
    var notice: IslandNotice
    var height: CGFloat
    var centerInset: CGFloat

    var body: some View {
        GeometryReader { geometry in
            let sideWidth = (geometry.size.width - centerInset) / 2
            HStack(spacing: 0) {
                HStack(spacing: 6) {
                    Image(systemName: "clock")
                        .accessibilityIdentifier("pomodoro.clock")
                    VStack(alignment: .leading, spacing: 1) {
                        if let name = notice.metadata?["timerName"], !name.isEmpty {
                            Text(name)
                                .font(.system(size: 9, weight: .medium))
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .foregroundStyle(.secondary)
                        }
                        Text(notice.detail ?? "00:00:00")
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                            .accessibilityLabel(Text("\(notice.title) \(notice.detail ?? "00:00:00")"))
                            .accessibilityIdentifier("pomodoro.countdown")
                    }
                }
                .padding(.leading, 12)
                .frame(width: sideWidth, height: height, alignment: .leading)
                Spacer(minLength: 0)
                    .frame(width: centerInset)
                CompactPomodoroControls(edge: .top, notice: notice)
                    .padding(.trailing, 12)
                    .frame(width: sideWidth, height: height, alignment: .trailing)
            }
            .environment(\.layoutDirection, .leftToRight)
        }
        .font(.system(size: min(14, height * 0.52), weight: .semibold, design: .rounded))
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .help("\(notice.title) \(notice.detail ?? "00:00:00")")
    }
}

private struct CompactPlaceholderWing: View {
    var side: NoticeSide
    var height: CGFloat

    var body: some View {
        Color.black
            .frame(width: CompactStatusMetrics.wingWidth, height: height)
            .clipShape(CompactAIWingShape(side: side))
            .accessibilityHidden(true)
    }
}

private struct CompactAIWingShape: InsettableShape {
    var side: NoticeSide
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let rect = rect.insetBy(dx: insetAmount, dy: insetAmount)
        let topInset = min(12, rect.width * 0.32)
        let bottomInset = min(3, rect.width * 0.08)
        let radius = min(9, rect.height * 0.28)

        var path = Path()
        path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.minX + topInset, y: rect.minY))
        path.addCurve(
            to: CGPoint(x: rect.minX, y: rect.maxY - radius),
            control1: CGPoint(x: rect.minX + topInset * 0.45, y: rect.minY + radius * 0.7),
            control2: CGPoint(x: rect.minX, y: rect.maxY - radius * 1.6)
        )
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + bottomInset, y: rect.maxY),
            control: CGPoint(x: rect.minX, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()

        guard side == .right else { return path }
        return path.applying(CGAffineTransform(
            a: -1,
            b: 0,
            c: 0,
            d: 1,
            tx: rect.minX + rect.maxX,
            ty: 0
        ))
    }

    func inset(by amount: CGFloat) -> CompactAIWingShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }
}

private struct NoticeWingShape: InsettableShape {
    var side: NoticeSide
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let rect = rect.insetBy(dx: insetAmount, dy: insetAmount)
        let radius = min(8, rect.height / 2)
        let innerX = rect.maxX - 10
        let tabTop = min(rect.minY + 9, rect.midY - 7)
        let tabBottom = min(tabTop + 16, rect.maxY - 8)

        var path = Path()
        path.move(to: CGPoint(x: rect.minX + radius, y: rect.minY))
        path.addLine(to: CGPoint(x: innerX - 2, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: innerX, y: rect.minY + 2),
            control: CGPoint(x: innerX, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: innerX, y: tabTop))
        path.addLine(to: CGPoint(x: rect.maxX, y: tabTop + 4))
        path.addLine(to: CGPoint(x: rect.maxX, y: tabBottom - 4))
        path.addLine(to: CGPoint(x: innerX, y: tabBottom))
        path.addLine(to: CGPoint(x: innerX, y: rect.maxY - 2))
        path.addQuadCurve(
            to: CGPoint(x: innerX - 2, y: rect.maxY),
            control: CGPoint(x: innerX, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.minX + radius, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX, y: rect.maxY - radius),
            control: CGPoint(x: rect.minX, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + radius))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + radius, y: rect.minY),
            control: CGPoint(x: rect.minX, y: rect.minY)
        )
        path.closeSubpath()

        guard side == .right else { return path }
        return path.applying(CGAffineTransform(
            a: -1,
            b: 0,
            c: 0,
            d: 1,
            tx: rect.minX + rect.maxX,
            ty: 0
        ))
    }

    func inset(by amount: CGFloat) -> NoticeWingShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }
}
