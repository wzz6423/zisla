import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

/// Specialized configuration for player apps with incomplete MediaRemote support.
/// When MediaRemote does not expose capabilities such as favorites or playback modes,
/// this provides supplemental controls via the app's public scripting dictionary or Accessibility API.
struct MediaAppProfile: Sendable {
    let bundleIdentifier: String
    let supportsFavorite: Bool
    let supportsFavoriteStateRead: Bool
    let supportsPlaybackControls: Bool
    let supportsPlaybackModeSet: Bool
    let supportsPlaybackModeCycle: Bool
    let prefersAccessibilityControls: Bool
    let defaultPlaybackMode: NowPlayingPlaybackMode
    let favoriteControl: NowPlayingFavoriteControl
}

struct PlaybackModeCycleResult: Sendable, Equatable {
    let observedMode: NowPlayingPlaybackMode?
    let targetMode: NowPlayingPlaybackMode
}

struct PlaybackModeControlResolution: Sendable, Equatable {
    let mode: NowPlayingPlaybackMode
    let usesCoordinateClick: Bool
}

/// Executes control commands targeting a specific player app.
@MainActor
final class MediaAppSpecialist {
    static let shared = MediaAppSpecialist()
    private var hasRequestedQQMusicAccessibilityAccess = false

    private let profiles: [String: MediaAppProfile] = [
        "com.apple.Music": MediaAppProfile(
            bundleIdentifier: "com.apple.Music",
            supportsFavorite: true,
            supportsFavoriteStateRead: true,
            supportsPlaybackControls: true,
            supportsPlaybackModeSet: true,
            supportsPlaybackModeCycle: false,
            prefersAccessibilityControls: false,
            defaultPlaybackMode: .sequential,
            favoriteControl: .like
        ),
        "com.spotify.client": MediaAppProfile(
            bundleIdentifier: "com.spotify.client",
            supportsFavorite: false,
            supportsFavoriteStateRead: false,
            supportsPlaybackControls: true,
            supportsPlaybackModeSet: false,
            supportsPlaybackModeCycle: false,
            prefersAccessibilityControls: false,
            defaultPlaybackMode: .sequential,
            favoriteControl: .like
        ),
        "com.tencent.QQMusicMac": MediaAppProfile(
            bundleIdentifier: "com.tencent.QQMusicMac",
            supportsFavorite: true,
            supportsFavoriteStateRead: true,
            supportsPlaybackControls: true,
            supportsPlaybackModeSet: false,
            supportsPlaybackModeCycle: true,
            prefersAccessibilityControls: true,
            defaultPlaybackMode: .sequential,
            favoriteControl: .like
        ),
    ]

    private init() {}

    func profile(for bundleIdentifier: String?) -> MediaAppProfile? {
        guard let id = bundleIdentifier else { return nil }
        if let exact = profiles[id] { return exact }
        return profiles.first { id.hasPrefix($0.key) }?.value
    }

    /// Apple Music uses its public scripting dictionary; QQ Music prefers its pressable menu items.
    func toggleFavorite(pid: pid_t?, bundleIdentifier: String?) -> Bool {
        if bundleIdentifier == Self.appleMusicBundleIdentifier {
            return Self.runAppleScript(Self.appleMusicToggleFavoriteScript)
        }
        guard bundleIdentifier == Self.qqMusicBundleIdentifier,
              let pid,
              hasQQMusicAccessibilityAccess()
        else { return false }
        if let item = Self.qqMusicFavoriteMenuItem(pid: pid),
           Self.performPress(on: item, pid: pid) {
            return true
        }
        if let button = Self.qqMusicControlRoots(pid: pid).lazy.compactMap({
               Self.findFavoriteButton(in: $0, depth: 0)
           }).first,
           Self.performPress(on: button, pid: pid) {
            return true
        }
        return false
    }

    func favoriteState(pid: pid_t?, bundleIdentifier: String?) -> Bool? {
        if bundleIdentifier == Self.appleMusicBundleIdentifier {
            return Self.appleMusicFavoriteState()
        }
        return Self.qqMusicFavoriteState(pid: pid, bundleIdentifier: bundleIdentifier)
    }

    nonisolated static func qqMusicFavoriteState(
        pid: pid_t?,
        bundleIdentifier: String?
    ) -> Bool? {
        guard bundleIdentifier == Self.qqMusicBundleIdentifier,
              let pid,
              AXIsProcessTrusted()
        else { return nil }
        if let item = Self.qqMusicFavoriteMenuItem(pid: pid),
           let state = Self.favoriteState(for: Self.accessibilityLabels(of: item)) {
            return state
        }
        return Self.qqMusicControlRoots(pid: pid).lazy.compactMap {
            Self.favoriteState(
                for: Self.accessibilityLabels(of: Self.findFavoriteButton(in: $0, depth: 0))
            )
        }.first
    }

    func playbackMode(pid: pid_t?, bundleIdentifier: String?) -> NowPlayingPlaybackMode? {
        Self.qqMusicPlaybackMode(pid: pid, bundleIdentifier: bundleIdentifier)
    }

    nonisolated static func qqMusicPlaybackMode(
        pid: pid_t?,
        bundleIdentifier: String?
    ) -> NowPlayingPlaybackMode? {
        guard bundleIdentifier == Self.qqMusicBundleIdentifier,
              let pid,
              AXIsProcessTrusted()
        else { return nil }
        return Self.qqMusicPlaybackModeControl(pid: pid)?.mode
    }

    func sendScriptedPlaybackCommand(
        _ command: NowPlayingService.Command,
        bundleIdentifier: String?
    ) -> Bool {
        guard let script = Self.playbackScript(for: command, bundleIdentifier: bundleIdentifier) else { return false }
        return Self.runAppleScript(script)
    }

    func prepareQQMusicPlaybackCommand(
        _ command: NowPlayingService.Command,
        pid: pid_t?,
        bundleIdentifier: String?
    ) -> (@Sendable () -> Bool)? {
        guard bundleIdentifier == Self.qqMusicBundleIdentifier,
              let pid,
              let labels = Self.qqMusicMenuLabels(for: command),
              hasQQMusicAccessibilityAccess()
        else { return nil }
        return {
            if let menuBar = Self.elementAttribute(kAXMenuBarAttribute, of: AXUIElementCreateApplication(pid)),
               let item = Self.findQQMusicMenuItem(in: menuBar, depth: 0, matching: labels),
               Self.performPress(on: item, pid: pid) {
                return true
            }
            guard let button = Self.qqMusicControlRoots(pid: pid).lazy.compactMap({
                Self.findButton(in: $0, depth: 0, matching: labels)
            }).first else { return false }
            return Self.performPress(on: button, pid: pid)
        }
    }

