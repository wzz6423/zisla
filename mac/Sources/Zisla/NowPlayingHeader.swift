import AppKit
import ZislaCore
import ZislaKit
import SwiftUI

/// Text assembly for title/artist/lyrics, shared by the expanded header, lock screen overlay, and compact detail row.
enum MediaTextFormatting {
    /// Merges title and artist into a single "title · artist" line; shows only the title when artist is empty or same as title.
    nonisolated static func titleArtistText(_ item: NowPlayingSnapshot) -> String {
        let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let artist = item.artist.trimmingCharacters(in: .whitespacesAndNewlines)
        if artist.isEmpty || artist.compare(title, options: .caseInsensitive) == .orderedSame {
            return title
        }
        return "\(title) · \(artist)"
    }

    nonisolated static func backgroundSoundSnapshot(
        for sound: SystemBackgroundSound
    ) -> NowPlayingSnapshot {
        NowPlayingSnapshot(
            title: AppLocalization.text("背景音"),
            artist: AppLocalization.text(sound.title),
            album: nil,
            artworkData: nil,
            duration: nil,
            elapsedTime: nil,
            isPlaying: true,
            supportsControls: false
        )
    }

    /// Uses the program name and cast returned by system MediaRemote, deduplicated for display.
    nonisolated static func videoSecondaryText(_ item: NowPlayingSnapshot) -> String {
        let album = item.album?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let artist = item.artist.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts: [String]
        if album.isEmpty {
            parts = artist.isEmpty ? [] : [artist]
        } else if artist.isEmpty
            || artist.compare(album, options: .caseInsensitive) == .orderedSame {
            parts = [album]
        } else {
            parts = [album, artist]
        }
        guard !parts.isEmpty else { return AppLocalization.text("视频正在播放") }
        return parts.joined(separator: " · ")
    }

    nonisolated static func lyricLine(
        _ item: NowPlayingSnapshot,
        lyrics: SyncedLyrics?,
        date: Date
    ) -> String {
        let elapsed = item.elapsedTime(at: date) ?? 0
        return if let lyrics {
            lyrics.currentLine(at: elapsed) ?? AppLocalization.text("歌词即将开始")
        } else {
            AppLocalization.text("暂无同步歌词")
        }
    }
}

struct MediaSeekControlDescriptor: Equatable {
    let stepSeconds: Int
    let backwardSymbol: String
    let forwardSymbol: String
    let backwardHelp: String
    let forwardHelp: String

    init?(
        item: NowPlayingSnapshot,
        step: MediaSeekStep,
        locale: Locale = AppLocalization.currentLanguage.locale
    ) {
        guard item.supportsSeek,
              let seconds = step.seconds,
              let backwardSymbol = step.backwardSymbol,
              let forwardSymbol = step.forwardSymbol
        else { return nil }
        stepSeconds = seconds
        self.backwardSymbol = backwardSymbol
        self.forwardSymbol = forwardSymbol
        backwardHelp = AppLocalization.format("快退 %ld 秒", locale: locale, [seconds])
        forwardHelp = AppLocalization.format("快进 %ld 秒", locale: locale, [seconds])
    }
}

