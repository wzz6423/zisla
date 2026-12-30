import AppKit
import Foundation
import ZislaCore
import ZislaKit
import SwiftUI

@MainActor
struct LockScreenOverlayView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var media: NowPlayingService
    @ObservedObject private var pomodoro: PomodoroService
    @ObservedObject private var aiMonitor: AIStateMonitor
    @ObservedObject private var networkBattery: NetworkBatteryMonitor
    @StateObject private var scrubState = MediaScrubState()
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let kind: LockScreenOverlayKind

    init(model: AppModel, kind: LockScreenOverlayKind) {
        _model = ObservedObject(wrappedValue: model)
        _media = ObservedObject(wrappedValue: model.media)
        _pomodoro = ObservedObject(wrappedValue: model.pomodoro)
        _aiMonitor = ObservedObject(wrappedValue: model.aiMonitor)
        _networkBattery = ObservedObject(wrappedValue: model.networkBattery)
        self.kind = kind
    }

    var body: some View {
        switch kind {
        case .header:
            header
        case .status:
            status
        case .player:
            player
        }
    }

    private var header: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let message = model.settingsStore.settings.lockScreenMessage
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let lunar = model.settingsStore.settings.lockScreenShowsLunar
                ? LunarCalendar.components(from: context.date)?.yearMonthDayText
                : nil
            VStack(spacing: 5) {
                if !message.isEmpty {
                    Text(message)
                        .font(.system(size: 17, weight: .medium))
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                }
                if let lunar {
                    Text(AppLocalization.text("农历 %@", lunar))
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.white.opacity(0.78))
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
    }

    private var status: some View {
        let settings = model.settingsStore.settings
        let badges = LockScreenBluetoothBatteryBadge.make(
            enabled: settings.lockScreenShowsBluetoothBatteries,
            devices: networkBattery.devices
        )
        let aiSummary = LockScreenAIStatusSummary.make(
            enabled: settings.lockScreenShowsAIStatus,
            aiProgressEnabled: settings.aiProgressEnabled,
            tasks: aiMonitor.state.tasks
        )
        let hasActivePomodoro = settings.lockScreenShowsPomodoro && pomodoro.phase != .idle
        return VStack(spacing: 8) {
            HStack(spacing: 22) {
                if let battery = model.battery.snapshot {
                    statusItem(
                        symbol: battery.symbolName,
                        text: "\(battery.percentInt)% \(batteryDetail(battery))"
                    )
                }
                if settings.weatherEnabled, let weather = model.weather {
                    statusItem(
                        symbol: weather.condition.symbolName,
                        text: "\(Int(weather.temperature.rounded()))° \(weather.condition.summary)"
                    )
                }
            }

            if !badges.isEmpty {
                bluetoothBatteryRow(badges)
            }

            if hasActivePomodoro || aiSummary != nil {
                HStack(spacing: 10) {
                    if hasActivePomodoro {
                        pomodoroOverlayCard
                    }
                    if let aiSummary {
                        aiStatusOverlayPill(aiSummary)
                    }
                }
            }
        }
        .foregroundStyle(.white.opacity(0.92))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func bluetoothBatteryRow(_ badges: [LockScreenBluetoothBatteryBadge]) -> some View {
        HStack(spacing: 10) {
            ForEach(badges) { badge in
                HStack(spacing: 4) {
                    Image(systemName: badge.symbolName)
                        .font(.system(size: 11, weight: .semibold))
                    Text("\(badge.batteryPercentInt)%")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                    if badge.isCharging {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 9, weight: .semibold))
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(pillBackground)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(badge.name) \(badge.batteryPercentInt)%")
            }
        }
    }

    @ViewBuilder
    private var pomodoroOverlayCard: some View {
        if pomodoro.phase == .running {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                if let summary = LockScreenPomodoroSummary.make(
                    enabled: model.settingsStore.settings.lockScreenShowsPomodoro,
                    engine: pomodoro.engine,
                    at: context.date
                ) {
                    pomodoroCardContent(summary)
                }
            }
        } else if let summary = LockScreenPomodoroSummary.make(
            enabled: model.settingsStore.settings.lockScreenShowsPomodoro,
            engine: pomodoro.engine
        ) {
            pomodoroCardContent(summary)
        }
    }

    private func pomodoroCardContent(_ summary: LockScreenPomodoroSummary) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: summary.symbolName)
                    .font(.system(size: 12, weight: .semibold))
                Text(AppLocalization.string(summary.mode.title, locale: locale))
                    .font(.system(size: 11, weight: .medium))
                Text(summary.clockText)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.2))
                    Capsule()
                        .fill(.white.opacity(0.9))
                        .frame(width: max(0, geo.size.width * summary.progress))
                        .animation(reduceMotion ? nil : .linear(duration: 0.2), value: summary.progress)
                }
            }
            .frame(width: 116, height: 3)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(cardBackground)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary.accessibilityText(locale: locale))
    }

    private func aiStatusOverlayPill(_ summary: LockScreenAIStatusSummary) -> some View {
        let label = summary.labelText(locale: locale)
        return HStack(spacing: 6) {
            AIMascotView(
                identity: AIMascotIdentity(provider: summary.provider, taskID: "", title: ""),
                size: 16
            )
            Text(label)
                .font(.system(size: 11.5, weight: .medium))
                .monospacedDigit()
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .background(pillBackground)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private var player: some View {
        if model.settingsStore.settings.mediaEnabled, let item = media.snapshot {
            let track = MediaScrubTrack(item)
            VStack(spacing: 11) {
                HStack(spacing: 14) {
                    artwork(for: item)
                    VStack(alignment: .leading, spacing: 3) {
                        MarqueeText(
                            Self.titleArtistText(item),
                            font: .system(size: 14, weight: .semibold),
                            textColor: .white
                        )
                        .layoutPriority(2)
                        currentLyrics(item)
                            .layoutPriority(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Spacer(minLength: 0)
                }
                playbackProgress(for: item)
                if item.supportsControls {
                    controls(for: item)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(.white)
            .background(glassBackground)
            .onChange(of: track, initial: true) { _, newValue in
                scrubState.trackDidChange(to: newValue)
            }
        }
    }

    /// Pure frosted-glass card: NSVisualEffectView refracts the lock screen wallpaper with no dark underlay;
    /// top highlight stroke simulates a glass edge. Lower alpha makes the wallpaper bleed through more visibly.
    private var glassBackground: some View {
        Group {
            if reduceTransparency {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.black.opacity(0.84))
            } else {
                VisualEffectBackground(alphaValue: 0.55)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(0.24), location: 0),
                            .init(color: .white.opacity(0.08), location: 0.5),
                            .init(color: .white.opacity(0.03), location: 1),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
        )
    }

    private var pillBackground: some View {
        Capsule(style: .continuous)
            .fill(Color.black.opacity(reduceTransparency ? 0.8 : 0.34))
            .overlay {
                Capsule(style: .continuous)
                    .strokeBorder(.white.opacity(0.18), lineWidth: 0.75)
            }
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(Color.black.opacity(reduceTransparency ? 0.8 : 0.34))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(.white.opacity(0.18), lineWidth: 0.75)
            }
    }

    private func statusItem(symbol: String, text: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
            Text(text)
                .font(.system(size: 14, weight: .medium))
        }
    }

    private func artwork(for item: NowPlayingSnapshot) -> some View {
        Group {
            if let image = MediaArtworkImageCache.image(
                from: item.artworkData,
                fallback: item.sourceIconData
            ) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.75))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.white.opacity(0.12))
            }
        }
        .frame(width: 56, height: 56)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func controls(for item: NowPlayingSnapshot) -> some View {
        HStack(spacing: 18) {
            if item.supportsPlaybackModeControl {
                if item.playbackModeIsApproximate {
                    let playbackMode = item.playbackMode
                    controlButton(
                        symbol: playbackMode?.symbol ?? "arrow.triangle.2.circlepath",
                        isActive: playbackMode != nil && playbackMode != .sequential
                    ) {
                        _ = media.cyclePlaybackMode()
                    }
                    .disabled(media.isCyclingPlaybackMode)
                    .help(playbackMode.map {
                        AppLocalization.text("切换播放模式：%@", AppLocalization.text($0.title))
                    } ?? AppLocalization.text("检测并切换播放模式"))
                } else if let playbackMode = item.playbackMode {
                    PlaybackModeMenu(mode: playbackMode) { mode in
                        _ = media.setPlaybackMode(mode)
                    }
                }
            }
            controlButton(symbol: "backward.fill") {
                _ = media.send(.previous)
            }
            controlButton(
                symbol: item.isPlaying ? "pause.fill" : "play.fill"
            ) {
                _ = media.send(.togglePlayPause)
            }
            controlButton(symbol: "forward.fill") {
                _ = media.send(.next)
            }
            controlButton(
                symbol: item.isFavorite == true ? "heart.fill" : "heart",
                isActive: item.isFavorite == true,
                activeColor: Color(red: 1, green: 106.0 / 255, blue: 106.0 / 255)
            ) {
                _ = media.toggleFavorite()
            }
        }
    }

    /// Merges title and artist into a single "title · artist" line; shows only the title when artist is empty or same as title.
    nonisolated private static func titleArtistText(_ item: NowPlayingSnapshot) -> String {
        MediaTextFormatting.titleArtistText(item)
    }

    /// Current lyrics line, scrolling horizontally when too long (marquee); advances with playback progress.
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

    private func lyricMarquee(_ text: String) -> some View {
        MarqueeText(
            text,
            font: .system(size: 11, weight: .medium),
            textColor: .white.opacity(0.60)
        )
    }

    private func currentLyricText(_ item: NowPlayingSnapshot, date: Date) -> String {
        MediaTextFormatting.lyricLine(
            item,
            lyrics: item.lyrics,
            date: date
        )
    }

    /// Playback progress bar: advances in real time while playing; supports tap or drag to seek.
    @ViewBuilder
    private func playbackProgress(for item: NowPlayingSnapshot) -> some View {
        if let duration = item.duration, duration > 0 {
            if item.isPlaying {
                TimelineView(.periodic(from: .now, by: 0.5)) { context in
                    playbackProgressRow(item, duration: duration, at: context.date)
                }
            } else {
                playbackProgressRow(item, duration: duration, at: .now)
            }
        }
    }

    private func playbackProgressRow(
        _ item: NowPlayingSnapshot,
        duration: Double,
        at date: Date
    ) -> some View {
        let elapsed = min(max(
            scrubState.time
                ?? item.elapsedTime(at: date)
                ?? item.elapsedTime ?? 0,
            0
        ), duration)
        let fraction = duration > 0 ? min(1, max(0, CGFloat(elapsed / duration))) : 0
        return HStack(spacing: 8) {
            Text(timeText(elapsed))
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.55))
                .monospacedDigit()
                .fixedSize()

            GeometryReader { geo in
                let trackHeight: CGFloat = 3
                let thumbDiameter = min(CGFloat(9), geo.size.width)
                let thumbCenter = min(
                    max(thumbDiameter / 2, geo.size.width * fraction),
                    geo.size.width - thumbDiameter / 2
                )
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.white.opacity(0.18))
                        .frame(height: trackHeight)
                    Capsule()
                        .fill(.white.opacity(0.88))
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
                            let track = MediaScrubTrack(item)
                            scrubState.scrubIfNeeded(for: track)
                            let ratio = max(0, min(1, Double(value.location.x / geo.size.width)))
                            scrubState.update(time: ratio * duration, for: track)
                        }
                        .onEnded { value in
                            guard duration > 0, geo.size.width > 0 else { return }
                            let track = MediaScrubTrack(item)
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
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(.white.opacity(0.55))
                .monospacedDigit()
                .fixedSize()
        }
    }

    private func controlButton(
        symbol: String,
        prominent: Bool = false,
        isActive: Bool = false,
        activeColor: Color? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: prominent ? 17 : 13, weight: .semibold))
                .foregroundStyle(isActive ? (activeColor ?? .white) : .white)
                .frame(width: prominent ? 40 : 30, height: prominent ? 40 : 30)
                .background(
                    Circle().fill(
                        prominent
                            ? .white.opacity(0.20)
                            : (isActive ? (activeColor ?? .white).opacity(0.18) : .clear)
                    )
                )
        }
        .buttonStyle(.plain)
        .contentShape(Circle())
    }

    private func batteryDetail(_ battery: BatterySnapshot) -> String {
        BatteryLocalization.detailStatusText(battery, locale: locale)
    }

    private func timeText(_ seconds: Double) -> String {
        let totalSeconds = max(0, Int(seconds.rounded(.down)))
        return String(format: "%d:%02d", totalSeconds / 60, totalSeconds % 60)
    }
}
