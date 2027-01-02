import AppKit
import Foundation
import ZislaCore
import ZislaKit

enum IslandModule: String, CaseIterable, Identifiable {
    case dashboard
    case shelf
    case clipboard
    case aiMonitor
    case keyboardSound
    case download
    case agenda
    case mail
    case quickNotes
    case volumeMixer
    case toolbox
    case system
    case battery
    case lockScreen
    case agentChat = "plugin:dev.zisla.agent-chat"
    case orbit = "plugin:dev.zisla.orbit"
    case devPorts = "plugin:dev.zisla.dev-ports"
    case shortcutsPanel = "plugin:dev.zisla.shortcuts-panel"
    case markdownVault = "plugin:dev.zisla.markdown-vault"

    var id: Self { self }

    var navigationTarget: Self { self == .battery ? .system : self }

    var allowsIslandKeyboardFocus: Bool {
        switch self {
        case .shelf, .clipboard, .download, .mail, .quickNotes, .toolbox, .agentChat, .orbit, .devPorts, .shortcutsPanel, .markdownVault:
            true
        default:
            false
        }
    }

    var title: String {
        switch self {
        case .dashboard: "首页"
        case .shelf: "中转站"
        case .clipboard: "剪贴板"
        case .aiMonitor: "AI 信息"
        case .download: "下载"
        case .agenda: "天气日程"
        case .mail: "邮件"
        case .quickNotes: "随记"
        case .agentChat: AgentChatPlugin.titleKey
        case .orbit: IslandModuleOrder.orbit.title
        case .devPorts: DevPortsPlugin.titleKey
        case .shortcutsPanel: ShortcutsPanelPlugin.titleKey
        case .markdownVault: MarkdownVaultPlugin.titleKey
        case .volumeMixer: "应用音量混音器"
        case .toolbox: "小工具"
        case .system: "CPU"
        case .battery: "电池"
        case .lockScreen: "锁屏"
        case .keyboardSound: "键盘信息"
        }
    }

    var symbol: String {
        switch self {
        case .dashboard: "rectangle.grid.2x2.fill"
        case .shelf: "tray.full.fill"
        case .clipboard: "clipboard"
        case .aiMonitor: "chart.xyaxis.line"
        case .download: "arrow.down.circle.fill"
        case .agenda: "calendar"
        case .mail: "envelope.fill"
        case .quickNotes: "note.text"
        case .agentChat: AgentChatPlugin.symbol
        case .orbit: "person.2.wave.2"
        case .devPorts: DevPortsPlugin.symbol
        case .shortcutsPanel: ShortcutsPanelPlugin.symbol
        case .markdownVault: MarkdownVaultPlugin.symbol
        case .volumeMixer: "slider.horizontal.3"
        case .toolbox: "wrench.and.screwdriver.fill"
        case .system: "gauge.with.dots.needle.67percent"
        case .battery: "battery.100percent"
        case .lockScreen: "lock.display"
        case .keyboardSound: "keyboard.badge.ellipsis"
        }
    }

    var layout: IslandModuleLayout {
        switch self {
        case .dashboard:
            .standard
        case .clipboard, .shelf:
            .clipboard
        case .aiMonitor:
            .ai
        case .mail, .quickNotes, .agentChat, .orbit, .devPorts, .shortcutsPanel, .markdownVault, .system, .battery, .keyboardSound, .volumeMixer:
            .system
        case .download, .agenda:
            .agenda
        case .toolbox:
            .toolbox
        case .lockScreen:
            .standard
        }
    }
}

extension IslandModule {
    static func configuredOrder(_ settings: FeatureSettings, enabledPlugins: Set<SettingsSection> = []) -> [Self] {
        IslandModuleOrder.includingPlugins(settings.moduleOrder, enabledPlugins: enabledPlugins)
            .compactMap { Self(rawValue: $0.rawValue) }
    }

    static func enabledOrder(_ settings: FeatureSettings, enabledPlugins: Set<SettingsSection> = []) -> [Self] {
        configuredOrder(settings, enabledPlugins: enabledPlugins)
            .filter { $0.isEnabled(in: settings, enabledPlugins: enabledPlugins) }
    }

    /// Formerly a private IslandRootView extension; AppModel also needs it to fall back from a disabled selected module after settings changes.
    func isEnabled(in settings: FeatureSettings, enabledPlugins: Set<SettingsSection> = []) -> Bool {
        switch self {
        case .dashboard: true
        case .shelf: settings.fileShelfEnabled || settings.contextNotesEnabled
        case .clipboard: settings.clipboardHistoryEnabled
        case .aiMonitor: settings.aiProgressEnabled
        case .download: settings.downloaderEnabled
        case .agenda: settings.calendarEnabled || settings.weatherEnabled
        case .mail: settings.mailEnabled
        case .quickNotes: settings.quickNotesEnabled
        case .agentChat: enabledPlugins.contains(.agentChat)
        case .orbit: enabledPlugins.contains(.orbit)
        case .devPorts: enabledPlugins.contains(.devPorts)
        case .shortcutsPanel: enabledPlugins.contains(.shortcutsPanel)
        case .markdownVault: enabledPlugins.contains(.markdownVault)
        case .volumeMixer: settings.volumeMixerEnabled
        case .toolbox: settings.toolboxEnabled
        case .system, .battery: settings.systemMonitorEnabled
        case .lockScreen: settings.lockScreenInfoEnabled
        case .keyboardSound: settings.keyboardEnabled
        }
    }
}