struct NowPlayingHeader: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var media: NowPlayingService
    @ObservedObject private var aiMonitor: AIStateMonitor
    @ObservedObject private var audioOutput: AudioOutputDeviceService
    @ObservedObject private var backgroundSounds: SystemBackgroundSoundService
    @StateObject private var scrubState = MediaScrubState()
    @Environment(\.locale) private var locale

    init(model: AppModel) {
        _model = ObservedObject(wrappedValue: model)
        _media = ObservedObject(wrappedValue: model.media)
        _aiMonitor = ObservedObject(wrappedValue: model.aiMonitor)
        _audioOutput = ObservedObject(wrappedValue: model.audioOutput)
        _backgroundSounds = ObservedObject(wrappedValue: model.backgroundSounds)
    }

    var body: some View {
        Group {
            if model.settingsStore.settings.mediaEnabled {
                if let item = displayedMusicItem {
                    playingContent(item)
                } else {
                    idleContent
                }
            } else {
                idleContent
            }
        }
        .frame(height: 72)
        .onAppear {
            audioOutput.refresh()
        }
    }

    /// Background sound takes priority in the header so its source and selected sound stay visible.
    private var displayedMusicItem: NowPlayingSnapshot? {
        if backgroundSounds.isPlaying, let sound = backgroundSounds.playingSound {
            return MediaTextFormatting.backgroundSoundSnapshot(for: sound)
        }
        guard let item = media.snapshot else { return nil }
        return item
    }

    private func playingContent(_ item: NowPlayingSnapshot) -> some View {
        let track = MediaScrubTrack(item)
        return Group {
            if model.settingsStore.settings.mediaShowLyricsAndInfo {
                detailedPlayingContent(item)
            } else {
                compactPlayingContent(item)
            }
        }
        .onChange(of: track, initial: true) { _, newValue in
            scrubState.trackDidChange(to: newValue)
        }
    }

    /// Shows lyrics and track info: album art on the left; "title · artist" (top) and lyrics (bottom) stacked to its right;
    /// lyrics sit below the title/artist row and above the progress bar. Waveform and playback controls on the far right.
    /// Title/artist and lyrics scroll horizontally when too long (see `MarqueeText`).
    private func detailedPlayingContent(_ item: NowPlayingSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 10) {
                artwork(item)

                // Title/artist (top) + lyrics (bottom), stacked vertically flush against the right edge of the artwork.
                VStack(alignment: .leading, spacing: 3) {
                    MarqueeText(
                        Self.titleArtistText(item),
                        font: .system(size: 13, weight: .semibold),
                        textColor: .primary
                    )
                    .layoutPriority(2)
                    .help(AppLocalization.text("打开播放软件"))
                    .contentShape(Rectangle())
                    .onTapGesture(perform: openSourceApplication)

                    currentLyrics(item)
                        .layoutPriority(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                waveform(item)

                if item.supportsControls {
                    controls(item)
                }
            }

            progressBar(item)
        }
    }

    /// Playback progress bar: current time on the left, progress in the middle, total duration on the right;
    /// advances in real time while playing, and supports tap or drag to seek.
    private func progressBar(_ item: NowPlayingSnapshot) -> some View {
        let track = MediaScrubTrack(item)
        return TimelineView(.animation(minimumInterval: 0.5, paused: !item.isPlaying)) { context in
            let duration = item.duration ?? 0
            let elapsed = scrubState.time
                ?? item.elapsedTime(at: context.date)
                ?? item.elapsedTime ?? 0
            let fraction = duration > 0 ? min(1, max(0, CGFloat(elapsed / duration))) : 0
            HStack(spacing: 8) {
                Text(timeText(elapsed))
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .fixedSize()

                GeometryReader { geo in
                    // Track fixed at 2pt; container height accommodates the thumb (9pt) and drag gesture, avoiding Capsule being stretched.
                    let trackHeight: CGFloat = 2
                    let thumbDiameter = min(CGFloat(9), geo.size.width)
                    let thumbCenter = min(
                        max(thumbDiameter / 2, geo.size.width * fraction),
                        geo.size.width - thumbDiameter / 2
                    )
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.secondary.opacity(0.25))
                            .frame(height: trackHeight)
                        Capsule()
                            .fill(Color.accentColor)
                            .frame(width: max(0, geo.size.width * fraction), height: trackHeight)
                        if duration > 0, thumbDiameter > 0 {
                            Circle()
                                .fill(.white.opacity(0.96))
                                .overlay(
                                    Circle()
                                        .stroke(.black.opacity(0.34), lineWidth: 1)
                                )
                                .shadow(color: .black.opacity(0.5), radius: 1, y: 0.5)
                                .frame(width: thumbDiameter, height: thumbDiameter)
                                .offset(x: thumbCenter - thumbDiameter / 2)
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0, coordinateSpace: .local)
                            .onChanged { value in
                                guard duration > 0, geo.size.width > 0 else { return }
                                scrubState.scrubIfNeeded(for: track)
                                let ratio = max(0, min(1, Double(value.location.x / geo.size.width)))
                                scrubState.update(time: ratio * duration, for: track)
                            }
                            .onEnded { value in
                                guard duration > 0, geo.size.width > 0 else { return }
                                scrubState.scrubIfNeeded(for: track)
                                let ratio = max(0, min(1, Double(value.location.x / geo.size.width)))
                                scrubState.update(time: ratio * duration, for: track)
                                if let final = scrubState.finish(for: track) {
                                    _ = media.seek(to: final)
                                }
                            }
                    )
                }
                .frame(height: 9)

                Text(timeText(duration))
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .fixedSize()
            }
        }
    }

    /// Compact mode: only album art and waveform (plus playback controls), no title/artist/lyrics;
    /// centered compactly so the middle doesn't leave a large blank gap.
    private func compactPlayingContent(_ item: NowPlayingSnapshot) -> some View {
        HStack(spacing: 10) {
            artwork(item)
            waveform(item)
            if item.supportsControls {
                controls(item)
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }

    @ViewBuilder
    private func waveform(_ item: NowPlayingSnapshot) -> some View {
        if model.settingsStore.settings.mediaVisualizationStyle == .waveform {
            MediaWaveformView(
                artworkData: item.artworkData,
                width: 34,
                height: 28,
                isActive: item.isPlaying && model.isIslandVisible
            )
        }
    }

    private func controls(_ item: NowPlayingSnapshot) -> some View {
        HStack(spacing: 2) {
            if item.supportsPlaybackModeControl {
                if item.playbackModeIsApproximate {
                    let playbackMode = item.playbackMode
                    IconButton(
                        symbol: playbackMode?.symbol ?? "arrow.triangle.2.circlepath",
                        help: playbackMode.map {
                            AppLocalization.text("切换播放模式：%@", AppLocalization.text($0.title))
                        } ?? AppLocalization.text("检测并切换播放模式"),
                        isActive: playbackMode != nil && playbackMode != .sequential,
                        size: .compact
                    ) {
                        _ = media.cyclePlaybackMode()
                    }
                    .disabled(media.isCyclingPlaybackMode)
                } else if item.shuffleMode != nil || item.repeatMode != nil {
                    if let shuffleMode = item.shuffleMode {
                        IconButton(
                            symbol: "shuffle",
                            help: AppLocalization.text(shuffleMode.isEnabled ? "关闭随机播放" : "开启随机播放"),
                            isActive: shuffleMode.isEnabled,
                            size: .compact
                        ) {
                            _ = media.toggleShuffle()
                        }
                    }
                    if let repeatMode = item.repeatMode {
                        IconButton(
                            symbol: repeatMode == .one ? "repeat.1" : "repeat",
                            help: AppLocalization.text(repeatMode.titleKey),
                            isActive: repeatMode != .off,
                            size: .compact
                        ) {
                            _ = media.cycleRepeatMode()
                        }
                    }
                } else if let playbackMode = item.playbackMode {
                    PlaybackModeMenu(mode: playbackMode) { mode in
                        _ = media.setPlaybackMode(mode)
                    }
                }
            }
            if BrowserPlaybackRateSupport.supportsPlaybackRateControl(
                for: item.sourceBundleIdentifier,
                isVideo: item.isVideo,
                reportedRate: item.playbackRate
            ) {
                PlaybackRateMenu(
                    currentRate: item.playbackRate,
                    availableRates: media.availablePlaybackRates,
                    onSelect: { rate in
                        Task {
                            let applied = await media.setPlaybackRate(rate.rawValue)
                            if !applied {
                                model.transientMessage = AppLocalization.text("当前播放器不支持倍速控制")
                            }
                        }
                    }
                )
            }
            if item.favoriteControl != nil {
                IconButton(
                    symbol: item.isFavorite == true ? "heart.fill" : "heart",
                    help: item.isFavorite == true ? AppLocalization.text("取消收藏") : AppLocalization.text("添加收藏"),
                    isActive: item.isFavorite == true,
                    activeColor: Color(red: 1, green: 106.0 / 255, blue: 106.0 / 255),
                    size: .compact
                ) {
                    _ = media.toggleFavorite()
                }
            }
            if !audioOutput.devices.isEmpty {
                AudioOutputDeviceMenu(
                    devices: audioOutput.devices,
                    selectedDeviceID: audioOutput.selectedDeviceID,
                    onPrepare: { audioOutput.refresh() },
                    onSelect: { audioOutput.select($0) }
                )
            }
            let seekControl = MediaSeekControlDescriptor(
                item: item,
                step: model.settingsStore.settings.mediaSeekStep,
                locale: locale
            )
            IconButton(symbol: "backward.fill", help: AppLocalization.text("上一首"), size: .compact) {
                _ = media.send(.previous)
            }
            if let seekControl {
                IconButton(
                    symbol: seekControl.backwardSymbol,
                    help: seekControl.backwardHelp,
                    size: .compact
                ) {
                    _ = media.seek(by: -Double(seekControl.stepSeconds))
                }
            }
            IconButton(
                symbol: item.isPlaying ? "pause.fill" : "play.fill",
                help: item.isPlaying ? AppLocalization.text("暂停") : AppLocalization.text("播放"),
                size: .compact
            ) {
                _ = media.send(.togglePlayPause)
            }
            if let seekControl {
                IconButton(
                    symbol: seekControl.forwardSymbol,
                    help: seekControl.forwardHelp,
                    size: .compact
                ) {
                    _ = media.seek(by: Double(seekControl.stepSeconds))
                }
            }
            IconButton(symbol: "forward.fill", help: AppLocalization.text("下一首"), size: .compact) {
                _ = media.send(.next)
            }
        }
    }

    /// Merges title and artist into a single "title · artist" line; shows only the title when artist is empty or same as title.
    nonisolated private static func titleArtistText(_ item: NowPlayingSnapshot) -> String {
        MediaTextFormatting.titleArtistText(item)
    }

    private func currentLyricText(_ item: NowPlayingSnapshot, date: Date) -> String {
        if item.isVideo {
            return MediaTextFormatting.videoSecondaryText(item)
        }
        return MediaTextFormatting.lyricLine(item, lyrics: item.lyrics, date: date)
    }

    /// Current lyrics line, scrolling horizontally when too long (marquee). Tapping opens the source app.
    /// Advances with playback progress whether or not the island is expanded (scrolls in collapsed state too).
    @ViewBuilder
    private func currentLyrics(_ item: NowPlayingSnapshot) -> some View {
        if item.hasActiveTimedLyrics {
            TimelineView(.periodic(from: .now, by: 0.25)) { context in
                lyricMarquee(currentLyricText(item, date: context.date))
            }
        } else {
            lyricMarquee(currentLyricText(item, date: .now))
        }
    }

    @ViewBuilder
    private func lyricMarquee(_ text: String) -> some View {
        MarqueeText(
            text,
            font: .system(size: 10.5, weight: .medium),
            textColor: .secondary
        )
        .help(AppLocalization.text("打开播放软件"))
        .contentShape(Rectangle())
        .onTapGesture(perform: openSourceApplication)
    }

    private var idleContent: some View {
        HStack(spacing: 12) {
            if let task = activeAITask {
                aiStatusContent(task)
            } else if let weather = model.weather, model.settingsStore.settings.weatherEnabled {
                weatherContent(weather)
            } else {
                HStack(spacing: 8) {
                    Image(systemName: "calendar")
                        .font(.system(size: 15, weight: .semibold))
                    Text(Date.now, format: .dateTime.weekday(.wide).month(.wide).day())
                        .font(.system(size: 12, weight: .semibold))
                }
            }
            Spacer()
            Text(Date.now, format: .dateTime.hour().minute())
                .font(.system(size: 19, weight: .semibold, design: .rounded))
                .monospacedDigit()
        }
    }

    private func aiStatusContent(_ task: AIProgressTask) -> some View {
        HStack(spacing: 8) {
            AIMascotView(
                identity: AIMascotIdentity(provider: task.provider, taskID: task.id, title: task.title),
                size: 30
            )
            VStack(alignment: .leading, spacing: 2) {
                Text(task.title)
                    .font(.system(size: 12, weight: .semibold))
                    .fitsSingleLine()
                if !BuiltInOfficialPlugin.ownsTask(task) {
                    HStack(spacing: 5) {
                        Text("\(task.provider.rawValue.uppercased()) \(statusText(for: task.status))")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(.secondary)
                        if let progress = task.progress {
                            Text("\(Int((progress * 100).rounded()))%")
                                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                if let detail = task.detail, !detail.isEmpty {
                    Text(detail)
                        .font(.islandMicro())
                        .foregroundStyle(.secondary)
                        .fitsSingleLine()
                }
            }
            .layoutPriority(1)
        }
    }

    private var activeAITask: AIProgressTask? {
        guard model.settingsStore.settings.aiProgressEnabled else { return nil }
        return aiMonitor.state.tasks
            .filter(\.status.isActive)
            .sorted { $0.updatedAt > $1.updatedAt }
            .first
    }

    private func statusText(for status: AIProgressStatus) -> String {
        switch status {
        case .queued: "等待运行"
        case .running: "正在运行"
        case .blocked: "等待操作"
        case .error: "遇到错误"
        case .succeeded: "已完成"
        case .failed: "执行失败"
        }
    }

    private func weatherContent(_ weather: WeatherSnapshot) -> some View {
        HStack(spacing: 7) {
            Image(systemName: weather.condition.symbolName)
                .symbolRenderingMode(.multicolor)
                .font(.system(size: 20))
            VStack(alignment: .leading, spacing: 1) {
                Text("\(weather.temperature, specifier: "%.0f")°")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                Text([weather.locationName, weather.condition.summary]
                    .compactMap { $0 }
                    .joined(separator: " · "))
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .fitsSingleLine()
            }
        }
    }

    @ViewBuilder
    private func artwork(_ item: NowPlayingSnapshot) -> some View {
        ZStack(alignment: .bottomTrailing) {
            if let image = MediaArtworkImageCache.image(
                from: item.artworkData,
                fallback: item.sourceIconData
            ) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 54, height: 54)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(red: 0.19, green: 0.22, blue: 0.26))
                    Image(systemName: item.isVideo ? "play.rectangle.fill" : "music.note")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Color(red: 0.54, green: 0.92, blue: 0.68))
                }
                .frame(width: 54, height: 54)
            }

            if MediaArtworkImageCache.image(from: item.artworkData) != nil,
               let icon = MediaArtworkImageCache.image(from: item.sourceIconData) {
                Image(nsImage: icon)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 16, height: 16)
                    .clipShape(RoundedRectangle(cornerRadius: 3.5, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 3.5, style: .continuous)
                            .strokeBorder(Color.black.opacity(0.25), lineWidth: 0.5)
                    )
                    .shadow(color: .black.opacity(0.35), radius: 1.5, y: 0.5)
                    .padding(3)
            }
        }
        .frame(width: 54, height: 54)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .background(alignment: .bottom) {
            if model.settingsStore.settings.mediaVisualizationStyle == .glow {
                MediaArtworkGlow(
                    artworkData: MediaArtworkImageCache.displayData(
                        from: item.artworkData, fallback: item.sourceIconData
                    ),
                    width: 54,
                    height: 54,
                    isActive: item.isPlaying,
                    isVisible: model.isIslandVisible
                )
            }
        }
        .help(AppLocalization.text("打开播放软件"))
        .contentShape(Rectangle())
        .onTapGesture(perform: openSourceApplication)
    }

    private func openSourceApplication() {
        _ = media.openSourceApplication()
    }

    private func timeText(_ seconds: Double) -> String {
        let value = max(0, Int(seconds))
        return String(format: "%d:%02d", value / 60, value % 60)
    }

}

