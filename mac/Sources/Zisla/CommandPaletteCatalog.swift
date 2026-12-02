import Foundation
import ZislaCore
import ZislaKit

struct CommandPaletteCommand: Identifiable, Equatable {
    enum Action: Hashable {
        case module(IslandModule)
        case settings
        case section(SettingsSection, SettingsSearchAnchor?)
        case toggle(WritableKeyPath<FeatureSettings, Bool>)
        case screenshot
        case recording
        case notesEditor
        case teleprompter
        case mirror
        case shortcut(AppleShortcut)
        case cliProfile(UUID)
    }

    let action: Action
    let title: String
    let detail: String
    let symbol: String
    let aliases: [String]

    var id: Action { action }
}

enum CommandPaletteCatalog {
    static func commands(
        settings: FeatureSettings,
        locale: Locale,
        shortcuts: [AppleShortcut] = [],
        cliProfiles: [AgentAccount] = [],
        displayIDs: [String]? = nil
    ) -> [CommandPaletteCommand] {
        func localized(_ key: String) -> String { AppLocalization.string(key, locale: locale) }

        func command(
            _ action: CommandPaletteCommand.Action, _ title: String, _ detail: String, _ symbol: String,
            aliases: [String] = []
        ) -> CommandPaletteCommand {
            CommandPaletteCommand(action: action, title: localized(title), detail: localized(detail),
                                  symbol: symbol, aliases: [title] + aliases)
        }

        let moduleAliases: [IslandModule: [String]] = [
            .shelf: ["文件", "file shelf", "handoff"],
            .clipboard: ["剪贴板历史", "clipboard history"],
            .aiMonitor: ["AI", "token"],
            .agenda: ["天气", "日历", "weather", "calendar"],
            .volumeMixer: ["音量", "亮度", "应用音量", "麦克风", "volume", "brightness", "app volume", "microphone"],
            .toolbox: ["工具箱", "timer", "pomodoro"],
            .system: ["系统监控", "电池", "system monitor", "battery"],
        ]
        var items = IslandModule.enabledOrder(settings).map { module in
            command(.module(module), module.title, "灵动岛", module.symbol,
                    aliases: [module.rawValue] + (moduleAliases[module] ?? []).flatMap { [$0, localized($0)] })
        }
        items.append(command(.settings, "设置", "zisla", "gearshape", aliases: ["settings", "preferences"]))

        let toggles: [(WritableKeyPath<FeatureSettings, Bool>, String, String)] = [
            (\.notificationsMuted, "静音 Zisla 通知", "bell.slash"),
            (\.hoverActivationEnabled, "鼠标移入展开", "cursorarrow"),
            (\.mediaEnabled, "媒体播放", "play.square"),
            (\.clipboardHistoryEnabled, "剪贴板历史", "clipboard"),
        ]
        items += toggles.map { keyPath, title, symbol in
            command(.toggle(keyPath), title, settings[keyPath: keyPath] ? "已开启" : "已关闭", symbol,
                    aliases: [localized("开关"), "开关", "toggle", "switch"])
        }

        if settings.screenshotEnabled {
            items.append(command(.screenshot, "截图", "工具", "camera.viewfinder", aliases: ["capture", "screenshot"]))
        }
        if settings.screenRecordingEnabled {
            items.append(command(.recording, "录屏工作室", "工具", "record.circle", aliases: ["record", "studio"]))
        }
        if settings.quickNotesEnabled {
            items.append(command(.notesEditor, "随记编辑器", "工具", "note.text", aliases: ["notes editor", "markdown"]))
        }
        if settings.toolboxEnabled {
            items.append(command(.teleprompter, "提词器", "工具", "text.viewfinder", aliases: ["teleprompter"]))
            items.append(command(.mirror, "镜子", "工具", "camera.viewfinder", aliases: ["mirror", "camera"]))
        }
        items += SettingsSection.allCases.filter { $0.isVisible(settings: settings) }.map { section in
            command(.section(section, nil), section.title, "设置", section.symbol,
                    aliases: [section.rawValue, "settings", "preferences"])
        }
        if settings.commandPaletteAppleShortcutsEnabled {
            items += shortcuts.map { shortcut in
                CommandPaletteCommand(action: .shortcut(shortcut), title: shortcut.name, detail: localized("Apple 快捷指令"),
                                      symbol: "square.stack", aliases: ["shortcuts", "快捷指令"])
            }
        }
        if settings.aiProgressEnabled {
            items += cliProfiles.compactMap { account in
                guard let kind = account.cliProfile?.cliKind else { return nil }
                return CommandPaletteCommand(
                    action: .cliProfile(account.id), title: account.name, detail: "AI CLI · \(kind.displayName)",
                    symbol: "terminal", aliases: [kind.displayName, kind.executableName, "AI CLI"]
                )
            }
        }
        items += SettingsSearchIndex.items(settings: settings, displayIDs: displayIDs).map { item in
            command(.section(item.section, item.anchor), item.title, item.section.title, item.section.symbol,
                    aliases: item.keywords.flatMap { [$0, localized($0)] })
        }
        var seen: Set<CommandPaletteCommand.Action> = []
        return items.filter { seen.insert($0.action).inserted }
    }

    static func availableCLIProfiles(
        settings: FeatureSettings,
        state: AIAgentState,
        hasProfile: (AgentAccount) -> Bool
    ) -> [AgentAccount] {
        guard settings.aiProgressEnabled else { return [] }
        let installed = Set(state.cliStatuses.filter { $0.executablePath != nil }.map(\.kind))
        return state.accounts.filter { account in
            guard account.credentialKind == .cliProfile, account.isEligible(),
                  let profile = account.cliProfile, profile.isComplete, installed.contains(profile.cliKind)
            else { return false }
            // OpenCode's existing non-interactive relay does not enforce a read-only permission mode.
            return AgentCLIKind.relayCases.contains(profile.cliKind) && profile.cliKind != .opencode && hasProfile(account)
        }
    }

    static func results(
        _ commands: [CommandPaletteCommand], matching query: String, locale: Locale
    ) -> [CommandPaletteCommand] {
        func normalized(_ string: String) -> String {
            string.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: locale)
        }

        let terms = normalized(query).split(whereSeparator: \.isWhitespace).map(String.init)
        guard !terms.isEmpty else { return commands }
        let fullQuery = terms.joined(separator: " ")
        let matches: [(command: CommandPaletteCommand, index: Int, score: Int)] = commands.enumerated().compactMap { index, item in
            let title = normalized(item.title)
            let fields = [title, normalized(item.detail)] + item.aliases.map(normalized)
            var score = title == fullQuery ? 10 * terms.count : 0
            for term in terms {
                if title.hasPrefix(term) {
                    score += 4
                } else if fields.contains(term) {
                    score += 3
                } else if fields.contains(where: { $0.contains(term) }) {
                    score += 2
                } else if fields.contains(where: { isSubsequence(term, of: $0) }) {
                    score += 1
                } else {
                    return nil
                }
            }
            return (item, index, score)
        }
        return matches.sorted {
            $0.score == $1.score ? $0.index < $1.index : $0.score > $1.score
        }.map(\.command)
    }

    private static func isSubsequence(_ term: String, of field: String) -> Bool {
        var characters = term.makeIterator()
        var next = characters.next()
        for character in field where character == next {
            next = characters.next()
            if next == nil { return true }
        }
        return false
    }
}
