import AppKit
import ZislaCore
import ZislaKit

enum GlideLocalAction: Equatable {
    case launch(GlideLaunchCommand)
    case favorite, pause, minimize
    case search(ClipboardAssistantSearchEngine, String)

    var title: String {
        switch self {
        case .launch(.qqMusicFavorites), .launch(.qqMusicDaily):
            "\(AppLocalization.text("播放")) · \(AppLocalization.text("QQ 音乐"))"
        case .launch: AppLocalization.text("播放")
        case .favorite: AppLocalization.text("添加收藏")
        case .pause: AppLocalization.text("暂停")
        case .minimize: AppLocalization.text("最小化")
        case .search(let engine, let query):
            "\(AppLocalization.text("搜索")) · \(AppLocalization.text(engine.displayName)) · \(query)"
        }
    }

    // Only consume a complete, direct instruction. Never treat a selected AX label as an instruction.
    static func parse(_ input: String, defaultEngine: ClipboardAssistantSearchEngine = .regionalDefault()) -> [Self] {
        guard input.count <= 512, input.rangeOfCharacter(from: .controlCharacters) == nil else { return [] }
        var rest = input.trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "。！!")))
        if let prefix = rest.prefixMatch(of: /^(?:请帮我|帮我|请)\s*/) { rest.removeFirst(prefix.0.count) }
        let clauseBoundary = CharacterSet.whitespaces.union(CharacterSet(charactersIn: "，,、；;"))
        if let pair = rest.wholeMatch(of: /(.+)(?:然后|接着|之后)\s*(.+)/),
           let search = parseSearch(String(pair.2), defaultEngine: defaultEngine),
           let command = GlideLaunchCommand.parse(pair.1.trimmingCharacters(in: clauseBoundary)) {
            switch command {
            case .qqMusicFavorites, .qqMusicDaily, .favorites, .music(_, play: true):
                return [.launch(command), search]
            default: break
            }
        }
        var actions: [Self] = []
        while !rest.isEmpty {
            let action: Self
            if let match = rest.prefixMatch(of: /^(?:把|将)?(?:当前|正在)?(?:播放的|正在播放的|在播的|这首)?(?:音乐|歌曲|歌|曲目)(?:加入|添加到|加到)[「“"]?我喜欢[」”"]?|^收藏(?:当前|这首|正在播放的)(?:音乐|歌曲|歌|曲目)/) {
                rest.removeFirst(match.0.count)
                action = .favorite
            } else if let match = rest.prefixMatch(of: /^暂停(?:播放音乐|播放|音乐|歌曲)/) {
                rest.removeFirst(match.0.count)
                action = .pause
            } else if let match = rest.prefixMatch(of: /^最小化(?:音乐播放器|播放器)(?:窗口)?/) {
                rest.removeFirst(match.0.count)
                action = .minimize
            } else if let search = parseSearch(rest, defaultEngine: defaultEngine) {
                return actions + [search]
            } else { return [] }
            guard !actions.contains(action) else { return [] }
            actions.append(action)
            if let separator = rest.prefixMatch(of: /^\s*(?:[，,、。；;]\s*)?(?:并且|然后|接着|之后|并|再)?\s*/), !separator.0.isEmpty {
                rest.removeFirst(separator.0.count)
                guard !rest.isEmpty else { return [] }
            }
        }
        return actions
    }

    private static func parseSearch(_ text: String, defaultEngine: ClipboardAssistantSearchEngine) -> Self? {
        func validated(_ engine: ClipboardAssistantSearchEngine, _ rawQuery: Substring) -> Self? {
            let query = rawQuery.trimmingCharacters(in: .whitespaces)
            guard !query.isEmpty, query.count <= 200,
                  !["然后", "接着", "并且", "再打开", "，", "；", ";"].contains(where: query.contains) else { return nil }
            return .search(engine, query)
        }
        func engine(for name: Substring) -> ClipboardAssistantSearchEngine {
            switch name.lowercased() {
            case "百度", "baidu": .baidu
            case "必应", "bing": .bing
            case "谷歌", "google": .google
            case "元宝", "元宝搜索": .yuanbao
            case "搜狗": .sogou
            case "夸克": .quark
            case "360", "360搜索": .so360
            case "duckduckgo": .duckduckgo
            case "brave": .brave
            case "yandex": .yandex
            default: defaultEngine
            }
        }
        if let match = text.wholeMatch(of: /(?:打开|使用|用|在)?\s*(百度|必应|元宝搜索|元宝|搜狗|夸克|360搜索|360|谷歌|[Gg]oogle|[Bb]ing|[Dd]uck[Dd]uck[Gg]o|[Bb]rave|[Yy]andex)\s*(?:里|中|上)?\s*(?:[，,。]\s*)?(?:并|然后)?\s*(?:搜(?:索|一下)|查(?:一下|找)?)\s*(.+)/) {
            return validated(engine(for: match.1), match.2)
        }
        if let match = text.wholeMatch(of: /百度一下\s*(.+)/) {
            return validated(.baidu, match.1)
        }
        if let match = text.wholeMatch(of: /(?i:search\s+(google|bing|baidu|duckduckgo|brave|yandex)\s+for)\s+(.+)/) {
            return validated(engine(for: match.1), match.2)
        }
        if let match = text.wholeMatch(of: /(?:打开|使用|用|在)\s*(?i:safari|google\s*chrome|chrome|microsoft\s*edge|edge|arc|firefox|brave|opera|vivaldi|dia)\s*(?:浏览器)?(?:里|中|上)?\s*(?:[，,。]\s*)?(?:并|然后)?\s*(?:搜(?:索|一下)|查(?:一下)?)\s*(.+)/) {
            return validated(defaultEngine, match.1)
        }
        if let match = text.wholeMatch(of: /(?:打开|使用|用|在)?\s*(?:默认)?(?:网页|浏览器|网上|上网|网络)(?:里|中|上)?\s*(?:[，,。]\s*)?(?:并|然后)?\s*(?:搜(?:索|一下)|查(?:一下)?)\s*(.+)/) {
            return validated(defaultEngine, match.1)
        }
        if let match = text.wholeMatch(of: /(?:网页|网上|上网|在线)\s*(?:搜(?:索|一下)|查一下)\s*(.+)/) {
            return validated(defaultEngine, match.1)
        }
        if let match = text.wholeMatch(of: /(?i:open\s+(?:the\s+)?(?:web|browser)\s+(?:and\s+)?search(?:\s+for)?|search\s+(?:the\s+)?web\s+for|web\s+search(?:\s+for)?)\s+(.+)/) {
            return validated(defaultEngine, match.1)
        }
        if let match = text.wholeMatch(of: /([Gg]oogle|[Bb]ing|[Dd]uck[Dd]uck[Gg]o)\s+(.+)/),
           !match.2.trimmingCharacters(in: .whitespaces).lowercased().hasPrefix("chrome") {
            return validated(engine(for: match.1), match.2)
        }
        return nil
    }
}