@MainActor
final class MediaScrubState: ObservableObject {
    @Published var time: Double?
    private var currentTrack: MediaScrubTrack?
    private var editingTrack: MediaScrubTrack?
    private var invalidated = false

    func trackDidChange(to track: MediaScrubTrack) {
        guard currentTrack != track else { return }
        currentTrack = track
        time = nil
        if editingTrack != nil { invalidated = true }
    }

    func begin(for track: MediaScrubTrack) {
        editingTrack = track
        invalidated = currentTrack != track
        time = nil
    }

    func scrubIfNeeded(for track: MediaScrubTrack) {
        guard editingTrack == track, !invalidated else {
            begin(for: track)
            return
        }
    }

    func update(time: Double, for track: MediaScrubTrack) {
        guard editingTrack == track, !invalidated else { return }
        self.time = time
    }

    func finish(for track: MediaScrubTrack) -> Double? {
        defer {
            editingTrack = nil
            invalidated = false
            time = nil
        }
        guard editingTrack == track, currentTrack == track, !invalidated else { return nil }
        return time
    }
}

struct MediaScrubTrack: Equatable {
    var title: String
    var artist: String
    var duration: Double?
    var sourceBundleIdentifier: String?
    var sourcePID: pid_t?

    init(_ item: NowPlayingSnapshot) {
        title = item.title
        artist = item.artist
        duration = item.duration
        sourceBundleIdentifier = item.sourceBundleIdentifier
        sourcePID = item.sourcePID
    }
}

