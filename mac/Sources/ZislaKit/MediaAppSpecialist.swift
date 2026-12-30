import AppKit
import ApplicationServices
import CoreGraphics
import Darwin
import Foundation
import OSLog
import ScreenCaptureKit
import Vision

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
    nonisolated private static let logger = Logger(subsystem: "dev.wzz.zisla", category: "MediaAppSpecialist")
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

    /// Runs static AppleScript off the main actor with a bounded timeout via `osascript` on stdin.
    nonisolated static func executeStaticAppleScriptAsync(_ source: String) async -> Bool {
        guard let input = source.data(using: .utf8) else { return false }
        let output = try? await AIAgentProcessRunner.run(
            executableURL: URL(fileURLWithPath: "/usr/bin/osascript"),
            arguments: ["-"],
            standardInput: input,
            timeout: 5
        )
        guard let output, !output.didTimeout, output.status == 0 else { return false }
        let result = String(data: output.standardOutput, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        return result == "true"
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

    nonisolated static func qqMusicMenuLabels(for command: NowPlayingService.Command) -> [String]? {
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

    nonisolated static func qqMusicWindowID(
        pid: pid_t,
        frame: CGRect,
        windows: [[String: Any]]
    ) -> CGWindowID? {
        for window in windows {
            guard (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == pid,
                  (window[kCGWindowLayer as String] as? NSNumber)?.intValue == 0,
                  ((window[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 0) > 0.01,
                  let rawBounds = window[kCGWindowBounds as String] as? NSDictionary,
                  CGRect(dictionaryRepresentation: rawBounds) == frame,
                  let number = window[kCGWindowNumber as String] as? NSNumber,
                  number.intValue > 0 else { continue }
            return CGWindowID(number.uint32Value)
        }
        return nil
    }

    nonisolated private static func postBackgroundLeftClick(
        at point: CGPoint,
        pid: pid_t,
        frame: CGRect,
        eventTag: Int64
    ) -> Bool {
        guard frame.contains(point),
              CGPreflightPostEventAccess(),
              let windows = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]],
              let windowID = qqMusicWindowID(pid: pid, frame: frame, windows: windows) else { return false }
        return postQQMusicWindowClick(at: point, pid: pid, windowID: windowID, frame: frame, eventTag: eventTag)
    }

    nonisolated static func postQQMusicWindowClick(
        at point: CGPoint,
        pid: pid_t,
        windowID: CGWindowID,
        frame: CGRect,
        eventTag: Int64,
        hasAccess: () -> Bool = CGPreflightPostEventAccess,
        setWindowLocation: (CGEvent, CGPoint) -> Bool = bindWindowLocation,
        cursorPosition: () -> CGPoint? = { CGEvent(source: nil)?.location },
        postEvent: (CGEvent, pid_t) -> Void = { $0.postToPid($1) }
    ) -> Bool {
        guard frame.contains(point), pid > 0, windowID > 0, hasAccess(),
              let cursorPosition = cursorPosition() else { return false }
        let source = CGEventSource(stateID: .privateState)
        guard let down = CGEvent(
                  mouseEventSource: source,
                  mouseType: .leftMouseDown,
                  mouseCursorPosition: cursorPosition,
                  mouseButton: .left
              ),
              let up = CGEvent(
                  mouseEventSource: source,
                  mouseType: .leftMouseUp,
                  mouseCursorPosition: cursorPosition,
                  mouseButton: .left
              )
        else { return false }
        for event in [down, up] {
            event.flags = []
            event.setIntegerValueField(.eventSourceUserData, value: eventTag)
            for field: UInt32 in [51, 91, 92] {
                event.setIntegerValueField(CGEventField(rawValue: field)!, value: Int64(windowID))
            }
            guard setWindowLocation(event, CGPoint(x: point.x - frame.minX, y: point.y - frame.minY)) else { return false }
        }
        down.setIntegerValueField(.mouseEventClickState, value: 1)
        up.setIntegerValueField(.mouseEventClickState, value: 1)
        postEvent(down, pid)
        Thread.sleep(forTimeInterval: 0.015)
        let cancelled = Task.isCancelled
        postEvent(up, pid)
        return !cancelled
    }

    nonisolated private static func bindWindowLocation(_ event: CGEvent, _ point: CGPoint) -> Bool {
        guard let handle = dlopen(nil, RTLD_LAZY) else { return false }
        defer { dlclose(handle) }
        guard let symbol = dlsym(handle, "CGEventSetWindowLocation") else { return false }
        typealias Setter = @convention(c) (CGEvent, CGPoint) -> Void
        unsafeBitCast(symbol, to: Setter.self)(event, point)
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
        var lastDiagnosticSignature: String?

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

    nonisolated static func isQQMusicPlayAllLabel(_ labels: [String]) -> Bool {
        let prefixes = ["播放全部", "全部播放"]
        let allowedSuffixStarts: Set<Character> = ["(", "（", "[", "【", "·"]
        return labels.contains { raw in
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            for prefix in prefixes where trimmed.hasPrefix(prefix) {
                if trimmed == prefix { return true }
                guard let next = trimmed.dropFirst(prefix.count).first else { return true }
                if next.isWhitespace || next.isNumber || allowedSuffixStarts.contains(next) {
                    return true
                }
            }
            return false
        }
    }

    nonisolated static func qqMusicFavoritesLabelRank(_ labels: [String]) -> Int {
        var best = 0
        for raw in labels {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            // QQ Music 11.11.1 exposes the sidebar count in AXValue. Bare "喜欢" is a track action.
            if trimmed == "我喜欢" || trimmed.wholeMatch(of: /喜欢\s*[·•]\s*[0-9]+/) != nil { return 2 }
            if trimmed.contains("我喜欢"),
               !trimmed.contains("添加"),
               !trimmed.contains("删除"),
               !trimmed.contains("取消"),
               !trimmed.contains("移除") {
                best = max(best, 1)
            }
        }
        return best
    }

    nonisolated static func isAllowedParentHitRole(_ role: String?) -> Bool {
        guard let role else { return false }
        let disallowed: Set<String> = [
            kAXWindowRole, kAXApplicationRole, kAXSheetRole,
            "AXDialog", "AXPopover", kAXMenuRole, kAXMenuBarRole,
            "AXScrollArea", "AXSplitGroup",
        ]
        return !disallowed.contains(role)
    }

    nonisolated static func acceptsWindowHitForTarget(_ role: String?, targetIsDescendant: Bool, isControlBar: Bool) -> Bool {
        role == kAXWindowRole && targetIsDescendant && !isControlBar
    }

    nonisolated static func selectPrimaryWindowIndex(
        from windows: [(rect: CGRect?, isMain: Bool, isFocused: Bool, isStandard: Bool)]
    ) -> Int? {
        guard !windows.isEmpty else { return nil }
        func isValid(_ rect: CGRect?) -> Bool {
            guard let rect else { return false }
            return rect.width >= 400 && rect.height >= 300
        }
        func area(_ rect: CGRect?) -> CGFloat {
            guard let rect else { return 0 }
            return max(0, rect.width) * max(0, rect.height)
        }
        if let index = windows.firstIndex(where: { $0.isMain && isValid($0.rect) }) {
            return index
        }
        if let index = windows.firstIndex(where: { $0.isFocused && isValid($0.rect) }) {
            return index
        }
        if let index = windows.enumerated()
            .filter({ $0.element.isStandard && isValid($0.element.rect) })
            .max(by: { area($0.element.rect) < area($1.element.rect) })?.offset {
            return index
        }
        if let index = windows.enumerated()
            .filter({ isValid($0.element.rect) })
            .max(by: { area($0.element.rect) < area($1.element.rect) })?.offset {
            return index
        }
        if let index = windows.firstIndex(where: \.isMain) {
            return index
        }
        if let index = windows.firstIndex(where: \.isFocused) {
            return index
        }
        return 0
    }

    nonisolated static func deduplicateClickTargets<T>(
        _ candidates: [(element: T, center: CGPoint, priority: Int)],
        threshold: CGFloat = 24
    ) -> [T] {
        let sorted = candidates.enumerated().sorted { lhs, rhs in
            if lhs.element.priority != rhs.element.priority {
                return lhs.element.priority > rhs.element.priority
            }
            return lhs.offset < rhs.offset
        }
        var kept: [(element: T, center: CGPoint)] = []
        for entry in sorted {
            let center = entry.element.center
            let overlaps = kept.contains { existing in
                max(abs(center.x - existing.center.x), abs(center.y - existing.center.y)) <= threshold
            }
            if !overlaps {
                kept.append((entry.element.element, center))
            }
        }
        return kept.map(\.element)
    }

    nonisolated private static func qqMusicPrimaryWindow(of app: AXUIElement) -> AXUIElement? {
        var elements: [AXUIElement] = []
        var flags: [(isMain: Bool, isFocused: Bool)] = []
        func register(_ window: AXUIElement, isMain: Bool = false, isFocused: Bool = false) {
            if let existing = elements.firstIndex(where: { CFEqual($0, window) }) {
                flags[existing].isMain = flags[existing].isMain || isMain
                flags[existing].isFocused = flags[existing].isFocused || isFocused
            } else {
                elements.append(window)
                flags.append((isMain, isFocused))
            }
        }
        if let main = elementAttribute(kAXMainWindowAttribute, of: app) {
            register(main, isMain: true)
        }
        if let focused = elementAttribute(kAXFocusedWindowAttribute, of: app) {
            register(focused, isFocused: true)
        }
        for window in windows(of: app) {
            register(window)
        }
        let descriptors: [(rect: CGRect?, isMain: Bool, isFocused: Bool, isStandard: Bool)] =
            zip(elements, flags).map { window, flag in
                let rect = frame(of: window).map { CGRect(origin: $0.position, size: $0.size) }
                var subroleRef: CFTypeRef?
                let isStandard = AXUIElementCopyAttributeValue(
                    window, kAXSubroleAttribute as CFString, &subroleRef
                ) == .success && (subroleRef as? String) == kAXStandardWindowSubrole
                return (rect, flag.isMain, flag.isFocused, isStandard)
            }
        guard let index = selectPrimaryWindowIndex(from: descriptors) else { return nil }
        return elements[index]
    }

    nonisolated private static func isDescendant(
        _ child: AXUIElement,
        of ancestor: AXUIElement,
        maxHops: Int
    ) -> Bool {
        var current = child
        for _ in 0..<maxHops {
            guard let parent = elementAttribute(kAXParentAttribute, of: current) else { return false }
            if CFEqual(parent, ancestor) { return true }
            current = parent
        }
        return false
    }

    // The native sidebar does not expose AXPress. The card and playlist live inside the web area.
    nonisolated static func stepQQMusicDailyMix(pid: pid_t, state: inout DailyMixState, eventTag: Int64) {
        guard !Task.isCancelled, AXIsProcessTrusted() else { return }
        let app = AXUIElementCreateApplication(pid)
        configureAccessibilityTimeout(for: app)
        guard let window = qqMusicPrimaryWindow(of: app) else { return }
        func find(
            in root: AXUIElement,
            maxDepth: Int,
            budget: Int,
            skippingRoles: Set<String> = [],
            where matches: (AXUIElement) -> Bool
        ) -> AXUIElement? {
            var queue: [(element: AXUIElement, depth: Int)] = [(root, 0)]
            var head = 0
            var remaining = budget
            while head < queue.count, remaining > 0, !Task.isCancelled {
                let (node, depth) = queue[head]
                head += 1
                remaining -= 1
                if !skippingRoles.isEmpty, let nodeRole = role(of: node), skippingRoles.contains(nodeRole) {
                    continue
                }
                if matches(node) { return node }
                guard depth < maxDepth else { continue }
                for child in children(of: node).prefix(40) {
                    queue.append((child, depth + 1))
                }
            }
            return nil
        }

        func canControl() -> Bool {
            !Task.isCancelled && NSRunningApplication(processIdentifier: pid)?.isTerminated == false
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
            let outline = find(
                in: window,
                maxDepth: 4,
                budget: 160,
                skippingRoles: ["AXWebArea"],
                where: { role(of: $0) == kAXOutlineRole }
            )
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
            guard canControl(), let tab = recommendationsTab else { return }
            succeeded = postVerifiedClick(on: tab, pid: pid, eventTag: eventTag)
        case .openCard:
            guard canControl(), let card = dailyCard else { return }
            succeeded = AXUIElementPerformAction(card, kAXPressAction as CFString) == .success
        case .pressPlay(let coordinateFallback):
            guard canControl(), let button = playButton else { return }
            if !coordinateFallback, AXUIElementPerformAction(button, kAXPressAction as CFString) == .success {
                succeeded = true
            } else {
                succeeded = postVerifiedClick(on: button, pid: pid, eventTag: eventTag)
            }
        }

        if succeeded { state = candidateState }
    }

    struct OCRTextObservation: Sendable, Equatable {
        let text: String
        let boundingBox: CGRect
    }

    nonisolated static func screenPoint(
        forVisionBoundingBox box: CGRect,
        inScreenCropRect cropRect: CGRect
    ) -> CGPoint {
        CGPoint(
            x: cropRect.minX + box.midX * cropRect.width,
            y: cropRect.minY + (1.0 - box.midY) * cropRect.height
        )
    }

    nonisolated static func pixelCropRect(
        forScreenRect targetRect: CGRect,
        inWindowFrame windowFrame: CGRect,
        imageWidth: Int,
        imageHeight: Int
    ) -> CGRect? {
        guard imageWidth > 0, imageHeight > 0,
              windowFrame.width > 0, windowFrame.height > 0
        else { return nil }
        let clipped = targetRect.intersection(windowFrame)
        guard !clipped.isNull, !clipped.isEmpty else { return nil }
        let scaleX = CGFloat(imageWidth) / windowFrame.width
        let scaleY = CGFloat(imageHeight) / windowFrame.height
        let minX = max(0, min(CGFloat(imageWidth), ((clipped.minX - windowFrame.minX) * scaleX).rounded(.down)))
        let minY = max(0, min(CGFloat(imageHeight), ((clipped.minY - windowFrame.minY) * scaleY).rounded(.down)))
        let maxX = max(minX, min(CGFloat(imageWidth), ((clipped.maxX - windowFrame.minX) * scaleX).rounded(.up)))
        let maxY = max(minY, min(CGFloat(imageHeight), ((clipped.maxY - windowFrame.minY) * scaleY).rounded(.up)))
        let rect = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
        guard rect.width >= 8, rect.height >= 8 else { return nil }
        return rect
    }

    nonisolated static func selectQQMusicFavoritesOCRPoint(
        observations: [OCRTextObservation],
        cropRect: CGRect
    ) -> CGPoint? {
        observations
            .compactMap { observation -> (rank: Int, point: CGPoint)? in
                let rank = qqMusicFavoritesLabelRank([observation.text])
                guard rank > 0 else { return nil }
                return (rank, screenPoint(forVisionBoundingBox: observation.boundingBox, inScreenCropRect: cropRect))
            }
            .min { lhs, rhs in
                if lhs.rank != rhs.rank { return lhs.rank > rhs.rank }
                return lhs.point.y < rhs.point.y
            }?
            .point
    }

    nonisolated static func selectQQMusicPlayAllOCRPoint(
        observations: [OCRTextObservation],
        cropRect: CGRect,
        hasFavoritesTitle: Bool
    ) -> CGPoint? {
        let hasTitle = hasFavoritesTitle || observations.contains { qqMusicFavoritesLabelRank([$0.text]) > 0 }
        guard hasTitle else { return nil }
        return observations
            .compactMap { observation -> (priority: Int, point: CGPoint)? in
                let trimmed = observation.text.trimmingCharacters(in: .whitespacesAndNewlines)
                let priority: Int
                if isQQMusicPlayAllLabel([observation.text]) {
                    priority = 2
                } else if trimmed == "播放" {
                    priority = 1
                } else {
                    return nil
                }
                return (priority, screenPoint(forVisionBoundingBox: observation.boundingBox, inScreenCropRect: cropRect))
            }
            .min { lhs, rhs in
                if lhs.priority != rhs.priority { return lhs.priority > rhs.priority }
                return lhs.point.y < rhs.point.y
            }?
            .point
    }

    nonisolated private static func captureQQMusicWindowImage(
        pid: pid_t,
        expectedRect: CGRect?
    ) async -> (image: CGImage, frame: CGRect)? {
        guard CGPreflightScreenCaptureAccess(), !Task.isCancelled else { return nil }
        guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false),
              !Task.isCancelled
        else { return nil }
        let candidates = content.windows.filter {
            $0.owningApplication?.processID == pid
                && $0.windowLayer == 0
                && $0.frame.width >= 400
                && $0.frame.height >= 300
        }
        let selected: SCWindow? = if let expectedRect {
            candidates.min { lhs, rhs in
                let ld = abs(lhs.frame.minX - expectedRect.minX)
                    + abs(lhs.frame.minY - expectedRect.minY)
                    + abs(lhs.frame.width - expectedRect.width)
                    + abs(lhs.frame.height - expectedRect.height)
                let rd = abs(rhs.frame.minX - expectedRect.minX)
                    + abs(rhs.frame.minY - expectedRect.minY)
                    + abs(rhs.frame.width - expectedRect.width)
                    + abs(rhs.frame.height - expectedRect.height)
                return ld < rd
            }
        } else {
            candidates.max { ($0.frame.width * $0.frame.height) < ($1.frame.width * $1.frame.height) }
        }
        guard let scWindow = selected else { return nil }
        let filter = SCContentFilter(desktopIndependentWindow: scWindow)
        let config = SCStreamConfiguration()
        config.ignoreShadowsSingleWindow = true
        config.showsCursor = false
        config.capturesAudio = false
        let scale = min(2.0, max(1.0, CGFloat(filter.pointPixelScale)))
        config.width = max(1, Int((scWindow.frame.width * scale).rounded()))
        config.height = max(1, Int((scWindow.frame.height * scale).rounded()))
        guard let image = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config),
              !Task.isCancelled
        else { return nil }
        return (image, scWindow.frame)
    }

    nonisolated private static func recognizeText(
        in windowImage: CGImage,
        windowFrame: CGRect,
        screenCropRect: CGRect
    ) -> [OCRTextObservation] {
        guard let pixelRect = pixelCropRect(
                  forScreenRect: screenCropRect,
                  inWindowFrame: windowFrame,
                  imageWidth: windowImage.width,
                  imageHeight: windowImage.height
              ),
              let cropped = windowImage.cropping(to: pixelRect)
        else { return [] }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]
        request.usesLanguageCorrection = false
        let handler = VNImageRequestHandler(cgImage: cropped, options: [:])
        guard (try? handler.perform([request])) != nil,
              let results = request.results
        else { return [] }
        return results.compactMap { observation in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            let trimmed = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            return OCRTextObservation(text: trimmed, boundingBox: observation.boundingBox)
        }
    }

    nonisolated private static func verifyOCRHitPoint(_ point: CGPoint, pid: pid_t) -> AXUIElement? {
        var hit: AXUIElement?
        var hitPID: pid_t = 0
        guard AXUIElementCopyElementAtPosition(
                  AXUIElementCreateApplication(pid),
                  Float(point.x),
                  Float(point.y),
                  &hit
              ) == .success,
              let hit,
              AXUIElementGetPid(hit, &hitPID) == .success,
              hitPID == pid
        else {
            let hitRole = hit.flatMap(role(of:)) ?? "nil"
            Self.logger.notice("verifyOCRHitPoint failed hitPID=\(hitPID, privacy: .public) expectedPID=\(pid, privacy: .public) hitRole=\(hitRole, privacy: .public)")
            return nil
        }
        if accessibilityLabels(of: hit).contains(where: { $0.contains(qqMusicControlBarLabel) }) {
            let hitRole = role(of: hit) ?? "nil"
            Self.logger.notice("verifyOCRHitPoint rejected=controlBar hitPID=\(hitPID, privacy: .public) expectedPID=\(pid, privacy: .public) hitRole=\(hitRole, privacy: .public)")
            return nil
        }
        return hit
    }

    nonisolated static func stepQQMusicFavorites(pid: pid_t, state: inout DailyMixState, eventTag: Int64) async {
        let scanStart = ContinuousClock.now
        guard !Task.isCancelled, AXIsProcessTrusted() else { return }
        let app = AXUIElementCreateApplication(pid)
        configureAccessibilityTimeout(for: app)
        guard let window = qqMusicPrimaryWindow(of: app) else {
            let signature = "noWindow"
            if state.lastDiagnosticSignature != signature {
                state.lastDiagnosticSignature = signature
                Self.logger.notice("favorites skipped=noWindow")
            }
            return
        }
        let windowRect = frame(of: window).map { CGRect(origin: $0.position, size: $0.size) }

        func elapsedMs() -> Int {
            let duration = scanStart.duration(to: .now)
            return Int(duration.components.seconds * 1_000 + duration.components.attoseconds / 1_000_000_000_000_000)
        }

        func findFirst(
            in root: AXUIElement,
            maxDepth: Int,
            budget: Int,
            skippingRoles: Set<String> = [],
            where matches: (AXUIElement, String?) -> Bool
        ) -> AXUIElement? {
            var queue: [(element: AXUIElement, depth: Int)] = [(root, 0)]
            var head = 0
            var remaining = budget
            while head < queue.count, remaining > 0, !Task.isCancelled {
                let (node, depth) = queue[head]
                head += 1
                remaining -= 1
                let nodeRole = role(of: node)
                if let nodeRole, skippingRoles.contains(nodeRole) { continue }
                if matches(node, nodeRole) { return node }
                guard depth < maxDepth else { continue }
                for child in children(of: node).prefix(40) {
                    queue.append((child, depth + 1))
                }
            }
            return nil
        }

        func canControl() -> Bool {
            !Task.isCancelled && NSRunningApplication(processIdentifier: pid)?.isTerminated == false
        }

        let outlineSkipRoles: Set<String> = [
            "AXWebArea", kAXTableRole, kAXMenuBarRole, kAXToolbarRole, kAXScrollBarRole, "AXImage",
        ]
        var fallbackOutline: AXUIElement?
        let outline = findFirst(in: window, maxDepth: 6, budget: 140, skippingRoles: outlineSkipRoles) { node, nodeRole in
            guard nodeRole == kAXOutlineRole else { return false }
            if fallbackOutline == nil { fallbackOutline = node }
            guard let windowRect, let rect = frame(of: node) else { return true }
            return rect.size.width < windowRect.width * 0.5
        } ?? fallbackOutline
        let outlineRect = outline.flatMap { frame(of: $0).map { CGRect(origin: $0.position, size: $0.size) } }
        var controlBarRect: CGRect?

        let rowLabelRoles: Set<String> = [
            kAXStaticTextRole, kAXTextFieldRole, "AXCell", kAXRowRole, kAXButtonRole, kAXGroupRole, "AXHeading", kAXMenuButtonRole, kAXUnknownRole,
        ]
        let nativeLabelRoles: Set<String> = [
            kAXGroupRole, kAXStaticTextRole, kAXTextFieldRole, "AXHeading", kAXButtonRole, "AXLink", kAXMenuButtonRole, kAXUnknownRole,
        ]
        let clickableRoles: Set<String> = [
            kAXButtonRole, "AXLink", kAXGroupRole, kAXStaticTextRole, kAXMenuButtonRole, kAXUnknownRole,
        ]

        func isPointInContentArea(_ point: CGPoint) -> Bool {
            if let windowRect, !windowRect.contains(point) { return false }
            if let outlineRect, outlineRect.contains(point) { return false }
            if let controlBarRect, controlBarRect.contains(point) { return false }
            return true
        }

        func visiblePlayCandidates(from nodes: [AXUIElement]) -> [AXUIElement] {
            var raw: [(element: AXUIElement, center: CGPoint, priority: Int)] = []
            for node in nodes {
                let roleName = role(of: node) ?? ""
                let candidate: AXUIElement
                let priority: Int
                if roleName == kAXButtonRole || roleName == "AXLink" {
                    candidate = node
                    priority = 3
                } else if let ancestor = pressableAncestor(of: node),
                          !accessibilityLabels(of: ancestor).contains(where: { $0.contains(qqMusicControlBarLabel) }),
                          let ancestorFrame = frame(of: ancestor),
                          ancestorFrame.size.width <= 360, ancestorFrame.size.height <= 120 {
                    candidate = ancestor
                    priority = 3
                } else if roleName == kAXGroupRole {
                    candidate = node
                    priority = 2
                } else {
                    candidate = node
                    priority = 1
                }
                guard let rect = frame(of: candidate),
                      rect.size.width >= 16, rect.size.height >= 10,
                      rect.size.width <= 360, rect.size.height <= 120,
                      let center = clickPoint(position: rect.position, size: rect.size),
                      isPointInContentArea(center),
                      verifyHitPoint(on: candidate, container: nil, pid: pid) != nil
                else { continue }
                raw.append((candidate, center, priority))
            }
            return deduplicateClickTargets(raw)
        }

        func isSelectedInOutline(_ start: AXUIElement) -> Bool {
            var current: AXUIElement? = start
            for _ in 0..<4 {
                guard let node = current, role(of: node) != kAXOutlineRole else { return false }
                var selectedRef: CFTypeRef?
                if AXUIElementCopyAttributeValue(node, kAXSelectedAttribute as CFString, &selectedRef) == .success,
                   selectedRef as? Bool == true {
                    return true
                }
                current = elementAttribute(kAXParentAttribute, of: node)
            }
            return false
        }

        // QQ Music 11.11.1 renders Favorites natively as LoveSongListVC / SongListClassicTabVC with
        // setAccessibilityElement:YES on NSTextField and SVGKImageTextButton, exposing them as AXUnknown.
        let nativeSkipRoles: Set<String> = [
            kAXOutlineRole, kAXTableRole, "AXWebArea", kAXMenuBarRole, kAXToolbarRole, kAXScrollBarRole, "AXImage",
        ]
        var nativeTitleNodes: [AXUIElement] = []
        var nativePlayMatches: [AXUIElement] = []
        do {
            var queue: [(element: AXUIElement, depth: Int)] = [(window, 0)]
            var head = 0
            var remaining = 320
            while head < queue.count, remaining > 0, !Task.isCancelled {
                let (node, depth) = queue[head]
                head += 1
                remaining -= 1
                let nodeRole = role(of: node)
                if let nodeRole, nativeSkipRoles.contains(nodeRole) { continue }
                if let nodeRole, nativeLabelRoles.contains(nodeRole) {
                    let labels = accessibilityLabels(of: node)
                    if labels.contains(where: { $0.contains(qqMusicControlBarLabel) }) {
                        if controlBarRect == nil {
                            controlBarRect = frame(of: node).map { CGRect(origin: $0.position, size: $0.size) }
                        }
                        continue
                    }
                    if (nodeRole == "AXHeading" || nodeRole == kAXStaticTextRole || nodeRole == kAXUnknownRole),
                       qqMusicFavoritesLabelRank(labels) > 0 {
                        nativeTitleNodes.append(node)
                    }
                    if clickableRoles.contains(nodeRole), isQQMusicPlayAllLabel(labels) {
                        nativePlayMatches.append(node)
                    }
                }
                guard depth < 12 else { continue }
                for child in children(of: node).prefix(40) {
                    queue.append((child, depth + 1))
                }
            }
        }
        let nativeTitleFound = nativeTitleNodes.contains { node in
            guard let rect = frame(of: node),
                  let center = clickPoint(position: rect.position, size: rect.size) else { return true }
            return isPointInContentArea(center)
        }
        var nativePlayCandidates = nativeTitleFound ? visiblePlayCandidates(from: nativePlayMatches) : []

        var rowCount = 0
        var favoritesItem: (row: AXUIElement?, element: AXUIElement)?
        var favoritesClickPoint: CGPoint?
        var tabSelected = false
        var webPlayCandidates: [AXUIElement] = []
        var ocrPlayPoint: CGPoint?
        var cachedWindowCapture: (image: CGImage, frame: CGRect)?
        var attemptedWindowCapture = false
        var usedSidebarOCR = false
        var usedPlayOCR = false

        func ensureWindowCapture() async -> (image: CGImage, frame: CGRect)? {
            if !attemptedWindowCapture {
                attemptedWindowCapture = true
                cachedWindowCapture = await captureQQMusicWindowImage(pid: pid, expectedRect: windowRect)
            }
            return cachedWindowCapture
        }

        // Fast-path directly to Play All when Favorites title and button are already visible via AX.
        if nativePlayCandidates.isEmpty {
            func findFavoritesInRows(_ rawRows: [AXUIElement]) -> (row: AXUIElement?, element: AXUIElement)? {
                var fallback: (row: AXUIElement?, element: AXUIElement)?
                for row in rawRows.prefix(40) {
                    guard !Task.isCancelled else { break }
                    var partialMatch: AXUIElement?
                    let exactMatch = findFirst(in: row, maxDepth: 4, budget: 18, skippingRoles: ["AXImage"]) { node, nodeRole in
                        guard let nodeRole, rowLabelRoles.contains(nodeRole) else { return false }
                        let rank = qqMusicFavoritesLabelRank(accessibilityLabels(of: node))
                        if rank == 2 { return true }
                        if rank == 1, partialMatch == nil { partialMatch = node }
                        return false
                    }
                    if let exactMatch {
                        return (role(of: row) == kAXRowRole ? row : nil, exactMatch)
                    }
                    if fallback == nil, let partialMatch {
                        fallback = (role(of: row) == kAXRowRole ? row : nil, partialMatch)
                    }
                }
                return fallback
            }

            // Read AXVisibleRows / AXRows directly so AXColumn duplicates cannot exhaust the walk budget.
            if let outline {
                var visibleRef: CFTypeRef?
                var rowsRef: CFTypeRef?
                let visibleRows: [AXUIElement] = if AXUIElementCopyAttributeValue(outline, kAXVisibleRowsAttribute as CFString, &visibleRef) == .success,
                                                    let rows = visibleRef as? [AXUIElement] {
                    rows
                } else {
                    []
                }
                let allRows: [AXUIElement] = if AXUIElementCopyAttributeValue(outline, kAXRowsAttribute as CFString, &rowsRef) == .success,
                                                let rows = rowsRef as? [AXUIElement] {
                    rows
                } else {
                    []
                }
                if !visibleRows.isEmpty {
                    rowCount = visibleRows.count
                    favoritesItem = findFavoritesInRows(visibleRows)
                    if favoritesItem == nil, allRows.count != visibleRows.count, !allRows.isEmpty {
                        rowCount = allRows.count
                        favoritesItem = findFavoritesInRows(allRows)
                    }
                } else if !allRows.isEmpty {
                    rowCount = allRows.count
                    favoritesItem = findFavoritesInRows(allRows)
                } else {
                    let kids = children(of: outline)
                    let onlyRows = kids.filter { role(of: $0) == kAXRowRole }
                    let rawRows = onlyRows.isEmpty ? kids : onlyRows
                    rowCount = rawRows.count
                    favoritesItem = findFavoritesInRows(rawRows)
                }
            }

            if favoritesItem == nil {
                let sidebarSkipRoles: Set<String> = [
                    "AXWebArea", kAXMenuBarRole, kAXToolbarRole, kAXScrollBarRole, "AXImage",
                ]
                var partialSidebar: AXUIElement?
                var queue: [(element: AXUIElement, depth: Int)] = [(window, 0)]
                var head = 0
                var remaining = 120
                while head < queue.count, remaining > 0, !Task.isCancelled {
                    let (node, depth) = queue[head]
                    head += 1
                    remaining -= 1
                    let nodeRole = role(of: node)
                    if let nodeRole, sidebarSkipRoles.contains(nodeRole) { continue }
                    if let nodeRole, nativeLabelRoles.contains(nodeRole) {
                        let labels = accessibilityLabels(of: node)
                        if labels.contains(where: { $0.contains(qqMusicControlBarLabel) }) {
                            if controlBarRect == nil {
                                controlBarRect = frame(of: node).map { CGRect(origin: $0.position, size: $0.size) }
                            }
                            continue
                        }
                        let rank = qqMusicFavoritesLabelRank(labels)
                        if rank > 0 {
                            let isLeftSide: Bool = {
                                guard let windowRect,
                                      let rect = frame(of: node),
                                      let center = clickPoint(position: rect.position, size: rect.size)
                                else { return windowRect == nil }
                                return center.x < windowRect.minX + windowRect.width * 0.35
                            }()
                            if isLeftSide {
                                if rank == 2 {
                                    favoritesItem = (nil, node)
                                    break
                                }
                                if partialSidebar == nil { partialSidebar = node }
                            }
                        }
                    }
                    guard depth < 6 else { continue }
                    for child in children(of: node).prefix(40) {
                        queue.append((child, depth + 1))
                    }
                }
                if favoritesItem == nil, let partialSidebar {
                    favoritesItem = (nil, partialSidebar)
                }
            }

            tabSelected = favoritesItem.map { item in
                (item.row.map(isSelectedInOutline) ?? false) || isSelectedInOutline(item.element)
            } ?? false

            if favoritesItem == nil, let capture = await ensureWindowCapture() {
                let rawSidebarCrop = outlineRect ?? CGRect(
                    x: capture.frame.minX,
                    y: capture.frame.minY,
                    width: capture.frame.width * 0.28,
                    height: capture.frame.height
                )
                let sidebarCrop = rawSidebarCrop.intersection(capture.frame)
                if !sidebarCrop.isNull, !sidebarCrop.isEmpty {
                    let observations = recognizeText(in: capture.image, windowFrame: capture.frame, screenCropRect: sidebarCrop)
                    if let point = selectQQMusicFavoritesOCRPoint(observations: observations, cropRect: sidebarCrop),
                       let hit = verifyOCRHitPoint(point, pid: pid) {
                        favoritesClickPoint = point
                        usedSidebarOCR = true
                        tabSelected = tabSelected || isSelectedInOutline(hit)
                    }
                }
            }

            if tabSelected, !nativeTitleFound, nativePlayCandidates.isEmpty {
                nativePlayCandidates = visiblePlayCandidates(from: nativePlayMatches)
            }

            if nativePlayCandidates.isEmpty, (favoritesItem == nil && favoritesClickPoint == nil) || tabSelected {
                let webSkipRoles: Set<String> = [kAXOutlineRole, kAXTableRole, kAXMenuBarRole, kAXToolbarRole]
                let web = findFirst(in: window, maxDepth: 5, budget: 100, skippingRoles: webSkipRoles) { node, nodeRole in
                    guard nodeRole == "AXWebArea" else { return false }
                    guard let rect = frame(of: node),
                          let center = clickPoint(position: rect.position, size: rect.size) else { return true }
                    return windowRect.map { $0.contains(center) } ?? true
                }
                if let web {
                    var ignored: CFTypeRef?
                    _ = AXUIElementCopyAttributeValue(web, kAXURLAttribute as CFString, &ignored)
                    _ = AXUIElementCopyAttributeValue(web, "AXLoaded" as CFString, &ignored)
                    var webHasTitle = false
                    var webMatches: [AXUIElement] = []
                    var queue: [(element: AXUIElement, depth: Int)] = [(web, 0)]
                    var head = 0
                    var remaining = 140
                    let webClickableRoles: Set<String> = ["AXLink", kAXButtonRole, kAXGroupRole, kAXStaticTextRole]
                    while head < queue.count, remaining > 0, !Task.isCancelled {
                        let (node, depth) = queue[head]
                        head += 1
                        remaining -= 1
                        let nodeRole = role(of: node)
                        if let nodeRole, nativeLabelRoles.contains(nodeRole) {
                            let labels = accessibilityLabels(of: node)
                            if (nodeRole == "AXHeading" || nodeRole == kAXStaticTextRole),
                               qqMusicFavoritesLabelRank(labels) > 0 {
                                webHasTitle = true
                            }
                            if webClickableRoles.contains(nodeRole),
                               isQQMusicPlayAllLabel(labels) || (depth == 1 && (nodeRole == "AXLink" || nodeRole == kAXButtonRole) && labels.contains("播放") && supportsPress(node)) {
                                webMatches.append(node)
                            }
                        }
                        guard depth < 5 else { continue }
                        for child in children(of: node).prefix(40) {
                            queue.append((child, depth + 1))
                        }
                    }
                    if webHasTitle {
                        webPlayCandidates = visiblePlayCandidates(from: webMatches)
                    }
                }
            }

            if nativePlayCandidates.isEmpty,
               webPlayCandidates.isEmpty,
               tabSelected || nativeTitleFound || state.lastAction == .selectRecommendations,
               let capture = await ensureWindowCapture() {
                let leftX = outlineRect?.maxX ?? (capture.frame.minX + capture.frame.width * 0.22)
                let topY = capture.frame.minY + 40
                let bottomLimit = controlBarRect?.minY ?? (capture.frame.maxY - 80)
                let headerRect = CGRect(
                    x: leftX,
                    y: topY,
                    width: max(0, capture.frame.maxX - leftX),
                    height: min(340, max(0, bottomLimit - topY))
                ).intersection(capture.frame)
                if !headerRect.isNull, !headerRect.isEmpty {
                    let observations = recognizeText(in: capture.image, windowFrame: capture.frame, screenCropRect: headerRect)
                    if let point = selectQQMusicPlayAllOCRPoint(
                           observations: observations,
                           cropRect: headerRect,
                           hasFavoritesTitle: tabSelected || nativeTitleFound
                       ),
                       isPointInContentArea(point),
                       verifyOCRHitPoint(point, pid: pid) != nil {
                        ocrPlayPoint = point
                        usedPlayOCR = true
                    }
                }
            }
        }

        let nativeHasTitle = tabSelected || nativeTitleFound
        let hasFavoritesTab = favoritesItem != nil || favoritesClickPoint != nil
        let playCandidates = nativePlayCandidates.isEmpty ? webPlayCandidates : nativePlayCandidates
        let playButtonCount = !playCandidates.isEmpty ? playCandidates.count : (ocrPlayPoint != nil ? 1 : 0)
        let page: FavoritesPage
        let playButton: AXUIElement?
        if playButtonCount > 0 {
            page = .favoritesPlaylist(playButtons: playButtonCount)
            playButton = playCandidates.first
        } else {
            page = .other(hasFavoritesTab: hasFavoritesTab)
            playButton = nil
        }

        var candidateState = state
        let action = nextFavoritesAction(for: page, state: &candidateState, now: .now)
        let screenCaptured = cachedWindowCapture != nil
        let signature = "\(outline != nil)|\(rowCount)|\(hasFavoritesTab)|\(tabSelected)|\(nativeHasTitle)|\(nativePlayCandidates.count)|\(webPlayCandidates.count)|\(screenCaptured)|\(usedSidebarOCR)|\(usedPlayOCR)|\(action)"
        var menuFallback = false

        func logDiagnostics(succeeded: Bool?, skipped: String? = nil) {
            let ms = elapsedMs()
            let shouldLog = action != .wait || skipped != nil || state.lastDiagnosticSignature != signature
            state.lastDiagnosticSignature = signature
            guard shouldLog else { return }
            let actionName = String(describing: action)
            if let skipped {
                Self.logger.notice("favorites outlineFound=\(outline != nil, privacy: .public) rowCount=\(rowCount, privacy: .public) tabFound=\(hasFavoritesTab, privacy: .public) tabSelected=\(tabSelected, privacy: .public) nativeHasTitle=\(nativeHasTitle, privacy: .public) nativeCount=\(nativePlayCandidates.count, privacy: .public) webCount=\(webPlayCandidates.count, privacy: .public) screenCapture=\(screenCaptured, privacy: .public) sidebarOCR=\(usedSidebarOCR, privacy: .public) playOCR=\(usedPlayOCR, privacy: .public) action=\(actionName, privacy: .public) skipped=\(skipped, privacy: .public) elapsedMs=\(ms, privacy: .public)")
            } else {
                let succeededValue = succeeded ?? false
                Self.logger.notice("favorites outlineFound=\(outline != nil, privacy: .public) rowCount=\(rowCount, privacy: .public) tabFound=\(hasFavoritesTab, privacy: .public) tabSelected=\(tabSelected, privacy: .public) nativeHasTitle=\(nativeHasTitle, privacy: .public) nativeCount=\(nativePlayCandidates.count, privacy: .public) webCount=\(webPlayCandidates.count, privacy: .public) screenCapture=\(screenCaptured, privacy: .public) sidebarOCR=\(usedSidebarOCR, privacy: .public) playOCR=\(usedPlayOCR, privacy: .public) action=\(actionName, privacy: .public) menuFallback=\(menuFallback, privacy: .public) succeeded=\(succeededValue, privacy: .public) elapsedMs=\(ms, privacy: .public)")
            }
        }

        let succeeded: Bool
        switch action {
        case .wait:
            logDiagnostics(succeeded: nil)
            return
        case .selectFavorites:
            guard canControl() else {
                logDiagnostics(succeeded: nil, skipped: "notForegroundOrNoTab")
                return
            }
            if let item = favoritesItem {
                let row = item.row ?? qqMusicSidebarRow(around: item.element)
                let clicked = await postVerifiedForegroundClick(
                    on: row ?? item.element, pid: pid, eventTag: eventTag
                )
                if let row, !isSelectedInOutline(row) {
                    succeeded = pressQQMusicSidebarRow(row, eventTag: eventTag) || clicked
                } else {
                    succeeded = clicked
                }
            } else if let point = favoritesClickPoint {
                guard CGPreflightPostEventAccess(), verifyOCRHitPoint(point, pid: pid) != nil else {
                    logDiagnostics(succeeded: nil, skipped: "ocrHitFailedOrNoPostAccess")
                    return
                }
                guard let windowRect else { return }
                succeeded = await postQQMusicForegroundClick(
                    at: point, windowFrame: windowRect, pid: pid, eventTag: eventTag
                )
            } else {
                logDiagnostics(succeeded: nil, skipped: "notForegroundOrNoTab")
                return
            }
        case .pressPlay:
            guard canControl() else {
                logDiagnostics(succeeded: nil, skipped: "notForegroundOrNoButton")
                return
            }
            let wasPlaying = AudioPlaybackMonitor.isPlayingAudio(pid: pid)
            if let button = playButton {
                succeeded = await postVerifiedForegroundClick(
                    on: button, pid: pid, eventTag: eventTag
                )
            } else if let point = ocrPlayPoint {
                guard CGPreflightPostEventAccess(), verifyOCRHitPoint(point, pid: pid) != nil else {
                    logDiagnostics(succeeded: nil, skipped: "ocrHitFailedOrNoPostAccess")
                    return
                }
                guard let windowRect else { return }
                succeeded = await postQQMusicForegroundClick(
                    at: point, windowFrame: windowRect, pid: pid, eventTag: eventTag
                )
            } else {
                logDiagnostics(succeeded: nil, skipped: "notForegroundOrNoButton")
                return
            }
            if !wasPlaying {
                for _ in 0..<15 where !Task.isCancelled && !AudioPlaybackMonitor.isPlayingAudio(pid: pid) {
                    try? await Task.sleep(for: .milliseconds(100))
                }
                if !AudioPlaybackMonitor.isPlayingAudio(pid: pid),
                   let labels = Self.qqMusicMenuLabels(for: .play) {
                    menuFallback = pressQQMusicMenuItem(pid: pid, labels: labels)
                }
            }
        }

        logDiagnostics(succeeded: succeeded || menuFallback)
        if succeeded || menuFallback { state = candidateState }
    }

    nonisolated static func postQQMusicForegroundClick(
        at point: CGPoint, windowFrame: CGRect, eventTag: Int64,
        hasAccess: () -> Bool = CGPreflightPostEventAccess,
        cursorPosition: () -> CGPoint? = { CGEvent(source: nil)?.location },
        warpCursor: (CGPoint) -> Bool = { CGWarpMouseCursorPosition($0) == .success },
        postEvent: (CGEvent) -> Void = { $0.post(tap: .cghidEventTap) },
        wait: (TimeInterval) -> Void = { Thread.sleep(forTimeInterval: $0) }
    ) -> Bool {
        guard windowFrame.contains(point), hasAccess(), let previousPoint = cursorPosition(),
              let source = CGEventSource(stateID: .privateState),
              let move = CGEvent(mouseEventSource: source, mouseType: .mouseMoved,
                                 mouseCursorPosition: point, mouseButton: .left),
              let down = CGEvent(mouseEventSource: source, mouseType: .leftMouseDown,
                                 mouseCursorPosition: point, mouseButton: .left),
              let up = CGEvent(mouseEventSource: source, mouseType: .leftMouseUp,
                               mouseCursorPosition: point, mouseButton: .left) else { return false }
        for event in [move, down, up] {
            event.flags = []
            event.setIntegerValueField(.eventSourceUserData, value: eventTag)
        }
        down.setIntegerValueField(.mouseEventClickState, value: 1)
        up.setIntegerValueField(.mouseEventClickState, value: 1)
        guard warpCursor(point) else { return false }
        postEvent(move)
        wait(0.015)
        postEvent(down)
        wait(0.015)
        postEvent(up)
        wait(0.03)
        let cursorRestored = warpCursor(previousPoint)
        if cursorRestored {
            Self.logger.notice("foregroundClick sent=true cursorRestored=true")
        } else {
            Self.logger.error("QQ Music foreground click could not restore the cursor")
        }
        if previousPoint != point,
           let restore = CGEvent(mouseEventSource: source, mouseType: .mouseMoved,
                                 mouseCursorPosition: previousPoint, mouseButton: .left) {
            restore.setIntegerValueField(.eventSourceUserData, value: eventTag)
            postEvent(restore)
        }
        return true
    }

    nonisolated static func qqMusicSidebarRow(around element: AXUIElement) -> AXUIElement? {
        var current: AXUIElement? = element
        for _ in 0..<8 {
            guard let node = current else { return nil }
            if role(of: node) == kAXRowRole { return node }
            current = elementAttribute(kAXParentAttribute, of: node)
        }
        return nil
    }

    nonisolated private static func pressQQMusicSidebarRow(_ row: AXUIElement, eventTag: Int64) -> Bool {
        var pid: pid_t = 0
        guard role(of: row) == kAXRowRole, AXUIElementGetPid(row, &pid) == .success, pid > 0 else { return false }
        var current: AXUIElement? = row
        var selectionRoot: AXUIElement?
        for _ in 0..<6 {
            guard let node = current else { break }
            if role(of: node) == kAXTableRole || role(of: node) == kAXOutlineRole {
                selectionRoot = node
                break
            }
            current = elementAttribute(kAXParentAttribute, of: node)
        }
        if let selectionRoot {
            _ = AXUIElementSetAttributeValue(selectionRoot, kAXFocusedAttribute as CFString, kCFBooleanTrue)
            _ = AXUIElementSetAttributeValue(row, kAXSelectedAttribute as CFString, kCFBooleanTrue)
            _ = AXUIElementSetAttributeValue(selectionRoot, kAXSelectedRowsAttribute as CFString, [row] as CFArray)
        }
        for action in [kAXPressAction as String, "AXSelect", "AXConfirm"] {
            guard !Task.isCancelled else { return false }
            if AXUIElementPerformAction(row, action as CFString) == .success { return true }
        }
        guard CGPreflightPostEventAccess(),
              let source = CGEventSource(stateID: .privateState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: 36, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: 36, keyDown: false) else { return false }
        for event in [down, up] {
            event.flags = []
            event.setIntegerValueField(.eventSourceUserData, value: eventTag)
            event.postToPid(pid)
        }
        return true
    }

    nonisolated private static func postQQMusicForegroundClick(
        at point: CGPoint, windowFrame: CGRect, pid: pid_t, eventTag: Int64
    ) async -> Bool {
        let previousFrontmostPID = await MainActor.run { NSWorkspace.shared.frontmostApplication?.processIdentifier }
        let wasFrontmost = previousFrontmostPID == pid
        guard await MainActor.run(body: {
            guard let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated else { return false }
            return app.isActive || app.activate(options: [])
        }) else { return false }
        if !wasFrontmost { try? await Task.sleep(for: .milliseconds(80)) }
        guard !Task.isCancelled, await MainActor.run(body: {
            NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
        }) else { return false }
        let clicked = postQQMusicForegroundClick(at: point, windowFrame: windowFrame, eventTag: eventTag)
        if previousFrontmostPID != pid {
            try? await Task.sleep(for: .milliseconds(45))
            await MainActor.run { restoreFrontmostApplication(previousFrontmostPID, targetPID: pid) }
        }
        return clicked
    }

    @MainActor private static func restoreFrontmostApplication(_ pid: pid_t?, targetPID: pid_t) {
        guard let pid, pid != targetPID,
              NSWorkspace.shared.frontmostApplication?.processIdentifier == targetPID,
              let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated else { return }
        _ = app.activate(options: [])
    }

    nonisolated static func postVerifiedForegroundClick(
        on element: AXUIElement, pid: pid_t, eventTag: Int64
    ) async -> Bool {
        guard CGPreflightPostEventAccess(), !Task.isCancelled,
              let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated,
              let window = qqMusicPrimaryWindow(of: AXUIElementCreateApplication(pid)),
              let rect = frame(of: window).map({ CGRect(origin: $0.position, size: $0.size) }),
              let elementRect = frame(of: element).map({ CGRect(origin: $0.position, size: $0.size) }),
              let point = clickPoint(position: elementRect.origin, size: elementRect.size),
              rect.contains(point), elementRect.intersects(rect) else { return false }
        let previousFrontmostPID = await MainActor.run { NSWorkspace.shared.frontmostApplication?.processIdentifier }
        let wasActive = await MainActor.run { app.isActive }
        if !wasActive {
            guard await MainActor.run(body: { app.activate(options: []) }) else { return false }
            try? await Task.sleep(for: .milliseconds(80))
        }
        let isActive = await MainActor.run { app.isActive }
        guard !Task.isCancelled, isActive else {
            await MainActor.run { restoreFrontmostApplication(previousFrontmostPID, targetPID: pid) }
            return false
        }
        let sent = postQQMusicForegroundClick(at: point, windowFrame: rect, eventTag: eventTag)
        if previousFrontmostPID != pid {
            try? await Task.sleep(for: .milliseconds(45))
            await MainActor.run { restoreFrontmostApplication(previousFrontmostPID, targetPID: pid) }
        }
        return sent
    }

    nonisolated private static func verifyHitPoint(
        on element: AXUIElement,
        container: AXUIElement?,
        pid: pid_t
    ) -> CGPoint? {
        guard let rect = frame(of: element),
              let point = clickPoint(position: rect.position, size: rect.size)
        else { return nil }
        var hit: AXUIElement?
        var hitPID: pid_t = 0
        guard AXUIElementCopyElementAtPosition(
                  AXUIElementCreateApplication(pid),
                  Float(point.x),
                  Float(point.y),
                  &hit
              ) == .success,
              let hit,
              AXUIElementGetPid(hit, &hitPID) == .success,
              hitPID == pid
        else {
            let elemRole = role(of: element) ?? "nil"
            let hitRole = hit.flatMap(role(of:)) ?? "nil"
            Self.logger.notice("verifyHitPoint failed hitPID=\(hitPID, privacy: .public) expectedPID=\(pid, privacy: .public) elemRole=\(elemRole, privacy: .public) hitRole=\(hitRole, privacy: .public) inTargetChain=false")
            return nil
        }
        let hitRole = role(of: hit)
        let controlBarHit = accessibilityLabels(of: hit).contains { $0.contains(qqMusicControlBarLabel) }
            || accessibilityLabels(of: element).contains { $0.contains(qqMusicControlBarLabel) }
            || (container.map { accessibilityLabels(of: $0).contains { $0.contains(qqMusicControlBarLabel) } } ?? false)
        let windowAncestorHit = Self.acceptsWindowHitForTarget(
            hitRole,
            targetIsDescendant: isDescendant(element, of: hit, maxHops: 8)
                || (container.map { isDescendant($0, of: hit, maxHops: 8) } ?? false),
            isControlBar: controlBarHit
        )
        let inTargetChain = CFEqual(hit, element)
            || isDescendant(hit, of: element, maxHops: 4)
            || (container.map { CFEqual(hit, $0) || isDescendant(hit, of: $0, maxHops: 4) } ?? false)
            || (isAllowedParentHitRole(hitRole)
                && !controlBarHit
                && (isDescendant(element, of: hit, maxHops: 3)
                    || (container.map { isDescendant($0, of: hit, maxHops: 2) } ?? false)))
            || windowAncestorHit
        if !inTargetChain {
            let elemRole = role(of: element) ?? "nil"
            let elementRect = frame(of: element).map { CGRect(origin: $0.position, size: $0.size) }
            let windowRect = qqMusicPrimaryWindow(of: AXUIElementCreateApplication(pid))
                .flatMap { frame(of: $0).map { CGRect(origin: $0.position, size: $0.size) } }
            let elementFrameText = elementRect.map {
                String(format: "%.1f,%.1f,%.1f,%.1f", $0.minX, $0.minY, $0.width, $0.height)
            } ?? "nil"
            let windowFrameText = windowRect.map {
                String(format: "%.1f,%.1f,%.1f,%.1f", $0.minX, $0.minY, $0.width, $0.height)
            } ?? "nil"
            Self.logger.notice("verifyHitPoint failed hitPID=\(hitPID, privacy: .public) expectedPID=\(pid, privacy: .public) elemRole=\(elemRole, privacy: .public) hitRole=\(hitRole ?? "nil", privacy: .public) point=\(point.x, privacy: .public),\(point.y, privacy: .public) elementFrame=\(elementFrameText, privacy: .public) windowFrame=\(windowFrameText, privacy: .public) inTargetChain=false")
        }
        return inTargetChain ? point : nil
    }

    nonisolated private static func postVerifiedClick(
        on element: AXUIElement,
        container: AXUIElement? = nil,
        pid: pid_t,
        eventTag: Int64
    ) -> Bool {
        guard CGPreflightPostEventAccess(),
              !Task.isCancelled,
              let point = verifyHitPoint(on: element, container: container, pid: pid)
        else { return false }
        let app = AXUIElementCreateApplication(pid)
        guard let window = qqMusicPrimaryWindow(of: app),
              let rect = frame(of: window).map({ CGRect(origin: $0.position, size: $0.size) }) else { return false }
        return postBackgroundLeftClick(at: point, pid: pid, frame: rect, eventTag: eventTag)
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
        if let nodeRole = role(of: element),
           nodeRole == "AXWebArea" || nodeRole == kAXOutlineRole || nodeRole == kAXTableRole || nodeRole == "AXImage" {
            return nil
        }
        if accessibilityLabels(of: element).contains(where: {
            $0.contains(qqMusicControlBarLabel)
        }) {
            return element
        }
        for child in children(of: element).prefix(40) {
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