    /// Apple Music's mode property is writable in its public scripting dictionary; other players continue through their own control channels.
    func setPlaybackMode(
        _ mode: NowPlayingPlaybackMode,
        pid _: pid_t?,
        bundleIdentifier: String?
    ) -> Bool? {
        guard bundleIdentifier == Self.appleMusicBundleIdentifier else { return nil }
        return Self.runAppleScript(Self.appleMusicModeScript(for: mode)) ? true : nil
    }

    func prepareQQMusicPlaybackModeCycle(
        pid: pid_t?,
        bundleIdentifier: String?
    ) -> Bool {
        guard bundleIdentifier == Self.qqMusicBundleIdentifier, pid != nil else { return false }
        return hasQQMusicAccessibilityAccess()
    }

    nonisolated static func qqMusicPlaybackModeCycle(
        pid: pid_t?,
        bundleIdentifier: String?,
        currentMode: NowPlayingPlaybackMode?
    ) -> PlaybackModeCycleResult? {
        guard bundleIdentifier == Self.qqMusicBundleIdentifier,
              let pid,
              AXIsProcessTrusted()
        else { return nil }

        guard let match = qqMusicPlaybackModeControl(pid: pid) else { return nil }
        let sourceMode = match.mode
        guard let targetMode = cycleTargetMode(observedMode: sourceMode, fallback: currentMode) else {
            return nil
        }

        guard selectQQMusicPlaybackMode(
            after: sourceMode,
            using: match.element,
            pid: pid,
            usesCoordinateClick: match.usesCoordinateClick
        ) else { return nil }
        return PlaybackModeCycleResult(observedMode: sourceMode, targetMode: targetMode)
    }

    nonisolated static func cycleTargetMode(
        observedMode: NowPlayingPlaybackMode?,
        fallback: NowPlayingPlaybackMode?
    ) -> NowPlayingPlaybackMode? {
        guard let sourceMode = observedMode ?? fallback else { return nil }
        switch sourceMode {
        case .sequential:
            return .repeatOne
        case .repeatOne:
            return .random
        case .random:
            return .sequential
        }
    }

    nonisolated static func playbackModeControlResolution(
        for labels: [String],
        hasPressableTarget: Bool
    ) -> PlaybackModeControlResolution? {
        guard let mode = playbackMode(for: labels) else { return nil }
        return PlaybackModeControlResolution(
            mode: mode,
            usesCoordinateClick: !hasPressableTarget
        )
    }

    // MARK: - CGEvent
    nonisolated private static let appleMusicBundleIdentifier = "com.apple.Music"
    nonisolated private static let qqMusicBundleIdentifier = "com.tencent.QQMusicMac"

    private func hasQQMusicAccessibilityAccess() -> Bool {
        let trusted = AXIsProcessTrusted()
        guard Self.shouldRequestAccessibilityPrompt(
            isTrusted: trusted,
            hasRequestedInCurrentLaunch: hasRequestedQQMusicAccessibilityAccess
        ) else {
            return trusted
        }
        hasRequestedQQMusicAccessibilityAccess = true
        guard let host = WindowPlacement.authorizationPromptHost() else {
            return trusted
        }
        defer {
            host.orderOut(nil)
            host.close()
        }
        let options = [
            "AXTrustedCheckOptionPrompt": true,
        ] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    static func shouldRequestAccessibilityPrompt(
        isTrusted: Bool,
        hasRequestedInCurrentLaunch: Bool
    ) -> Bool {
        !isTrusted && !hasRequestedInCurrentLaunch
    }

    nonisolated private static let favoriteEnabledLabels = [
        "从我喜欢删除", "取消喜欢", "取消收藏", "移除收藏",
    ]
    nonisolated private static let favoriteDisabledLabels = [
        "添加到我喜欢", "添加到喜欢", "添加收藏",
    ]
    nonisolated private static let favoriteGenericDisabledLabels = [
        "收藏", "喜欢歌曲", "喜欢",
    ]
    static let qqMusicFavoriteMenuLabels = [
        "喜欢歌曲", "取消喜欢", "添加到我喜欢", "从我喜欢删除", "喜欢",
    ]

    nonisolated static func favoriteState(for labels: [String]) -> Bool? {
        let normalized = labels.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        if normalized.contains(where: {
            favoriteEnabledLabels.contains($0)
                || ($0.contains("取消") && ($0.contains("喜欢") || $0.contains("收藏")))
        }) {
            return true
        }
        if normalized.contains(where: {
            favoriteDisabledLabels.contains($0)
                || ($0.contains("添加") && ($0.contains("喜欢") || $0.contains("收藏")))
        }) {
            return false
        }
        if normalized.contains(where: { favoriteGenericDisabledLabels.contains($0) }) {
            return false
        }
        return nil
    }

    nonisolated static func playbackMode(for labels: [String]) -> NowPlayingPlaybackMode? {
        labels
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .compactMap { label -> (NowPlayingPlaybackMode, Int)? in
                if label.contains("单曲循环") || label.contains("single repeat") || label.contains("repeat one") {
                    return (.repeatOne, label.contains("播放模式") ? 3 : 2)
                }
                if label.contains("随机") || label.contains("shuffle") || label.contains("random") {
                    return (.random, label.contains("播放模式") ? 3 : 2)
                }
                if label.contains("顺序") || label.contains("列表循环") || label.contains("sequential") || label.contains("order") {
                    return (.sequential, label.contains("播放模式") ? 3 : 2)
                }
                return nil
            }
            .max(by: { $0.1 < $1.1 })?
            .0
    }

    /// Pure coordinate logic: returns the center point of a valid frame; shared by unit tests and click handling.
    nonisolated static func clickPoint(position: CGPoint, size: CGSize) -> CGPoint? {
        guard size.width > 0, size.height > 0,
              position.x.isFinite, position.y.isFinite,
              size.width.isFinite, size.height.isFinite
        else { return nil }
        let point = CGPoint(
            x: position.x + size.width / 2,
            y: position.y + size.height / 2
        )
        return point.x.isFinite && point.y.isFinite ? point : nil
    }

    /// Pure label matching: determines whether accessibility labels point to the playback mode control.
    nonisolated static func matchesPlayModeLabels(_ labels: [String]) -> Bool {
        labels.contains { label in
            let text = label.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return false }
            return playModeKeywords.contains { keyword in
                text.localizedCaseInsensitiveContains(keyword)
            }
        }
    }

