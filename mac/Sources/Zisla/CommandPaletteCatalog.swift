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
        case keepDisplayAwake
        case shortcut(AppleShortcut)
        case cliProfile(UUID)
    }

    let action: Action
    let title: String
    let titleKey: String?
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
        displayIDs: [String]? = nil,
        enabledPlugins: Set<SettingsSection> = []
    ) -> [CommandPaletteCommand] {
        func localized(_ key: String) -> String { AppLocalization.string(key, locale: locale) }

        func command(
            _ action: CommandPaletteCommand.Action, _ title: String, _ detail: String, _ symbol: String,
            aliases: [String] = []
        ) -> CommandPaletteCommand {
            CommandPaletteCommand(action: action, title: localized(title), titleKey: title, detail: localized(detail),
                                  symbol: symbol, aliases: aliases)
        }

        let moduleAliases: [IslandModule: [String]] = [
            .shelf: ["文件", "file shelf", "handoff"],
            .clipboard: ["剪贴板历史", "clipboard history"],
            .aiMonitor: ["AI", "token"],
            .agentChat: ["agent chat", "智能体对话"],
            .orbit: ["Grok Bot", "桌面助手"],
            .devPorts: ["harbor", "dev ports", "local ports", "ports", "localhost", "server", "端口", "本地端口"],
            .shortcutsPanel: ["Relay", "Shortcuts", "Apple Shortcuts", "快捷指令", "快捷指令面板"],
            .markdownVault: ["folio", "markdown", "obsidian", "vault", "md", "笔记库", "本地 Markdown", "wikilink"],
            .agenda: ["天气", "日历", "weather", "calendar"],
            .volumeMixer: ["音量", "亮度", "屏幕亮度", "应用音量", "麦克风", "volume", "brightness", "app volume", "microphone"],
            .toolbox: ["工具箱", "timer", "pomodoro"],
            .system: ["系统监控", "电池", "system monitor", "battery"],
        ]
        var items = IslandModule.enabledOrder(settings, enabledPlugins: enabledPlugins).map { module in
            command(.module(module), module.title, "灵动岛", module.symbol,
                    aliases: [module.rawValue] + (moduleAliases[module] ?? []))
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
                    aliases: ["开关", "toggle", "switch"])
        }
        items.append(
            command(
                .toggle(\.scrollReverserEnabled),
                ScrollReverserPlugin.titleKey,
                settings.scrollReverserEnabled ? "已开启" : "已关闭",
                ScrollReverserPlugin.symbol,
                aliases: ["invert", "scroll reverser", "滚轮反转", "自然滚动", "scroll", "mouse", "trackpad", "鼠标", "触控板", "开关", "toggle", "switch"]
            )
        )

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
            items.append(command(.keepDisplayAwake, "保持亮屏", IslandModule.toolbox.title,
                                 ToolboxReminder.displayAwakeSymbol, aliases: ["亮屏"]))
        }
        let sectionAliases: [SettingsSection: [String]] = [
            .cloudShare: ["Beam", "Cloud Share", "云端分享", "S3", "R2", "二维码", "QR"],
        ]
        items += SettingsSection.allCases.filter { $0.isVisible(settings: settings, enabledPlugins: enabledPlugins) }.map { section in
            command(.section(section, nil), section.title, "设置", section.symbol,
                    aliases: [section.rawValue, "settings", "preferences"] + (sectionAliases[section] ?? []))
        }
        if settings.commandPaletteAppleShortcutsEnabled {
            items += shortcuts.map { shortcut in
                CommandPaletteCommand(action: .shortcut(shortcut), title: shortcut.name, titleKey: nil,
                                      detail: localized("Apple 快捷指令"),
                                      symbol: "square.stack", aliases: ["shortcuts", "快捷指令"])
            }
        }
        if settings.aiProgressEnabled {
            items += cliProfiles.compactMap { account in
                guard let kind = account.cliProfile?.cliKind else { return nil }
                return CommandPaletteCommand(
                    action: .cliProfile(account.id), title: account.name, titleKey: nil, detail: "AI CLI · \(kind.displayName)",
                    symbol: "terminal", aliases: [kind.displayName, kind.executableName, "AI CLI"]
                )
            }
        }
        items += SettingsSearchIndex.items(settings: settings, displayIDs: displayIDs, enabledPlugins: enabledPlugins)
            .filter { $0.section.group != .plugins }
            .map { item in
                command(.section(item.section, item.anchor), item.title, item.section.title, item.section.symbol,
                        aliases: item.keywords)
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
}