extension IslandModuleOrder {
    // Keep saved plugin positions when disabled without adding optional pages to the built-in defaults.
    static func includingPlugins(_ order: [Self], enabledPlugins: Set<SettingsSection>) -> [Self] {
        var result = normalized(order)
        if enabledPlugins.contains(.agentChat), !result.contains(.agentChat) { result.append(.agentChat) }
        if enabledPlugins.contains(.orbit), !result.contains(.orbit) { result.append(.orbit) }
        if enabledPlugins.contains(.devPorts), !result.contains(.devPorts) { result.append(.devPorts) }
        if enabledPlugins.contains(.shortcutsPanel), !result.contains(.shortcutsPanel) { result.append(.shortcutsPanel) }
        if enabledPlugins.contains(.markdownVault), !result.contains(.markdownVault) { result.append(.markdownVault) }
        return result
    }
}

struct IslandModuleNavigation {
    enum Direction: Int {
        case previous = -1
        case next = 1
    }

    private(set) var pendingSelection: IslandModule?

    mutating func select(
        _ module: IslandModule,
        selectedModule: IslandModule
    ) -> Bool {
        let module = module.navigationTarget
        let current = pendingSelection ?? selectedModule.navigationTarget
        guard module != current else { return false }
        pendingSelection = module
        return true
    }

    func adjacentTarget(
        in direction: Direction,
        selectedModule: IslandModule,
        settings: FeatureSettings,
        enabledPlugins: Set<SettingsSection> = [],
        isRightToLeft: Bool = false
    ) -> IslandModule {
        let order = IslandModule.enabledOrder(settings, enabledPlugins: enabledPlugins)
        let current = pendingSelection ?? selectedModule.navigationTarget
        let index = order.firstIndex(of: current) ?? 0
        let offset = isRightToLeft ? -direction.rawValue : direction.rawValue
        return order[(index + offset + order.count) % order.count]
    }

    mutating func takePendingSelection() -> IslandModule? {
        defer { pendingSelection = nil }
        return pendingSelection
    }
}

struct IslandModuleLayout: Equatable {
    let islandSize: CGSize
    let panelSize: CGSize

    /// Returns the same layout with both widths replaced. Voice recording follows the collapsed
    /// pill's overflow width (notch + wings on notched screens) instead of a fixed constant.
    func matchingWidth(_ width: CGFloat) -> IslandModuleLayout {
        IslandModuleLayout(
            islandSize: CGSize(width: width, height: islandSize.height),
            panelSize: CGSize(width: width, height: panelSize.height)
        )
    }

    private static let unifiedIslandWidth: CGFloat = 776
    private static let unifiedPanelWidth: CGFloat = 776

    /// All module pages share the width of the combined monitor navigation.
    static let standard = IslandModuleLayout(
        islandSize: CGSize(width: unifiedIslandWidth, height: 340),
        panelSize: CGSize(width: unifiedPanelWidth, height: 344)
    )
    private static let expandedChromeHeight = IslandDashboardLayout.contentTopInset
        + IslandDashboardLayout.mediaHeaderHeight
        + IslandDashboardLayout.toolbarHeight
        + IslandDashboardLayout.toolbarBottomInset
    private static let moduleVerticalInsets = IslandSurfaceGeometry.moduleInset * 2
    private static let panelHeightAllowance: CGFloat = 4
    /// Fixed-height modules size the surface to their rendered content instead of inheriting
    /// the standard panel's unused vertical space.
    private static func compactModule(
        contentHeight: CGFloat,
        islandWidth: CGFloat = unifiedIslandWidth
    ) -> IslandModuleLayout {
        let islandHeight = expandedChromeHeight + contentHeight + moduleVerticalInsets
        return IslandModuleLayout(
            islandSize: CGSize(width: islandWidth, height: islandHeight),
            panelSize: CGSize(width: unifiedPanelWidth, height: islandHeight + panelHeightAllowance)
        )
    }