    /// Pure label matching: determines whether accessibility labels point to the favorite control.
    static func matchesFavoriteLabels(_ labels: [String]) -> Bool {
        favoriteState(for: labels) != nil
    }

    static func appleMusicModeScript(for mode: NowPlayingPlaybackMode) -> String {
        let commands: String
        switch mode {
        case .sequential:
            commands = """
            set shuffle enabled to false
            set song repeat to off
            """
        case .repeatOne:
            commands = """
            set shuffle enabled to false
            set song repeat to one
            """
        case .random:
            commands = """
            set shuffle enabled to true
            set song repeat to off
            """
        }
        return """
        if application id "com.apple.Music" is running then
            tell application id "com.apple.Music"
                \(commands)
                return true
            end tell
        end if
        return false
        """
    }

    func favoriteAppleMusicTrack() -> Bool {
        Self.runAppleScript("""
        if application id "com.apple.Music" is running then
            tell application id "com.apple.Music"
                if not (exists current track) then return false
                set favorited of current track to true
                return favorited of current track
            end tell
        end if
        return false
        """)
    }

    private static let appleMusicToggleFavoriteScript = """
    if application id "com.apple.Music" is running then
        tell application id "com.apple.Music"
            if not (exists current track) then return false
            set favorited of current track to not (favorited of current track)
            return true
        end tell
    end if
    return false
    """

    private static let appleMusicFavoriteStateScript = """
    if application id "com.apple.Music" is running then
        tell application id "com.apple.Music"
            if not (exists current track) then return ""
            return favorited of current track as text
        end tell
    end if
    return ""
    """

    private static func appleMusicFavoriteState() -> Bool? {
        guard let result = runAppleScriptResult(appleMusicFavoriteStateScript)?.lowercased() else {
            return nil
        }
        switch result.trimmingCharacters(in: .whitespacesAndNewlines) {
        case "true": return true
        case "false": return false
        default: return nil
        }
    }

    private static func playbackScript(
        for command: NowPlayingService.Command,
        bundleIdentifier: String?
    ) -> String? {
        let commandText: String
        switch command {
        case .play: commandText = "play"
        case .pause: commandText = "pause"
        case .togglePlayPause: commandText = "playpause"
        case .previous: commandText = "previous track"
        case .next: commandText = "next track"
        case .likeTrack, .addTrackToWishList, .removeTrackFromWishList: return nil
        }
        let applicationIdentifier: String
        switch bundleIdentifier {
        case appleMusicBundleIdentifier: applicationIdentifier = appleMusicBundleIdentifier
        case "com.spotify.client": applicationIdentifier = "com.spotify.client"
        default: return nil
        }
        return """
        if application id "\(applicationIdentifier)" is running then
            tell application id "\(applicationIdentifier)" to \(commandText)
            return true
        end if
        return false
        """
    }

    private static func runAppleScript(_ source: String) -> Bool {
        runAppleScriptResult(source)?.lowercased() == "true"
    }

    private static func runAppleScriptResult(_ source: String) -> String? {
        guard let script = NSAppleScript(source: source) else { return nil }
        var error: NSDictionary?
        let result = script.executeAndReturnError(&error)
        guard error == nil else { return nil }
        return result.stringValue
    }

    static func qqMusicMenuLabels(for command: NowPlayingService.Command) -> [String]? {
        switch command {
        case .play:
            ["播放", "继续播放"]
        case .pause:
            ["暂停"]
        case .togglePlayPause:
            ["播放", "暂停", "继续播放"]
        case .previous:
            ["上一首", "上一曲", "上一首歌", "上一个"]
        case .next:
            ["下一首", "下一曲", "下一首歌", "下一个"]
        case .likeTrack, .addTrackToWishList, .removeTrackFromWishList:
            nil
        }
    }

    nonisolated static func qqMusicPlaybackModeMenuLabels(after mode: NowPlayingPlaybackMode) -> [String] {
        switch mode {
        case .sequential:
            ["单曲循环"]
        case .repeatOne:
            ["随机播放"]
        case .random:
            ["顺序播放"]
        }
    }

    nonisolated private static func postLeftClick(at point: CGPoint, pid: pid_t, eventTag: Int64? = nil) -> Bool {
        let source = CGEventSource(stateID: .privateState)
        guard
            let down = CGEvent(
                mouseEventSource: source,
                mouseType: .leftMouseDown,
                mouseCursorPosition: point,
                mouseButton: .left
            ),
            let up = CGEvent(
                mouseEventSource: source,
                mouseType: .leftMouseUp,
                mouseCursorPosition: point,
                mouseButton: .left
            )
        else { return false }
        for event in [down, up] {
            if let eventTag {
                event.setIntegerValueField(.mouseEventClickState, value: 1)
                event.setIntegerValueField(.eventSourceUserData, value: eventTag)
            }
            event.postToPid(pid)
        }
        return true
    }

    // MARK: - Accessibility

    nonisolated private static let playModeKeywords = [
        "循环", "随机", "顺序", "播放模式", "repeat", "shuffle",
    ]
    nonisolated private static let maximumAccessibilityDepth = 20
    nonisolated private static let accessibilityTimeout: Float = 0.15

    nonisolated private static func findFavoriteButton(in element: AXUIElement, depth: Int) -> AXUIElement? {
        findFavoriteButtonMatch(in: element, depth: depth)?.element
    }

    nonisolated private static func findFavoriteButtonMatch(
        in element: AXUIElement,
        depth: Int
    ) -> (element: AXUIElement, rank: Int)? {
        guard depth < maximumAccessibilityDepth else { return nil }
        let labels = accessibilityLabels(of: element)
        let currentRank = favoriteLabelRank(labels)
        var best = currentRank > 0 ? (pressableAncestor(of: element) ?? element, currentRank) : nil
        for child in children(of: element) {
            if let match = findFavoriteButtonMatch(in: child, depth: depth + 1) {
                if best == nil || match.rank > best!.1 {
                    best = match
                }
            }
        }
        return best
    }

