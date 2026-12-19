import AppKit
import ZislaCore
import ZislaKit

/// Only a direct user instruction can launch an app. Screen text and model actions never enter this parser.
enum GlideLaunchCommand: Equatable {
    case application(String)
    case music(MediaSourcePreference, play: Bool)

    static func parse(_ input: String) -> Self? {
        let punctuation = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "。.!！?？"))
        var text = InstalledApplicationCatalog.matchKey(for: input).trimmingCharacters(in: punctuation)
        guard !text.isEmpty, text.count <= 80, text.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
        if let prefix = ["请帮我", "帮我", "请", "please "].first(where: text.hasPrefix) {
            text = text.dropFirst(prefix.count).trimmingCharacters(in: .whitespaces)
        }
        let playback = ["播放一首歌", "放一首歌", "播放音乐", "播放歌曲", "放首歌", "放音乐", "放歌", "play music", "play a song"]
        if playback.contains(text) { return .music(.automatic, play: true) }
        guard let verb = ["打开", "启动", "open ", "launch "].first(where: text.hasPrefix) else { return nil }
        var name = text.dropFirst(verb.count).trimmingCharacters(in: .whitespaces)
        let suffix = (playback + ["播放", " play"]).first(where: name.hasSuffix)
        if let suffix {
            name = name.dropLast(suffix.count).trimmingCharacters(in: .whitespaces)
            if let join = ["然后", "并且", "并", " and", " then", "给我", "帮我"].first(where: name.hasSuffix) {
                name.removeLast(join.count)
            }
            name = name.trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: "，,")))
        }
        let source: MediaSourcePreference
        switch name.replacingOccurrences(of: " ", with: "") {
        case "音乐播放器", "音乐软件", "音乐", "musicplayer", "themusicplayer": source = .automatic
        case "qq音乐", "qqmusic": source = .qqMusic
        case "applemusic", "苹果音乐", "music": source = .appleMusic
        case "spotify": source = .spotify
        default:
            guard suffix == nil, !name.isEmpty,
                  name.rangeOfCharacter(from: CharacterSet(charactersIn: "/:，,;；")) == nil,
                  !["然后", "并", " and ", " then "].contains(where: name.contains) else { return nil }
            return .application(name)
        }
        return .music(source, play: suffix != nil)
    }

    static func player(
        requested: MediaSourcePreference, preferred: MediaSourcePreference, current: String?, running: [String]
    ) -> MediaSourcePreference {
        if requested != .automatic { return requested }
        if preferred != .automatic { return preferred }
        for id in [current].compactMap({ $0 }) + running {
            if let source = MediaSourcePreference.allCases.first(where: { $0 != .automatic && $0.matches(bundleIdentifier: id) }) {
                return source
            }
        }
        return .appleMusic
    }

    @MainActor
    func perform(using media: NowPlayingService) async throws -> Bool {
        let id: String
        let play: Bool
        switch self {
        case .application(let name):
            guard let app = await InstalledApplicationCatalog.shared.application(named: name),
                  !GlideInput.requiresReview(bundleIdentifier: app.bundleIdentifier) else { return false }
            id = app.bundleIdentifier
            play = false
        case .music(let requested, let shouldPlay):
            let source = Self.player(
                requested: requested, preferred: media.preferredSource,
                current: media.snapshot?.sourceBundleIdentifier,
                running: NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)
            )
            guard let bundle = source.bundleIdentifiers.first(where: {
                NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) != nil
            }) else { throw GlideError.launch }
            id = bundle
            play = shouldPlay
        }
        try Task.checkCancellation()
        try GlideInput.checkSecureInput()
        guard let app = await AppModel.launchInstalledApplication(bundleIdentifier: id),
              app.bundleIdentifier == id else { throw GlideError.launch }
        guard play else { return true }
        try Task.checkCancellation()
        try GlideInput.checkSecureInput()
        if MediaSourcePreference.qqMusic.matches(bundleIdentifier: id), !AccessibilityPermission.isTrusted {
            throw GlideError.control
        }
        guard try await media.playMusic(in: app) else { throw GlideError.playback }
        return true
    }
}