struct PlaybackModeMenu: View {
    var mode: NowPlayingPlaybackMode
    var onSelect: (NowPlayingPlaybackMode) -> Void

    var body: some View {
        Menu {
            ForEach(NowPlayingPlaybackMode.allCases, id: \.self) { option in
                Button {
                    onSelect(option)
                } label: {
                    Label(AppLocalization.text(option.title), systemImage: option.symbol)
                }
            }
        } label: {
            IconButtonLabel(symbol: mode.symbol, isActive: mode != .sequential, size: .compact)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(AppLocalization.text("播放模式：%@", AppLocalization.text(mode.title)))
    }
}

struct AudioOutputDeviceMenu: View {
    var devices: [AudioOutputDevice]
    var selectedDeviceID: UInt32?
    var onPrepare: () -> Void
    var onSelect: (AudioOutputDevice) -> Void

    var body: some View {
        Menu {
            ForEach(devices) { device in
                Button {
                    onSelect(device)
                } label: {
                    Label(
                        device.name,
                        systemImage: device.id == selectedDeviceID
                            ? "checkmark"
                            : device.symbolName
                    )
                }
            }
        } label: {
            IconButtonLabel(symbol: "airplayaudio", size: .compact)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(AppLocalization.text("选择播放设备"))
        .onHover { isHovering in
            if isHovering { onPrepare() }
        }
    }
}

extension NowPlayingRepeatMode {
    var titleKey: String {
        switch self {
        case .off: "关闭重复播放"
        case .all: "列表循环"
        case .one: "单曲循环"
        }
    }
}

struct PlaybackRateMenu: View {
    var currentRate: Double?
    var availableRates: [BrowserPlaybackRate] = BrowserPlaybackRate.allCases
    var onSelect: (BrowserPlaybackRate) -> Void
    @Environment(\.locale) private var locale