    nonisolated private static func findPlaybackMode(
        in element: AXUIElement,
        depth: Int,
        maximumDepth: Int = maximumAccessibilityDepth
    ) -> (element: AXUIElement, mode: NowPlayingPlaybackMode, rank: Int, usesCoordinateClick: Bool)? {
        guard depth < maximumDepth else { return nil }
        let labels = accessibilityLabels(of: element)
        var best: (element: AXUIElement, mode: NowPlayingPlaybackMode, rank: Int, usesCoordinateClick: Bool)?
        if playbackMode(for: labels) != nil {
            let pressableTarget = pressableAncestor(of: element)
            if let resolution = playbackModeControlResolution(
                for: labels,
                hasPressableTarget: pressableTarget != nil
            ) {
                best = (
                    pressableTarget ?? element,
                    resolution.mode,
                    playbackModeLabelRank(labels),
                    resolution.usesCoordinateClick
                )
                if best?.rank == 3 { return best }
            }
        }
        for child in children(of: element) {
            if let candidate = findPlaybackMode(
                in: child,
                depth: depth + 1,
                maximumDepth: maximumDepth
            ) {
                if best == nil || candidate.rank > best!.rank {
                    best = candidate
                }
                if best?.rank == 3 { break }
            }
        }
        return best
    }

    nonisolated private static func qqMusicPlaybackModeControl(
        pid: pid_t
    ) -> (element: AXUIElement, mode: NowPlayingPlaybackMode, rank: Int, usesCoordinateClick: Bool)? {
        qqMusicControlRoots(pid: pid)
            .compactMap { findPlaybackMode(in: $0, depth: 0, maximumDepth: 4) }
            .max(by: { $0.rank < $1.rank })
    }

    nonisolated private static func findButton(
        in element: AXUIElement,
        depth: Int,
        matching labels: [String]
    ) -> AXUIElement? {
        guard depth < maximumAccessibilityDepth else { return nil }
        if matchesControlLabels(accessibilityLabels(of: element), expected: labels) {
            return pressableAncestor(of: element) ?? element
        }

        for child in children(of: element) {
            if let match = findButton(in: child, depth: depth + 1, matching: labels) {
                return match
            }
        }
        return nil
    }