    static let toolbox = compactModule(contentHeight: 136)
    static let mechanicalToolbox = compactModule(contentHeight: 160)
    static let download = compactModule(contentHeight: 170)
    static let agenda = compactModule(contentHeight: 160)
    /// Tall modules share the former CPU monitor height to keep their panel geometry consistent.
    static let system = compactModule(contentHeight: 401)
    /// Shelf content keeps its fixed budget below the shared chrome and scrolls when it contains more files.
    static let shelfContentHeight: CGFloat = 355
    static let shelfShareWidth: CGFloat = 84
    static let shelfColumnSpacing: CGFloat = 6
    static let shelf = compactModule(contentHeight: shelfContentHeight)
    /// Clipboard: taller than standard so more items are visible at once, reducing scrolling.
    /// Width matches standard; only the island body is taller.
    static let clipboard = compactModule(contentHeight: shelfContentHeight)
    static let ai = system
    static let battery = system
    static let keyboardSound = system
    static let notes = system
    static let mail = system
    /// Dashboard height follows the fixed crown chrome and rendered activity-card grid.
    /// The arithmetic lives in `IslandDashboardLayout` (ZislaKit) so it is unit-testable and
    /// stays clamped above the crown's black → glass transition.
    /// Voice recording keeps the collapsed pill's width and only adds one transcript line below.
    static let voiceRecording = IslandModuleLayout(
        islandSize: CGSize(width: 240, height: 54),
        panelSize: CGSize(width: 240, height: 58)
    )

    static func compactSurface(
        collapsedSize: CGSize, overflowWidth: CGFloat, edge: IslandEdge,
        locale: Locale = AppLocalization.currentLanguage.locale
    ) -> IslandModuleLayout {
        if edge.isVertical {
            let size = CGSize(width: 320, height: max(80, collapsedSize.height))
            return IslandModuleLayout(islandSize: size, panelSize: size)
        }
        let height = collapsedSize.height + VoiceRecordingIslandGeometry.transcriptRowHeight
        let textWidth = TransientNoticeMetrics.textWidth(of: AppLocalization.string("正在聆听…", locale: locale))
        let width = max(70, overflowWidth, ceil(textWidth) + TransientNoticeMetrics.rowHorizontalPadding * 2)
        return IslandModuleLayout(
            islandSize: CGSize(width: width, height: height),
            panelSize: CGSize(width: width, height: height + 4)
        )
    }
    /// Mirror uses a square panel so the camera preview maintains its natural aspect ratio without cropping.
    static let mirror = IslandModuleLayout(
        islandSize: CGSize(width: 640, height: 640),
        panelSize: CGSize(width: 640, height: 644)
    )
    static let teleprompter = IslandModuleLayout(
        islandSize: CGSize(width: 760, height: 640),
        panelSize: CGSize(width: 760, height: 644)
    )
    static let glide = IslandModuleLayout(
        islandSize: CGSize(width: 460, height: 124),
        panelSize: CGSize(width: 460, height: 128)
    )
    static func glide(
        collapsedSize: CGSize,
        mode: GlidePresentationMode = .composer,
        hasDetail: Bool
    ) -> IslandModuleLayout {
        let width = max(mode == .voiceOnly ? 320 : 460, collapsedSize.width)
        let rows: CGFloat = mode == .voiceOnly ? 28 : 52 + (hasDetail ? 28 : 0)
        let height = max(28, collapsedSize.height) + rows
        return IslandModuleLayout(
            islandSize: CGSize(width: width, height: height),
            panelSize: CGSize(width: width, height: height + 4)
        )
    }

    /// Resolves the current layout. Dashboard height follows its rendered activity-card rows.
    nonisolated static func resolved(
        for module: IslandModule,
        dashboardCardCount: Int,
        contentTopInset: CGFloat = IslandDashboardLayout.contentTopInset,
        controlStyle: IslandControlStyle = .flat
    ) -> IslandModuleLayout {
        let layout: IslandModuleLayout
        if module == .dashboard {
            // Empty and single-card dashboards are clamped to the crown floor instead of falling back
            // to `.standard`: a fixed 340pt left a large black gap under the toolbar, while shrinking to
            // pure content height (~129pt for one card) sank the whole island inside the 132pt black
            // crown, hiding the frosted glass and the bottom corner radius.
            let islandHeight = min(
                IslandDashboardLayout.contentHeight(cardCount: dashboardCardCount),
                IslandModuleLayout.keyboardSound.islandSize.height
            )
            layout = IslandModuleLayout(
                islandSize: CGSize(width: unifiedIslandWidth, height: islandHeight),
                panelSize: CGSize(width: unifiedPanelWidth, height: islandHeight + 4)
            )
        } else if module == .toolbox && controlStyle == .skeuomorphic {
            layout = .mechanicalToolbox
        } else {
            layout = module.layout
        }
        let additionalHeight = contentTopInset - IslandDashboardLayout.contentTopInset
        return IslandModuleLayout(
            islandSize: CGSize(width: layout.islandSize.width, height: layout.islandSize.height + additionalHeight),
            panelSize: CGSize(width: layout.panelSize.width, height: layout.panelSize.height + additionalHeight)
        )
    }
}
