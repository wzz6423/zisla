import AppKit
import ZislaCore
import ZislaKit

enum GlideLocalAction: Equatable {
    case favorite, pause, minimize
    case search(ClipboardAssistantSearchEngine, String)

    var title: String {
        switch self {
        case .favorite: AppLocalization.text("添加收藏")
        case .pause: AppLocalization.text("暂停")
        case .minimize: AppLocalization.text("最小化")
        case .search(let engine, let query):
            "\(AppLocalization.text("搜索")) · \(engine == .baidu ? AppLocalization.text("百度") : engine.rawValue.capitalized) · \(query)"
        }
    }

    // Only consume a complete, direct instruction. Never treat a selected AX label as an instruction.
    static func parse(_ input: String) -> [Self] {
        guard input.count <= 512, input.rangeOfCharacter(from: .controlCharacters) == nil else { return [] }
        var rest = input.trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "。！!")))
        if let prefix = rest.prefixMatch(of: /^(?:请帮我|帮我|请)\s*/) { rest.removeFirst(prefix.0.count) }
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
            } else if let match = rest.wholeMatch(of: /(?:打开|使用|用|在)?\s*(百度|必应|谷歌|[Gg]oogle|[Bb]ing)\s*(?:并|然后)?搜(?:索|一下)\s*(.+)/) {
                let query = match.2.trimmingCharacters(in: .whitespaces)
                guard !query.isEmpty, query.count <= 200,
                      !["然后", "接着", "并且", "再打开", "，", "；", ";"].contains(where: query.contains) else { return [] }
                let engine: ClipboardAssistantSearchEngine = switch match.1.lowercased() {
                case "百度": .baidu
                case "必应", "bing": .bing
                default: .google
                }
                return actions + [.search(engine, query)]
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

    static func prepare(_ actions: [GlideLocalAction], media: NowPlayingService) throws -> Perform {
        let player: NSRunningApplication?
        if case .search = actions.first {
            player = nil
        } else {
            guard let current = media.currentMusicPlayer() else { throw GlideError.changed }
            player = current
        }
        let track = media.snapshot
        return { action in
            try Task.checkCancellation()
            try GlideInput.checkSecureInput()
            if case .search(let engine, let query) = action {
                guard let url = engine.queryURL(for: query),
                      NSWorkspace.shared.open(url) else { throw GlideError.launch }
                return
            }
            guard let player, !player.isTerminated else { throw GlideError.changed }
            guard AccessibilityPermission.isTrusted else { throw GlideError.control }
            let succeeded: Bool
            switch action {
            case .favorite: succeeded = try await media.favoriteCurrentTrack(in: player, expected: track)
            case .pause: succeeded = try await media.pauseMusic(in: player)
            case .minimize: succeeded = await media.minimizeMusicPlayer(player)
            case .search: return
            }
            guard succeeded else { throw GlideError.changed }
        }
    }
}
