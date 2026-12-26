import AppKit
import ZislaCore
import ZislaKit

/// Only a direct user instruction can launch an app. Screen text and model actions never enter this parser.
enum GlideLaunchCommand: Equatable {
    case application(String)
    case defaultBrowser
    case music(MediaSourcePreference, play: Bool)
    case qqMusicDaily
    case qqMusicFavorites
    case favorites(MediaSourcePreference)

    var logName: String {
        switch self {
        case .application: "application"
        case .defaultBrowser: "defaultBrowser"
        case .music(_, let play): play ? "musicPlay" : "musicOpen"
        case .qqMusicDaily: "qqMusicDaily"
        case .qqMusicFavorites: "qqMusicFavorites"
        case .favorites: "favorites"
        }
    }

    /// Only the leading, explicitly named app can be opened before the planner sees the full request.
    static func firstApp(in input: String) -> Self? {
        guard input.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
        let text = InstalledApplicationCatalog.matchKey(for: input)
        let separators = ["并且", "然后", "接着", "并", "，", ",", " and ", " then ", "播放", "搜索", "搜一下", "进入", "切换"]
        guard let split = separators.compactMap({ text.range(of: $0) }).min(by: { $0.lowerBound < $1.lowerBound }),
              !text[split.upperBound...].trimmingCharacters(in: .whitespaces).isEmpty,
              let app = parse(String(text[..<split.lowerBound])) else { return nil }
        switch app {
        case .application, .defaultBrowser, .music(_, play: false): return app
        default: return nil
        }
    }