    nonisolated private static func children(of element: AXUIElement) -> [AXUIElement] {
        configureAccessibilityTimeout(for: element)
        var childrenRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            element,
            kAXChildrenAttribute as CFString,
            &childrenRef
        ) == .success else { return [] }
        return childrenRef as? [AXUIElement] ?? []
    }

    nonisolated private static func pressableAncestor(of element: AXUIElement) -> AXUIElement? {
        var candidate = element
        for _ in 0..<4 {
            if supportsPress(candidate) { return candidate }

            var parentRef: CFTypeRef?
            guard AXUIElementCopyAttributeValue(
                      candidate,
                      kAXParentAttribute as CFString,
                      &parentRef
                  ) == .success,
                  let parentRef
            else { return nil }
            candidate = unsafeDowncast(parentRef, to: AXUIElement.self)
        }
        return nil
    }

    nonisolated private static func supportsPress(_ element: AXUIElement) -> Bool {
        configureAccessibilityTimeout(for: element)
        var actionsRef: CFArray?
        guard AXUIElementCopyActionNames(element, &actionsRef) == .success,
              let actions = actionsRef as? [String]
        else { return false }
        return actions.contains(kAXPressAction as String)
    }

    enum DailyMixPage: Equatable, Sendable {
        case other(hasRecommendationsTab: Bool)
        case recommendationsCard
        case dailyPlaylist(playLinks: Int, groupSizes: [Int])
    }

    enum DailyMixAction: Equatable, Sendable {
        case wait, selectRecommendations, openCard
        case pressPlay(coordinateFallback: Bool)
    }

    struct DailyMixState: Sendable {
        var lastAction: DailyMixAction?
        var lastAttemptAt: ContinuousClock.Instant?
        var playPressCount = 0

        func shouldScan(at now: ContinuousClock.Instant) -> Bool {
            guard playPressCount > 0, let lastAttemptAt else { return true }
            return playPressCount == 1 && now - lastAttemptAt >= .seconds(2)
        }
    }

    nonisolated static func nextDailyMixAction(
        for page: DailyMixPage, state: inout DailyMixState, now: ContinuousClock.Instant
    ) -> DailyMixAction {
        let action: DailyMixAction
        switch page {
        case .dailyPlaylist(let links, let sizes):
            // A heading can appear before the tracks load. Never use the player bar to resume the old queue.
            guard links == 1, sizes.contains(30) else { return .wait }
            action = .pressPlay(coordinateFallback: state.playPressCount == 1)
        case .recommendationsCard:
            guard state.playPressCount == 0 else { return .wait }
            action = .openCard
        case .other(let hasTab):
            guard hasTab, state.playPressCount == 0, state.lastAction != .openCard else { return .wait }
            action = .selectRecommendations
        }
        if let last = state.lastAttemptAt, state.lastAction == action, now - last < .seconds(2) { return .wait }
        state.lastAttemptAt = now
        state.lastAction = action
        if case .pressPlay = action { state.playPressCount += 1 }
        return action
    }

    enum FavoritesPage: Equatable, Sendable {
        case other(hasFavoritesTab: Bool)
        case favoritesPlaylist(playButtons: Int)
    }

    enum FavoritesAction: Equatable, Sendable {
        case wait, selectFavorites
        case pressPlay(coordinateFallback: Bool)
    }

    nonisolated static func nextFavoritesAction(
        for page: FavoritesPage, state: inout DailyMixState, now: ContinuousClock.Instant
    ) -> FavoritesAction {
        let action: FavoritesAction
        switch page {
        case .favoritesPlaylist(let buttons):
            guard buttons == 1 else { return .wait }
            action = .pressPlay(coordinateFallback: state.playPressCount == 1)
        case .other(let hasTab):
            guard hasTab, state.playPressCount == 0 else { return .wait }
            action = .selectFavorites
        }
        let mapped: DailyMixAction = switch action {
        case .wait: .wait
        case .selectFavorites: .selectRecommendations
        case .pressPlay(let fallback): .pressPlay(coordinateFallback: fallback)
        }
        let isRepeatedAction: Bool = switch (state.lastAction, mapped) {
        case (.pressPlay, .pressPlay): true
        case let (lhs, rhs): lhs == rhs
        }
        if let last = state.lastAttemptAt, isRepeatedAction, now - last < .seconds(2) { return .wait }
        state.lastAttemptAt = now
        state.lastAction = mapped
        if case .pressPlay = action { state.playPressCount += 1 }
        return action
    }

    nonisolated private static func unminimizeWindowIfNeeded(_ window: AXUIElement) {
        var value: CFTypeRef?
        if AXUIElementCopyAttributeValue(window, kAXMinimizedAttribute as CFString, &value) == .success,
           value as? Bool == true {
            _ = AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        }
        _ = AXUIElementPerformAction(window, kAXRaiseAction as CFString)
    }

    // The native sidebar does not expose AXPress. The card and playlist live inside the web area.
    nonisolated static func stepQQMusicDailyMix(pid: pid_t, state: inout DailyMixState, eventTag: Int64) {
        guard !Task.isCancelled, AXIsProcessTrusted() else { return }
        let app = AXUIElementCreateApplication(pid)
        configureAccessibilityTimeout(for: app)
        guard let window = elementAttribute(kAXMainWindowAttribute, of: app)
            ?? elementAttribute(kAXFocusedWindowAttribute, of: app)
            ?? windows(of: app).first
        else { return }
        unminimizeWindowIfNeeded(window)

        func find(
            in root: AXUIElement,
            maxDepth: Int,
            budget: Int,
            where matches: (AXUIElement) -> Bool
        ) -> AXUIElement? {
            var queue: [(element: AXUIElement, depth: Int)] = [(root, 0)]
            var head = 0
            var remaining = budget
            while head < queue.count, remaining > 0, !Task.isCancelled {
                let (node, depth) = queue[head]
                head += 1
                remaining -= 1
                if matches(node) { return node }
                guard depth < maxDepth else { continue }
                for child in children(of: node).prefix(40) {
                    queue.append((child, depth + 1))
                }
            }
            return nil
        }

        func isForeground() -> Bool {
            guard !Task.isCancelled,
                  let focused = elementAttribute(kAXFocusedApplicationAttribute, of: AXUIElementCreateSystemWide())
            else { return false }
            var actual: pid_t = 0
            return AXUIElementGetPid(focused, &actual) == .success && actual == pid
        }

        let web = find(in: window, maxDepth: 5, budget: 320, where: { role(of: $0) == "AXWebArea" })
        let content: [AXUIElement] = web.map { web in
            // QQ Music can expose an empty web area until its loading attributes are queried.
            var ignored: CFTypeRef?
            _ = AXUIElementCopyAttributeValue(web, kAXURLAttribute as CFString, &ignored)
            _ = AXUIElementCopyAttributeValue(web, "AXLoaded" as CFString, &ignored)
            return children(of: web)
        } ?? []

        let title = "每日30首"
        let page: DailyMixPage
        var playButton: AXUIElement?
        var dailyCard: AXUIElement?
        var recommendationsTab: AXUIElement?

        if content.contains(where: { role(of: $0) == "AXHeading" && accessibilityLabels(of: $0).contains(title) }) {
            let playLinks = content.filter {
                role(of: $0) == "AXLink" && accessibilityLabels(of: $0).contains("播放") && supportsPress($0)
            }
            let sizes = content.compactMap { role(of: $0) == "AXGroup" ? children(of: $0).count : nil }
            page = .dailyPlaylist(playLinks: playLinks.count, groupSizes: sizes)
            playButton = playLinks.first
        } else if let web, !content.isEmpty,
                  let label = find(in: web, maxDepth: 7, budget: 480, where: {
                      role(of: $0) == kAXStaticTextRole && accessibilityLabels(of: $0).contains(title)
                  }),
                  let card = pressableAncestor(of: label),
                  role(of: card) == "AXGroup" {
            dailyCard = card
            page = .recommendationsCard
        } else {
            let outline = find(in: window, maxDepth: 4, budget: 160, where: { role(of: $0) == kAXOutlineRole })
            let tab = outline.flatMap {
                find(in: $0, maxDepth: 4, budget: 160, where: { accessibilityLabels(of: $0).contains("推荐") })
            }
            recommendationsTab = tab
            page = .other(hasRecommendationsTab: tab != nil)
        }

        var candidateState = state
        let action = nextDailyMixAction(for: page, state: &candidateState, now: .now)
        let succeeded: Bool
        switch action {
        case .wait:
            return
        case .selectRecommendations:
            guard isForeground(), let tab = recommendationsTab else { return }
            succeeded = postVerifiedClick(on: tab, pid: pid, eventTag: eventTag)
        case .openCard:
            guard isForeground(), let card = dailyCard else { return }
            succeeded = AXUIElementPerformAction(card, kAXPressAction as CFString) == .success
        case .pressPlay(let coordinateFallback):
            guard isForeground(), let button = playButton else { return }
            if !coordinateFallback, AXUIElementPerformAction(button, kAXPressAction as CFString) == .success {
                succeeded = true
            } else {
                succeeded = postVerifiedClick(on: button, pid: pid, eventTag: eventTag)
            }
        }

        if succeeded { state = candidateState }
    }

    nonisolated static func stepQQMusicFavorites(pid: pid_t, state: inout DailyMixState, eventTag: Int64) {
        guard !Task.isCancelled, AXIsProcessTrusted() else { return }
        let app = AXUIElementCreateApplication(pid)
        configureAccessibilityTimeout(for: app)
        guard let window = elementAttribute(kAXMainWindowAttribute, of: app)
            ?? elementAttribute(kAXFocusedWindowAttribute, of: app)
            ?? windows(of: app).first
        else { return }
        unminimizeWindowIfNeeded(window)

        func findAll(
            in root: AXUIElement,
            maxDepth: Int,
            budget: Int,
            skippingRole: String? = nil,
            where matches: (AXUIElement) -> Bool
        ) -> [AXUIElement] {
            var queue: [(element: AXUIElement, depth: Int)] = [(root, 0)]
            var head = 0
            var remaining = budget
            var found: [AXUIElement] = []
            while head < queue.count, remaining > 0, !Task.isCancelled {
                let (node, depth) = queue[head]
                head += 1
                remaining -= 1
                let nodeRole = role(of: node)
                if let skippingRole, nodeRole == skippingRole { continue }
                if matches(node) { found.append(node) }
                guard depth < maxDepth else { continue }
                for child in children(of: node).prefix(40) {
                    queue.append((child, depth + 1))
                }
            }
            return found
        }

        func isForeground() -> Bool {
            guard !Task.isCancelled,
                  let focused = elementAttribute(kAXFocusedApplicationAttribute, of: AXUIElementCreateSystemWide())
            else { return false }
            var actual: pid_t = 0
            return AXUIElementGetPid(focused, &actual) == .success && actual == pid
        }

        func isFavoritesLabel(_ labels: [String]) -> Bool {
            labels.contains {
                let trimmed = $0.trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmed == "我喜欢" || (trimmed.contains("我喜欢")
                    && !trimmed.contains("添加") && !trimmed.contains("删除") && !trimmed.contains("取消"))
            }
        }

        let title = "我喜欢"
        let playAllLabels: Set<String> = ["播放全部", "全部播放"]
        let web = findAll(in: window, maxDepth: 5, budget: 320, where: { role(of: $0) == "AXWebArea" }).first
        let webContent: [AXUIElement] = web.map { web in
            var ignored: CFTypeRef?
            _ = AXUIElementCopyAttributeValue(web, kAXURLAttribute as CFString, &ignored)
            _ = AXUIElementCopyAttributeValue(web, "AXLoaded" as CFString, &ignored)
            return children(of: web)
        } ?? []

        let outline = findAll(in: window, maxDepth: 4, budget: 180, where: { role(of: $0) == kAXOutlineRole }).first
        let favoritesTab = outline.flatMap {
            findAll(in: $0, maxDepth: 5, budget: 240, where: { isFavoritesLabel(accessibilityLabels(of: $0)) }).first
        }

        let page: FavoritesPage
        var playButton: AXUIElement?

        let webHasTitle = web != nil && (
            webContent.contains {
                let r = role(of: $0)
                return (r == "AXHeading" || r == kAXStaticTextRole) && accessibilityLabels(of: $0).contains(title)
            } || !findAll(in: web!, maxDepth: 6, budget: 240, where: {
                let r = role(of: $0)
                return (r == "AXHeading" || r == kAXStaticTextRole) && accessibilityLabels(of: $0).contains(title)
            }).isEmpty
        )
        let webPlayButtons: [AXUIElement] = webHasTitle ? webContent.filter {
            let r = role(of: $0)
            let labels = accessibilityLabels(of: $0)
            return (r == "AXLink" || r == kAXButtonRole)
                && (labels.contains(where: playAllLabels.contains) || labels.contains("播放"))
                && supportsPress($0)
        } : []
        let webAllPlayButtons: [AXUIElement] = webHasTitle && webPlayButtons.isEmpty ? findAll(
            in: web!, maxDepth: 7, budget: 360,
            where: {
                let r = role(of: $0)
                let labels = accessibilityLabels(of: $0)
                return (r == "AXLink" || r == kAXButtonRole) && labels.contains(where: playAllLabels.contains) && supportsPress($0)
            }
        ) : webPlayButtons

        if !webAllPlayButtons.isEmpty {
            page = .favoritesPlaylist(playButtons: webAllPlayButtons.count)
            playButton = webAllPlayButtons.first
        } else {
            // Restrict native fallback to "play all" so it can never toggle the bottom player bar.
            let nativePlayAll = findAll(in: window, maxDepth: 8, budget: 480, skippingRole: kAXOutlineRole, where: {
                role(of: $0) == kAXButtonRole && accessibilityLabels(of: $0).contains(where: playAllLabels.contains)
            })
            let tabSelected: Bool = favoritesTab.map { tab in
                var selectedRef: CFTypeRef?
                if AXUIElementCopyAttributeValue(tab, kAXSelectedAttribute as CFString, &selectedRef) == .success,
                   selectedRef as? Bool == true { return true }
                if let parent = elementAttribute(kAXParentAttribute, of: tab),
                   AXUIElementCopyAttributeValue(parent, kAXSelectedAttribute as CFString, &selectedRef) == .success,
                   selectedRef as? Bool == true { return true }
                return false
            } ?? false
            let nativeHasTitle = tabSelected || !findAll(in: window, maxDepth: 7, budget: 360, skippingRole: kAXOutlineRole, where: {
                let r = role(of: $0)
                return (r == "AXHeading" || r == kAXStaticTextRole) && accessibilityLabels(of: $0).contains(title)
            }).isEmpty
            if nativeHasTitle, !nativePlayAll.isEmpty {
                page = .favoritesPlaylist(playButtons: nativePlayAll.count)
                playButton = nativePlayAll.first
            } else {
                page = .other(hasFavoritesTab: favoritesTab != nil)
            }
        }

        var candidateState = state
        let action = nextFavoritesAction(for: page, state: &candidateState, now: .now)
        let succeeded: Bool
        switch action {
        case .wait:
            return
        case .selectFavorites:
            guard isForeground(), let tab = favoritesTab else { return }
            if supportsPress(tab), AXUIElementPerformAction(tab, kAXPressAction as CFString) == .success {
                succeeded = true
            } else {
                succeeded = postVerifiedClick(on: tab, pid: pid, eventTag: eventTag)
            }
        case .pressPlay(let coordinateFallback):
            guard isForeground(), let button = playButton else { return }
            if !coordinateFallback, supportsPress(button), AXUIElementPerformAction(button, kAXPressAction as CFString) == .success {
                succeeded = true
            } else {
                succeeded = postVerifiedClick(on: button, pid: pid, eventTag: eventTag)
            }
        }

        if succeeded { state = candidateState }
    }

    nonisolated private static func postVerifiedClick(on element: AXUIElement, pid: pid_t, eventTag: Int64) -> Bool {
        guard CGPreflightPostEventAccess(),
              let rect = frame(of: element),
              let point = clickPoint(position: rect.position, size: rect.size)
        else { return false }
        var hit: AXUIElement?
        var hitPID: pid_t = 0
        guard AXUIElementCopyElementAtPosition(
                  AXUIElementCreateSystemWide(),
                  Float(point.x),
                  Float(point.y),
                  &hit
              ) == .success,
              let hit,
              AXUIElementGetPid(hit, &hitPID) == .success,
              hitPID == pid
        else { return false }
        // A sheet or player bar from the same PID may now cover the original control.
        guard CFEqual(hit, element) || elementAttribute(kAXParentAttribute, of: hit).map({ CFEqual($0, element) }) == true,
              !Task.isCancelled else { return false }
        return postLeftClick(at: point, pid: pid, eventTag: eventTag)
    }

    nonisolated static func ensureFavorite(
        read: () -> Bool?, add: () -> Bool,
        sleep: (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) async throws -> Bool {
        try Task.checkCancellation()
        guard let liked = read() else { return false }
        if liked { return true }
        try Task.checkCancellation()
        guard add() else { return false }
        for delay in [100, 250, 500, 900] {
            try await sleep(.milliseconds(delay))
            if read() == true { return true }
        }
        return false
    }

    nonisolated static func favoriteQQMusicTrack(pid: pid_t) async throws -> Bool {
        try await ensureFavorite {
            qqMusicFavoriteState(pid: pid, bundleIdentifier: qqMusicBundleIdentifier)
        } add: {
            guard let item = qqMusicFavoriteMenuItem(pid: pid)
                ?? qqMusicControlRoots(pid: pid).lazy.compactMap({ findFavoriteButton(in: $0, depth: 0) }).first,
                favoriteState(for: accessibilityLabels(of: item)) == false,
                !Task.isCancelled else { return false }
            return AXUIElementPerformAction(item, kAXPressAction as CFString) == .success
        }
    }

    nonisolated static func minimizePlayer(pid: pid_t) async -> Bool {
        let app = AXUIElementCreateApplication(pid)
        let candidates = windows(of: app)
        guard let window = elementAttribute(kAXMainWindowAttribute, of: app)
            ?? elementAttribute(kAXFocusedWindowAttribute, of: app)
            ?? (candidates.count == 1 ? candidates.first : nil) else { return false }
        configureAccessibilityTimeout(for: window)
        func minimized() -> Bool {
            var value: CFTypeRef?
            return AXUIElementCopyAttributeValue(window, kAXMinimizedAttribute as CFString, &value) == .success
                && value as? Bool == true
        }
        if minimized() { return true }
        guard !Task.isCancelled,
              AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanTrue) == .success else { return false }
        for _ in 0..<6 {
            if minimized() { return true }
            if Task.isCancelled { return false }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return minimized()
    }

    // A launch request must never toggle a playing track or click an approximate screen position.
    nonisolated static func pressQQMusicMenuItem(pid: pid_t, labels: [String]) -> Bool {
        guard AXIsProcessTrusted(),
              let bar = elementAttribute(kAXMenuBarAttribute, of: AXUIElementCreateApplication(pid)),
              let item = findQQMusicMenuItem(in: bar, depth: 0, matching: labels, exact: true),
              !Task.isCancelled else { return false }
        return AXUIElementPerformAction(item, kAXPressAction as CFString) == .success
    }

    nonisolated private static func findQQMusicMenuItem(
        in element: AXUIElement,
        depth: Int,
        matching labels: [String],
        exact: Bool = false
    ) -> AXUIElement? {
        guard depth < maximumAccessibilityDepth else { return nil }
        if role(of: element) == kAXMenuItemRole as String, supportsPress(element) {
            let values = accessibilityLabels(of: element)
            if exact ? values.contains(where: labels.contains) : matchesControlLabels(values, expected: labels) {
                return element
            }
        }
        for child in children(of: element) {
            if let match = findQQMusicMenuItem(in: child, depth: depth + 1, matching: labels, exact: exact) {
                return match
            }
        }
        return nil
    }

    nonisolated private static func findQQMusicFavoriteMenuItem(
        in element: AXUIElement,
        depth: Int
    ) -> (element: AXUIElement, rank: Int)? {
        guard depth < maximumAccessibilityDepth else { return nil }
        var best: (element: AXUIElement, rank: Int)?
        if role(of: element) == kAXMenuItemRole as String,
           supportsPress(element) {
            let rank = favoriteLabelRank(accessibilityLabels(of: element))
            if rank > 0 {
                best = (element, rank)
            }
        }
        for child in children(of: element) {
            if let match = findQQMusicFavoriteMenuItem(in: child, depth: depth + 1),
               best == nil || match.rank > best!.rank {
                best = match
            }
        }
        return best
    }

    nonisolated private static func performQQMusicMenuCommand(pid: pid_t, matching labels: [String]) -> Bool {
        guard let item = qqMusicMenuItem(pid: pid, matching: labels) else { return false }
        return performPress(on: item, pid: pid)
    }

    nonisolated private static func qqMusicFavoriteMenuItem(pid: pid_t) -> AXUIElement? {
        guard let menuBar = elementAttribute(
            kAXMenuBarAttribute,
            of: AXUIElementCreateApplication(pid)
        ) else { return nil }
        return findQQMusicFavoriteMenuItem(in: menuBar, depth: 0)?.element
    }

    nonisolated private static func favoriteLabelRank(_ labels: [String]) -> Int {
        let normalized = labels.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        if normalized.contains(where: {
            favoriteEnabledLabels.contains($0)
                || ($0.contains("取消") && ($0.contains("喜欢") || $0.contains("收藏")))
        }) {
            return 3
        }
        if normalized.contains(where: {
            favoriteDisabledLabels.contains($0)
                || ($0.contains("添加") && ($0.contains("喜欢") || $0.contains("收藏")))
        }) {
            return 2
        }
        return normalized.contains(where: { favoriteGenericDisabledLabels.contains($0) }) ? 1 : 0
    }

    nonisolated private static func playbackModeLabelRank(_ labels: [String]) -> Int {
        let normalized = labels.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        guard playbackMode(for: labels) != nil else { return 0 }
        if normalized.contains(where: { $0.contains("播放模式") && $0 != "播放模式" }) {
            return 3
        }
        if normalized.contains(where: { $0.contains("播放模式") }) {
            return 1
        }
        return 2
    }

    nonisolated private static func qqMusicMenuItem(
        pid: pid_t,
        matching labels: [String]
    ) -> AXUIElement? {
        let application = AXUIElementCreateApplication(pid)
        var roots = windows(of: application)
        if let focusedWindow = elementAttribute(kAXFocusedWindowAttribute, of: application) {
            roots.insert(focusedWindow, at: 0)
        }
        if let mainWindow = elementAttribute(kAXMainWindowAttribute, of: application) {
            roots.insert(mainWindow, at: 0)
        }
        if let menuBar = elementAttribute(kAXMenuBarAttribute, of: application) {
            roots.append(menuBar)
        }
        return roots.lazy.compactMap {
            findQQMusicMenuItem(in: $0, depth: 0, matching: labels)
        }.first
    }

    nonisolated private static func selectQQMusicPlaybackMode(
        after sourceMode: NowPlayingPlaybackMode,
        using control: AXUIElement,
        pid: pid_t,
        usesCoordinateClick: Bool
    ) -> Bool {
        let labels = qqMusicPlaybackModeMenuLabels(after: sourceMode)
        if performQQMusicMenuCommand(pid: pid, matching: labels) {
            return true
        }
        guard performPlaybackModeToggle(
            on: control,
            pid: pid,
            usesCoordinateClick: usesCoordinateClick
        ) else { return false }

        for _ in 0..<4 {
            if performQQMusicMenuCommand(pid: pid, matching: labels) {
                return true
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
        return false
    }

    nonisolated private static func role(of element: AXUIElement) -> String? {
        configureAccessibilityTimeout(for: element)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            element,
            kAXRoleAttribute as CFString,
            &value
        ) == .success else { return nil }
        return value as? String
    }

    nonisolated private static func accessibilityLabels(of element: AXUIElement?) -> [String] {
        guard let element else { return [] }
        configureAccessibilityTimeout(for: element)
        let attributes: [CFString] = [
            kAXTitleAttribute as CFString,
            kAXDescriptionAttribute as CFString,
            kAXHelpAttribute as CFString,
            kAXValueAttribute as CFString,
            kAXIdentifierAttribute as CFString,
        ]
        var valuesRef: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(
                  element,
                  attributes as CFArray,
                  [],
                  &valuesRef
              ) == .success,
              let values = valuesRef as? [Any]
        else { return [] }
        return values.compactMap { value in
            guard let text = value as? String else { return nil }
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
    }

    nonisolated private static func frame(of element: AXUIElement) -> (position: CGPoint, size: CGSize)? {
        configureAccessibilityTimeout(for: element)
        var positionRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard
            AXUIElementCopyAttributeValue(
                element,
                kAXPositionAttribute as CFString,
                &positionRef
            ) == .success,
            AXUIElementCopyAttributeValue(
                element,
                kAXSizeAttribute as CFString,
                &sizeRef
            ) == .success,
            let positionValue = positionRef,
            let sizeValue = sizeRef,
            CFGetTypeID(positionValue) == AXValueGetTypeID(),
            CFGetTypeID(sizeValue) == AXValueGetTypeID()
        else { return nil }

        var position = CGPoint.zero
        var size = CGSize.zero
        let axPosition = unsafeDowncast(positionValue, to: AXValue.self)
        let axSize = unsafeDowncast(sizeValue, to: AXValue.self)
        guard AXValueGetValue(axPosition, .cgPoint, &position),
              AXValueGetValue(axSize, .cgSize, &size)
        else { return nil }
        return (position, size)
    }

    nonisolated private static func clickCenter(of element: AXUIElement, pid: pid_t) -> Bool {
        guard let frame = frame(of: element),
              let point = clickPoint(position: frame.position, size: frame.size)
        else { return false }
        return postLeftClick(at: point, pid: pid)
    }

    nonisolated private static func performPress(on element: AXUIElement, pid: pid_t) -> Bool {
        if AXUIElementPerformAction(element, kAXPressAction as CFString) == .success {
            return true
        }
        return clickCenter(of: element, pid: pid)
    }

    nonisolated private static func performPlaybackModeToggle(
        on element: AXUIElement,
        pid: pid_t,
        usesCoordinateClick: Bool
    ) -> Bool {
        if usesCoordinateClick {
            return clickCenter(of: element, pid: pid)
        }
        return AXUIElementPerformAction(element, kAXPressAction as CFString) == .success
            || clickCenter(of: element, pid: pid)
    }

    nonisolated private static func matchesControlLabels(
        _ labels: [String],
        expected: [String]
    ) -> Bool {
        labels.contains { label in
            expected.contains { target in
                label.localizedCaseInsensitiveContains(target)
            }
        }
    }

    nonisolated private static let qqMusicControlBarLabel = "播放控制栏"

    /// The window content area exposes links sharing the player controls' labels, which depth-first search reaches earlier;
    /// only the playback-controls container is a safe search root.
    nonisolated private static func qqMusicControlRoots(pid: pid_t) -> [AXUIElement] {
        let application = AXUIElementCreateApplication(pid)
        var windows: [AXUIElement] = []
        for attribute in [
            kAXFocusedWindowAttribute,
            kAXMainWindowAttribute,
        ] {
            if let window = elementAttribute(attribute, of: application) {
                windows.append(window)
            }
        }
        windows.append(contentsOf: self.windows(of: application))
        return windows.reduce(into: [AXUIElement]()) { roots, window in
            guard !roots.contains(where: { CFEqual($0, window) }) else { return }
            if let controlBar = findControlBar(in: window, depth: 0) {
                roots.append(controlBar)
            }
        }
    }

    nonisolated private static func findControlBar(in element: AXUIElement, depth: Int) -> AXUIElement? {
        guard depth < 6 else { return nil }
        if accessibilityLabels(of: element).contains(where: {
            $0.contains(qqMusicControlBarLabel)
        }) {
            return element
        }
        for child in children(of: element) {
            if let bar = findControlBar(in: child, depth: depth + 1) {
                return bar
            }
        }
        return nil
    }

    nonisolated private static func windows(of element: AXUIElement) -> [AXUIElement] {
        configureAccessibilityTimeout(for: element)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            element,
            kAXWindowsAttribute as CFString,
            &value
        ) == .success else { return [] }
        return value as? [AXUIElement] ?? []
    }

    nonisolated private static func elementAttribute(
        _ attribute: String,
        of element: AXUIElement
    ) -> AXUIElement? {
        configureAccessibilityTimeout(for: element)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
                  element,
                  attribute as CFString,
                  &value
              ) == .success,
              let value else { return nil }
        return unsafeDowncast(value, to: AXUIElement.self)
    }

    nonisolated private static func configureAccessibilityTimeout(for element: AXUIElement) {
        AXUIElementSetMessagingTimeout(element, accessibilityTimeout)
    }
}
