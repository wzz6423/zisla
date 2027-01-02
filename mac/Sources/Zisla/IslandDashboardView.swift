import SwiftUI
import ZislaCore
import ZislaKit

struct IslandDashboardView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var pomodoro: PomodoroService
    @ObservedObject private var aiMonitor: AIStateMonitor
    @ObservedObject private var scriptStatusMonitor: ScriptStatusMonitor
    @ObservedObject private var media: NowPlayingService
    @ObservedObject private var browserDownloads: BrowserDownloadMonitor
    @ObservedObject private var notices: SideNoticeQueue
    @ObservedObject private var mirroredNotifications: MirroredNotificationInbox
    @ObservedObject private var glide: GlidePlugin
    @ObservedObject private var lipReading: LipReadingPlugin
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(model: AppModel) {
        _model = ObservedObject(wrappedValue: model)
        _pomodoro = ObservedObject(wrappedValue: model.pomodoro)
        _aiMonitor = ObservedObject(wrappedValue: model.aiMonitor)
        _scriptStatusMonitor = ObservedObject(wrappedValue: model.scriptStatusMonitor)
        _media = ObservedObject(wrappedValue: model.media)
        _browserDownloads = ObservedObject(wrappedValue: model.browserDownloads)
        _notices = ObservedObject(wrappedValue: model.notices)
        _mirroredNotifications = ObservedObject(wrappedValue: model.mirroredNotificationInbox)
        _glide = ObservedObject(wrappedValue: model.glide)
        _lipReading = ObservedObject(wrappedValue: model.lipReading)
    }

    var body: some View {
        Group {
            if activeCardCount > 0 {
                ScrollView(.vertical) {
                    dynamicCards
                        .padding(.horizontal, 9)
                        .padding(.vertical, 7)
                        .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.visible)
                .thinScrollChrome(visibleWhenScrollable: true, softensEdges: true)
            }
        }
    }

    private var dynamicCards: some View {
        LazyVGrid(columns: gridColumns, spacing: 8) {
            ForEach(mirroredNotifications.displayedCards) { card in
                mirroredNotificationCard(card).transition(cardTransition)
            }
            if isPomodoroActive {
                focusCard.transition(cardTransition)
            }
            ForEach(activeModelDownloads) { download in
                modelDownloadCard(download).transition(cardTransition)
            }
            ForEach(aiWorkSummaries) { summary in
                aiCard(summary).transition(cardTransition)
            }
            if activeMediaItem != nil {
                mediaCard.transition(cardTransition)
            }
            if isDownloadActive {
                transferCard.transition(cardTransition)
            }
            if model.settingsStore.settings.showsBrowserDownloadProgress {
                ForEach(browserDownloads.snapshots) { snapshot in
                    browserDownloadCard(snapshot).transition(cardTransition)
                }
            }
            ForEach(notices.screenRecordingOperations) { notice in
                screenRecordingOperationCard(notice).transition(cardTransition)
            }
            ForEach(scriptStatusMonitor.cards) { card in
                scriptStatusCard(card).transition(cardTransition)
            }
            ForEach(scriptStatusMonitor.liveActivities) { record in
                liveActivityCard(record).transition(cardTransition)
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
        // Matches the island's surface resize spring, since card changes also drive panel height.
        .animation(reduceMotion ? nil : ZislaMotion.surfaceResize, value: activeCardCount)
    }

    private var cardTransition: AnyTransition {
        reduceMotion ? .identity : .scale(scale: 0.92).combined(with: .opacity)
    }

    private var focusCard: some View {
        dashboardCard(
            symbol: "timer",
            title: pomodoro.mode == .focus ? AppLocalization.text("专注倒计时") : AppLocalization.text("休息倒计时"),
            tint: pomodoro.phase == .running ? Color.zislaWarning : .secondary
        ) {
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text(pomodoro.displayClock)
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .modifier(IslandReadingMotion(value: pomodoro.displayClock, countsDown: true))

                Text(pomodoroPhaseText)
                    .font(.islandMicro(weight: .semibold))
                    .foregroundStyle(.secondary)
                    .fitsSingleLine()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func aiCard(_ summary: DashboardAIWorkSummary) -> some View {
        dashboardCard(symbol: "sparkles", title: AppLocalization.text("AI 工作"), tint: Color.zislaInfo) {
            DashboardAIWorkContent(summary: summary)
        }
    }

    private func modelDownloadCard(_ download: ModelDownload) -> some View {
        dashboardCard(symbol: "arrow.down.circle", title: download.title, tint: Color.zislaInfo) {
            VStack(alignment: .leading, spacing: 5) {
                AppLocalizedFormatText("正在下载 %ld%%", download.progress)
                    .font(.islandMicro(weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                ProgressView(value: Double(download.progress) / 100).tint(Color.zislaInfo)
            }
        }
    }

    private func scriptStatusCard(_ card: ScriptStatusCard) -> some View {
        dashboardCard(symbol: "terminal", title: card.title, tint: Color.zislaInfo) {
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: card.value)
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .fitsSingleLine()
                    if let status = card.status {
                        Text(verbatim: status)
                            .font(.islandMicro())
                            .foregroundStyle(.secondary)
                            .fitsSingleLine()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let action = card.action {
                    ScriptStatusActionButton(card: card, action: action, monitor: scriptStatusMonitor)
                }
            }
        }
    }

    private func liveActivityCard(_ record: LiveActivityRecord) -> some View {
        let payload = record.payload
        let tint: Color = switch payload.tone {
        case .neutral: .secondary
        case .info: Color.zislaInfo
        case .success: Color.zislaSuccess
        case .warning: Color.zislaWarning
        case .error: Color.zislaError
        }
        return dashboardCard(symbol: payload.symbol ?? "bolt.horizontal.circle", title: payload.title, tint: tint) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: payload.value)
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .fitsSingleLine()
                        if let subtitle = payload.subtitle {
                            Text(verbatim: subtitle)
                                .font(.islandMicro())
                                .foregroundStyle(.secondary)
                                .fitsSingleLine()
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if let actionURL = payload.validatedActionURL {
                        IconButton(symbol: "arrow.up.right.square", help: actionURL.absoluteString, size: .compact) {
                            Task {
                                guard await scriptStatusMonitor.isCurrent(record),
                                      let url = record.payload.validatedActionURL
                                else { return }
                                if url.scheme?.lowercased() == "zisla" {
                                    model.openLiveActivityURL(url)
                                } else {
                                    NSWorkspace.shared.open(url)
                                }
                            }
                        }
                        .accessibilityLabel(AppLocalization.text("打开链接"))
                    }
                }
                if let progress = payload.progress {
                    ProgressView(value: progress)
                        .tint(tint)
                        .animation(reduceMotion ? nil : ZislaMotion.selection, value: progress)
                }
            }
        }
    }

    private var transferCard: some View {
        dashboardCard(symbol: "arrow.down.circle", title: AppLocalization.text("下载进度"), tint: Color.zislaInfo) {
            switch model.downloadState {
            case .preparing:
                HStack(spacing: 7) {
                    ProgressView().controlSize(.small)
                    Text(AppLocalization.text("正在准备下载"))
                        .font(.system(size: 10, weight: .medium))
                }
            case let .downloading(fraction, speed, eta):
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("\(Int((fraction * 100).rounded()))%")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .modifier(IslandReadingMotion(value: (fraction * 100).rounded()))
                        Spacer(minLength: 4)
                        Text([speed, eta.isEmpty ? nil : AppLocalization.text("剩余 %@", eta)].compactMap { $0 }.joined(separator: " · "))
                            .font(.islandMicro(design: .monospaced))
                            .foregroundStyle(.secondary)
                            .fitsSingleLine()
                    }
                    ProgressView(value: fraction)
                        .tint(Color.zislaInfo)
                        .animation(reduceMotion ? nil : ZislaMotion.selection, value: fraction)
                }
            case .idle, .completed, .failed:
                EmptyView()
            }
        }
    }

    private var mediaCard: some View {
        dashboardCard(symbol: "music.note", title: AppLocalization.text("正在播放"), tint: Color.zislaInfo) {
            if let item = activeMediaItem {
                HStack(spacing: 7) {
                    mediaArtwork(item)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title.isEmpty ? AppLocalization.text("媒体播放") : item.title)
                            .font(.system(size: 10, weight: .semibold))
                            .fitsSingleLine()
                        Text(mediaSecondaryText(item))
                            .font(.islandMicro())
                            .foregroundStyle(.secondary)
                            .fitsSingleLine()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
                .onTapGesture { _ = media.openSourceApplication() }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            activeMediaItem.map { AppLocalization.text("正在播放：%@", MediaTextFormatting.titleArtistText($0)) }
                ?? AppLocalization.text("正在播放")
        )
    }

    @ViewBuilder
    private func mediaArtwork(_ item: NowPlayingSnapshot) -> some View {
        if let image = MediaArtworkImageCache.image(
            from: item.artworkData,
            fallback: item.sourceIconData
        ) {
            Image(nsImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 32, height: 32)
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        } else {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color.white.opacity(0.1))
                .overlay {
                    Image(systemName: item.isVideo ? "play.rectangle.fill" : "music.note")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.zislaInfo)
                }
                .frame(width: 32, height: 32)
        }
    }

    private func mediaSecondaryText(_ item: NowPlayingSnapshot) -> String {
        let text = item.isVideo
            ? MediaTextFormatting.videoSecondaryText(item)
            : item.artist.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? "媒体播放" : text
    }

    private func browserDownloadCard(_ snapshot: BrowserDownloadSnapshot) -> some View {
        dashboardCard(
            symbol: snapshot.agent?.symbolName ?? "arrow.down.circle",
            title: snapshot.agent == .airDrop ? "AirDrop" : AppLocalization.text("浏览器下载"),
            tint: Color.zislaInfo
        ) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Text(snapshot.agent?.displayName ?? AppLocalization.text("未知浏览器"))
                        .font(.islandMicro(weight: .semibold))
                        .foregroundStyle(.secondary)
                        .fitsSingleLine()
                    Text(snapshot.fileName)
                        .font(.system(size: 10, weight: .semibold))
                        .fitsSingleLine()
                        .truncationMode(.middle)
                }

                HStack(spacing: 6) {
                    if let fraction = snapshot.fraction {
                        ProgressView(value: fraction)
                            .tint(snapshot.isFinished ? Color.zislaSuccess : Color.zislaInfo)
                            .animation(reduceMotion ? nil : ZislaMotion.selection, value: fraction)
                    } else {
                        ProgressView()
                            .controlSize(.mini)
                    }
                    Text(snapshot.progressText)
                        .font(.islandMicro(weight: .semibold, design: .monospaced))
                        .modifier(IslandReadingMotion(value: snapshot.progressText))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            snapshot.agent == .airDrop
                ? AppLocalization.text("%@ 下载中 %@：%@", "AirDrop", snapshot.progressText, snapshot.fileName)
                : AppLocalization.text("浏览器下载：%@，%@，%@", snapshot.agent?.displayName ?? AppLocalization.text("未知浏览器"), snapshot.fileName, snapshot.progressText)
        )
    }

    private func mirroredNotificationCard(_ card: MirroredNotificationInbox.DisplayedCard) -> some View {
        DashboardMirroredNotificationCard(
            card: card,
            onOpenApp: { bundleID, noticeID in
                model.openMirroredNotificationApplication(bundleIdentifier: bundleID)
                model.dismissMirroredSystemNotification(id: noticeID)
            },
            onDismissNotice: { model.dismissMirroredSystemNotification(id: $0) },
            onDismissGroup: { model.dismissMirroredSystemNotificationGroup(sourceKey: $0) },
            onToggleStack: { mirroredNotifications.toggleExpanded(forSourceKey: $0) }
        )
    }

    private func screenRecordingOperationCard(_ notice: IslandNotice) -> some View {
        dashboardCard(symbol: notice.symbolName ?? "film", title: notice.title,
                      tint: notice.kind == .error ? Color.zislaError : Color.zislaInfo) {
            VStack(alignment: .leading, spacing: 4) {
                Text(notice.detail ?? "")
                    .font(.system(size: 10, weight: .semibold))
                    .fitsSingleLine()
                    .truncationMode(.middle)
                HStack(spacing: 6) {
                    if notice.kind == .info {
                        if let progress = notice.progress {
                            ProgressView(value: progress).tint(Color.zislaInfo)
                        } else {
                            ProgressView().controlSize(.mini)
                        }
                    } else {
                        Image(systemName: notice.kind == .success ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                            .foregroundStyle(notice.kind == .success ? Color.zislaSuccess : Color.zislaError)
                    }
                    Text(ScreenRecordingOperationNotice.progressText(for: notice))
                        .font(.islandMicro(weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        }
        .accessibilityElement(children: .combine)
        .help([notice.title, notice.detail, ScreenRecordingOperationNotice.progressText(for: notice)]
            .compactMap { $0 }.joined(separator: " · "))
    }

    private func dashboardCard<Content: View>(
        symbol: String,
        title: String,
        tint: Color,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Label(title, systemImage: symbol)
                .font(.islandMicro(weight: .semibold))
                .foregroundStyle(tint)
                .fitsSingleLine()

            content()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .frame(
            maxWidth: .infinity,
            minHeight: IslandDashboardLayout.cardHeight,
            maxHeight: IslandDashboardLayout.cardHeight,
            alignment: .topLeading
        )
    }

    private var aiWorkSummaries: [DashboardAIWorkSummary] {
        DashboardAIWorkSummary.groups(
            from: aiMonitor.state.tasks,
            enabled: model.settingsStore.settings.aiProgressEnabled
        )
    }

    private var activeModelDownloads: [ModelDownload] {
        ModelDownload.active(
            glider: glide.gemmaDownloadProgress,
            lipSense: lipReading.downloadStates[.english]?.progress,
            lipSenseMandarin: lipReading.downloadStates[.mandarin]?.progress
        )
    }

    private var activeMediaItem: NowPlayingSnapshot? {
        model.dashboardMediaItem
    }

    private var isPomodoroActive: Bool {
        pomodoro.phase != .idle
    }

    private var isDownloadActive: Bool {
        model.hasActiveDownloads
    }

    private var activeCardCount: Int {
        model.activeDashboardCardCount
    }

    private var gridColumns: [GridItem] {
        Array(
            repeating: GridItem(.flexible(), spacing: 8),
            count: activeCardCount == 1 ? 1 : 2
        )
    }

    private var pomodoroPhaseText: String {
        switch pomodoro.phase {
        case .running: "进行中"
        case .paused: "已暂停"
        case .idle: "待开始"
        }
    }
}

struct DashboardAIWorkSummary: Identifiable {
    let task: AIProgressTask
    let count: Int

    var identity: AIMascotIdentity {
        AIMascotIdentity(provider: task.provider, taskID: task.id, title: task.title)
    }

    var id: String { identity.displayName }
    var title: String { count == 1 ? task.title : id }
    var progress: Double? { count == 1 ? task.progress : nil }

    func statusText(locale: Locale) -> String {
        let status = AppLocalization.string("正在运行", locale: locale)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return "\(count) \(status)"
    }

    static func groups(from tasks: [AIProgressTask], enabled: Bool) -> [Self] {
        guard enabled else { return [] }
        let runningTasks = tasks.filter { $0.status == .running }
            .sorted { $0.updatedAt > $1.updatedAt }
        return Dictionary(grouping: runningTasks) {
            AIMascotIdentity(provider: $0.provider, taskID: $0.id, title: $0.title).displayName
        }.values.map { Self(task: $0[0], count: $0.count) }
            .sorted {
                if $0.task.updatedAt == $1.task.updatedAt { return $0.id < $1.id }
                return $0.task.updatedAt > $1.task.updatedAt
            }
    }
}

struct DashboardAIWorkContent: View {
    let summary: DashboardAIWorkSummary
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 7) {
            AIMascotView(identity: summary.identity, size: 24)

            VStack(alignment: .leading, spacing: 3) {
                Text(summary.title)
                    .font(.system(size: 10, weight: .semibold))
                    .fitsSingleLine()

                if let progress = summary.progress {
                    ProgressView(value: progress)
                        .tint(ProviderBrand.color(for: summary.task.provider))
                } else {
                    Text(summary.statusText(locale: locale))
                        .font(.islandMicro())
                        .foregroundStyle(.secondary)
                }
            }

            if let progress = summary.progress {
                Text("\(Int((progress * 100).rounded()))%")
                    .font(.islandMicro(weight: .semibold, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct DashboardMirroredNotificationCard: View {
    let card: MirroredNotificationInbox.DisplayedCard
    let onOpenApp: (String, String) -> Void
    let onDismissNotice: (String) -> Void
    let onDismissGroup: (String) -> Void
    let onToggleStack: (String) -> Void

    var body: some View {
        switch card {
        case .single(let notice):
            singleCard(notice: notice, isExpandedGroupItem: false, collapseSourceKey: nil)
        case .stack(let group):
            stackedCard(group: group)
        case .expandedItem(let notice, let sourceKey, let isGroupHeader, _):
            singleCard(
                notice: notice,
                isExpandedGroupItem: true,
                collapseSourceKey: isGroupHeader ? sourceKey : nil
            )
        }
    }

    private func singleCard(
        notice: IslandNotice,
        isExpandedGroupItem: Bool,
        collapseSourceKey: String?
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Label(headerTitle(for: notice), systemImage: symbolName(for: notice))
                    .font(.islandMicro(weight: .semibold))
                    .foregroundStyle(Color.zislaInfo)
                    .fitsSingleLine()
                Spacer(minLength: 4)
                if let collapseSourceKey {
                    Button {
                        onToggleStack(collapseSourceKey)
                    } label: {
                        HStack(spacing: 2) {
                            Text(AppLocalization.text("收起"))
                            Image(systemName: "chevron.up")
                                .font(.system(size: 7, weight: .bold))
                        }
                        .font(.system(size: 9, weight: .semibold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Color.white.opacity(0.12)))
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .layoutPriority(1)
                    .accessibilityIdentifier("dashboard.notice.collapse-stack")
                    .accessibilityLabel(AppLocalization.text("收起"))
                    .help(AppLocalization.text("收起"))
                }
                dismissButton {
                    onDismissNotice(notice.id)
                }
            }

            openableBodyRow(for: notice, iconSize: 30)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .frame(
            maxWidth: .infinity,
            minHeight: IslandDashboardLayout.cardHeight,
            maxHeight: IslandDashboardLayout.cardHeight,
            alignment: .topLeading
        )
        .background {
            if isExpandedGroupItem {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white.opacity(0.055))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Color.white.opacity(0.10), lineWidth: 0.5)
                    )
            }
        }
        .help(tooltipText(for: notice))
    }

    private func stackedCard(group: MirroredNotificationInbox.SourceGroup) -> some View {
        let notice = group.latest
        let plateHeight = IslandDashboardLayout.cardHeight - 6
        return ZStack(alignment: .top) {
            if group.count >= 3 {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white.opacity(0.035))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Color.white.opacity(0.08), lineWidth: 0.5)
                    )
                    .frame(height: plateHeight)
                    .padding(.horizontal, 12)
                    .offset(y: 6)
                    .allowsHitTesting(false)
            }
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.white.opacity(0.055))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Color.white.opacity(0.11), lineWidth: 0.5)
                )
                .frame(height: plateHeight)
                .padding(.horizontal, 6)
                .offset(y: 3)
                .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Label(headerTitle(for: notice), systemImage: symbolName(for: notice))
                        .font(.islandMicro(weight: .semibold))
                        .foregroundStyle(Color.zislaInfo)
                        .fitsSingleLine()
                    Spacer(minLength: 4)
                    Button {
                        onToggleStack(group.id)
                    } label: {
                        HStack(spacing: 2) {
                            Text("\(group.count)")
                                .monospacedDigit()
                            Image(systemName: "chevron.down")
                                .font(.system(size: 7, weight: .bold))
                        }
                        .font(.system(size: 9, weight: .semibold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Color.white.opacity(0.14)))
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .layoutPriority(1)
                    .accessibilityIdentifier("dashboard.notice.expand-stack-badge")
                    .accessibilityLabel(AppLocalization.text("展开"))
                    .help(AppLocalization.text("展开"))
                    dismissButton {
                        onDismissGroup(group.id)
                    }
                }

                Button {
                    onToggleStack(group.id)
                } label: {
                    noticeBodyContent(for: notice, iconSize: 28)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("dashboard.notice.expand-stack")
                .accessibilityLabel(AppLocalization.text("展开"))
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, minHeight: plateHeight, maxHeight: plateHeight, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white.opacity(0.085))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Color.white.opacity(0.15), lineWidth: 0.5)
                    )
            )
        }
        .frame(
            maxWidth: .infinity,
            minHeight: IslandDashboardLayout.cardHeight,
            maxHeight: IslandDashboardLayout.cardHeight,
            alignment: .top
        )
        .help(tooltipText(for: notice))
    }

    private func dismissButton(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 9, weight: .semibold))
                .frame(width: 14, height: 14)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .accessibilityIdentifier("dashboard.notice.dismiss")
        .accessibilityLabel(AppLocalization.text("关闭"))
        .help(AppLocalization.text("关闭"))
    }

    @ViewBuilder
    private func openableBodyRow(for notice: IslandNotice, iconSize: CGFloat) -> some View {
        let row = noticeBodyContent(for: notice, iconSize: iconSize)
        if let bundleID = openableAppBundleID(for: notice) {
            Button {
                onOpenApp(bundleID, notice.id)
            } label: {
                row
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("dashboard.notice.open-app")
            .accessibilityLabel(AppLocalization.text("打开 %@", headerTitle(for: notice)))
        } else {
            row
        }
    }

    private func noticeBodyContent(for notice: IslandNotice, iconSize: CGFloat) -> some View {
        let detail = detailText(for: notice)
        return HStack(spacing: 7) {
            MessageAppIcon(
                bundleIdentifier: notice.appBundleIdentifier,
                size: iconSize,
                fallbackSymbolName: symbolName(for: notice)
            )
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: notice.title)
                    .font(.system(size: 10, weight: .semibold))
                    .lineLimit(detail == nil ? 2 : 1)
                    .truncationMode(.tail)
                if let detail {
                    Text(verbatim: detail)
                        .font(.islandMicro())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
    }

    private func symbolName(for notice: IslandNotice) -> String {
        notice.symbolName ?? SystemNotificationMirror.fallbackSymbolName
    }

    private func headerTitle(for notice: IslandNotice) -> String {
        guard let appName = notice.appName?.trimmingCharacters(in: .whitespacesAndNewlines),
              !appName.isEmpty
        else { return AppLocalization.text("系统通知镜像") }
        return appName
    }

    private func detailText(for notice: IslandNotice) -> String? {
        guard let detail = notice.detail?.trimmingCharacters(in: .whitespacesAndNewlines),
              !detail.isEmpty
        else { return nil }
        return detail
    }

    private func openableAppBundleID(for notice: IslandNotice) -> String? {
        guard let bundleID = notice.appBundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines),
              !bundleID.isEmpty
        else { return nil }
        return bundleID
    }

    private func tooltipText(for notice: IslandNotice) -> String {
        [notice.appName, notice.title, detailText(for: notice)]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }
}