    static func parse(_ input: String) -> Self? {
        let punctuation = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "。.!！?？"))
        var text = InstalledApplicationCatalog.matchKey(for: input).trimmingCharacters(in: punctuation)
        guard !text.isEmpty, text.count <= 80, text.rangeOfCharacter(from: .controlCharacters) == nil else { return nil }
        if let prefix = ["请帮我", "帮我", "请", "please "].first(where: text.hasPrefix) {
            text = text.dropFirst(prefix.count).trimmingCharacters(in: .whitespaces)
        }
        let compact = text.replacingOccurrences(of: " ", with: "")
        if compact.wholeMatch(of: /(?:打开|启动)(?:默认)?(?:浏览器|网页)|(?:open|launch)(?:the)?(?:default)?browser/) != nil {
            return .defaultBrowser
        }
        if compact.wholeMatch(of: /(?:播放|放|听)(?:一下)?(?:qq音乐|qqmusic)(?:里|中|上)?的?(?:随机)?(?:全部)?(?:歌单)?[「“"']?(?:(?:我|我的)喜欢的?(?:里|中)?的?(?:歌|歌曲|音乐|歌单)?|喜欢的(?:歌|歌曲|音乐|歌单)|我的收藏|红心歌单)[」”"']?/) != nil
            || compact.wholeMatch(of: /(?:打开|启动|用|在)(?:qq音乐|qqmusic)[，,。、；;]?(?:并且|然后|并|接着)?(?:进入|打开)?(?:帮我|给我)?(?:随机)?(?:播放|放|听)(?:一下|全部)?(?:歌单)?[「“"']?(?:(?:我|我的)喜欢的?(?:里|中)?的?(?:歌|歌曲|音乐|歌单)?|喜欢的(?:歌|歌曲|音乐|歌单)|我的收藏|红心歌单)[」”"']?/) != nil
            || compact.wholeMatch(of: /(?:打开|启动)(?:qq音乐|qqmusic)[，,。、；;]?(?:并且|然后|并|接着)?(?:进入|打开)[「“"']?(?:我喜欢|我的喜欢|我的收藏|红心歌单)[」”"']?[，,。、；;]?(?:并且|然后|并|接着|再)?(?:随机)?(?:播放|放|全部播放|播放全部)/) != nil
            || compact.wholeMatch(of: /(?:open|launch)qqmusic(?:and|then)?play(?:my)?favorites|playqqmusicfavorites|play(?:my)?favoritesinqqmusic/) != nil {
            return .qqMusicFavorites
        }
        if compact.wholeMatch(of: /(?:随机)?(?:播放|放|听)(?:一下)?(?:我喜欢的?(?:歌|歌曲|音乐|歌单)?|喜欢的(?:歌|歌曲|音乐|歌单)|红心歌单)/) != nil {
            return .favorites(.automatic)
        }
        if compact.wholeMatch(of: /(?:随机)?(?:播放|放|听)(?:一下)?(?:qq音乐|qqmusic)(?:里|中|上)?的?(?:随机)?(?:歌单)?(?:每日(?:推荐)?(?:随机)?(?:30|三十)首(?:歌|歌曲)?|每日推荐)/) != nil {
            return .qqMusicDaily
        }
        if let match = compact.wholeMatch(of: /(?:播放|放|听)(?:一下)?(qq音乐|qqmusic|applemusic|苹果音乐|spotify)/) {
            let source: MediaSourcePreference = switch match.1 {
            case "qq音乐", "qqmusic": .qqMusic
            case "spotify": .spotify
            default: .appleMusic
            }
            return .music(source, play: true)
        }
        if let match = compact.wholeMatch(of: /play(qqmusic|applemusic|spotify)/) {
            let source: MediaSourcePreference = switch match.1 {
            case "qqmusic": .qqMusic
            case "spotify": .spotify
            default: .appleMusic
            }
            return .music(source, play: true)
        }
        let playback = ["播放一首歌", "放一首歌", "播放音乐", "播放歌曲", "放首歌", "放音乐", "放歌", "play music", "play a song"]
        if playback.contains(text) { return .music(.automatic, play: true) }
        guard let verb = ["打开", "启动", "open ", "launch "].first(where: text.hasPrefix) else { return nil }
        var name = text.dropFirst(verb.count).trimmingCharacters(in: .whitespaces)
        let compactName = name.replacingOccurrences(of: " ", with: "")
        if compactName.wholeMatch(of: /(?:qq音乐|qqmusic)[，,。、；;]?(?:并且|然后|并|接着)?(?:帮我|给我)?(?:随机)?(?:播放|放)(?:歌单)?(?:每日(?:推荐)?(?:随机)?(?:30|三十)首(?:歌|歌曲)?|每日推荐)/) != nil {
            return .qqMusicDaily
        }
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
                  !["然后", "并", "接着", "播放", " and ", " then "].contains(where: name.contains) else { return nil }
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
    func perform(
        using media: NowPlayingService,
        onLaunched: (NSRunningApplication) throws -> Void = { _ in }
    ) async throws -> Bool {
        let id: String
        let play: Bool
        var playFavorites = false
        switch self {
        case .application(let name):
            guard let app = await InstalledApplicationCatalog.shared.application(named: name),
                  !GlideInput.requiresReview(bundleIdentifier: app.bundleIdentifier) else { return false }
            id = app.bundleIdentifier
            play = false
        case .defaultBrowser:
            guard let probe = URL(string: "https://example.com"),
                  let appURL = NSWorkspace.shared.urlForApplication(toOpen: probe),
                  let bundle = Bundle(url: appURL)?.bundleIdentifier else { throw GlideError.launch }
            id = bundle
            play = false
        case .qqMusicDaily, .qqMusicFavorites:
            guard let bundle = MediaSourcePreference.qqMusic.bundleIdentifier else { throw GlideError.launch }
            id = bundle
            play = true
            playFavorites = (self == .qqMusicFavorites)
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
        case .favorites(let requested):
            let source = Self.player(
                requested: requested, preferred: media.preferredSource,
                current: media.snapshot?.sourceBundleIdentifier,
                running: NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)
            )
            guard let bundle = source.bundleIdentifiers.first(where: {
                NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) != nil
            }) else { throw GlideError.launch }
            id = bundle
            play = true
            playFavorites = MediaSourcePreference.qqMusic.matches(bundleIdentifier: bundle)
        }
        try Task.checkCancellation()
        try GlideInput.checkSecureInput()
        guard let app = await AppModel.launchInstalledApplication(bundleIdentifier: id, activates: false),
              app.bundleIdentifier == id else { throw GlideError.launch }
        try onLaunched(app)
        if !play {
            // Wait until the requested app can provide its target window.
            for _ in 0..<30 {
                try Task.checkCancellation()
                if app.isTerminated { break }
                if app.isFinishedLaunching { return true }
                try await Task.sleep(for: .milliseconds(50))
            }
            throw GlideError.launch
        }
        try Task.checkCancellation()
        try GlideInput.checkSecureInput()
        if MediaSourcePreference.qqMusic.matches(bundleIdentifier: id),
           !AccessibilityPermission.isTrusted || !CGPreflightPostEventAccess() {
            throw GlideError.control
        }
        if self == .qqMusicDaily {
            guard try await media.playQQMusicDaily(in: app, eventTag: GlideInput.tag) else { throw GlideError.dailyMix }
        } else if playFavorites {
            guard try await media.playQQMusicFavorites(in: app, eventTag: GlideInput.tag) else { throw GlideError.playback }
        } else if try await !media.playMusic(in: app) {
            throw GlideError.playback
        }
        return true
    }
}