    var reportedRate: Double? {
        currentRate.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
    }

    var selectedOption: BrowserPlaybackRate? {
        reportedRate.flatMap {
            BrowserPlaybackRateSupport.validatedRate($0, allowedRates: availableRates)
        }
    }

    var displayLabel: String {
        reportedRate.map(BrowserPlaybackRateSupport.formatDisplayLabel)
            ?? BrowserPlaybackRate.x1.displayLabel
    }

    var isNonDefaultRate: Bool {
        guard let reportedRate else { return false }
        return abs(reportedRate - 1.0) > 0.001
    }

    var body: some View {
        Menu {
            ForEach(availableRates) { rate in
                Button {
                    onSelect(rate)
                } label: {
                    Label(
                        rate.displayLabel,
                        systemImage: selectedOption == rate ? "checkmark" : "gauge.medium"
                    )
                }
            }
        } label: {
            Text(displayLabel)
                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(isNonDefaultRate ? Color.accentColor : Color.primary)
                .padding(.horizontal, 6)
                .frame(height: 24)
                .background(
                    Capsule(style: .continuous)
                        .fill(isNonDefaultRate ? Color.accentColor.opacity(0.16) : Color.fillControl)
                )
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(AppLocalization.format("播放倍速：%@", locale: locale, [displayLabel]))
    }
}

extension NowPlayingPlaybackMode {
    var title: String {
        switch self {
        case .sequential: "顺序播放"
        case .repeatOne: "单曲循环"
        case .random: "随机播放"
        }
    }

    var symbol: String {
        switch self {
        case .sequential: "list.number"
        case .repeatOne: "repeat.1"
        case .random: "shuffle"
        }
    }
}