@MainActor
final class GlideLocalPlan {
    typealias Perform = @MainActor (GlideLocalAction) async throws -> Void
    var pending: ArraySlice<GlideLocalAction>
    let perform: Perform

    init(pending: ArraySlice<GlideLocalAction>, perform: @escaping Perform) {
        self.pending = pending
        self.perform = perform
    }

    static func prepare(_ actions: [GlideLocalAction], media: NowPlayingService, customSearchURL: String = "") throws -> Perform {
        let player: NSRunningApplication?
        switch actions.first {
        case .favorite, .pause, .minimize:
            guard let current = media.currentMusicPlayer() else { throw GlideError.changed }
            player = current
        default:
            player = nil
        }
        let track = media.snapshot
        return { action in
            try Task.checkCancellation()
            try GlideInput.checkSecureInput()
            if case .launch(let command) = action {
                _ = try await command.perform(using: media)
                return
            }
            if case .search(let engine, let query) = action {
                let candidate = engine.queryURL(for: query, customURL: customSearchURL)
                    ?? (engine == .custom ? ClipboardAssistantSearchEngine.regionalDefault().queryURL(for: query) : nil)
                guard let url = candidate,
                      let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
                      await Self.openWithoutActivating(url) else { throw GlideError.launch }
                return
            }
            guard let player, !player.isTerminated else { throw GlideError.changed }
            guard AccessibilityPermission.isTrusted else { throw GlideError.control }
            let succeeded: Bool
            switch action {
            case .launch, .search: return
            case .favorite: succeeded = try await media.favoriteCurrentTrack(in: player, expected: track)
            case .pause: succeeded = try await media.pauseMusic(in: player)
            case .minimize: succeeded = await media.minimizeMusicPlayer(player)
            }
            guard succeeded else { throw GlideError.changed }
        }
    }

    private static func openWithoutActivating(_ url: URL) async -> Bool {
        (try? await NSWorkspace.shared.open(
            url, configuration: AppModel.applicationOpenConfiguration(activates: false)
        )) != nil
    }
}
