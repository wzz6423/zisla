import Foundation

/// Display duration of the side notice for persistent collapsed-state activity (playing / AI running·queued).
public enum ActivityNoticeDisplayDuration: String, Codable, CaseIterable, Sendable, Equatable {
    case threeSeconds
    case fiveSeconds
    case tenSeconds
    case thirtySeconds
    case always

    /// Expiry seconds used for enqueueing; `always` is `nil`, meaning it persists until the activity ends.
    public var expiresAfter: Double? {
        switch self {
        case .threeSeconds: 3
        case .fiveSeconds: 5
        case .tenSeconds: 10
        case .thirtySeconds: 30
        case .always: nil
        }
    }

    public var menuTitle: String {
        switch self {
        case .threeSeconds: "3 秒"
        case .fiveSeconds: "5 秒"
        case .tenSeconds: "10 秒"
        case .thirtySeconds: "30 秒"
        case .always: "始终显示"
        }
    }
}

/// Display duration of the side notice when system Focus mode changes.
public enum FocusModeNoticeDisplayDuration: String, Codable, CaseIterable, Sendable, Equatable {
    case threeSeconds
    case always

    public var expiresAfter: Double? {
        switch self {
        case .threeSeconds: 3
        case .always: nil
        }
    }

    public var menuTitle: String {
        switch self {
        case .threeSeconds: "3 秒"
        case .always: "始终显示"
        }
    }
}

/// Default time before the clipboard assistant disappears automatically.
public enum ClipboardAssistantDisplayDuration: String, Codable, CaseIterable, Sendable, Equatable {
    case threeSeconds
    case fiveSeconds
    case sevenSeconds
    case never

    public var expiresAfter: Double? {
        switch self {
        case .threeSeconds: 3
        case .fiveSeconds: 5
        case .sevenSeconds: 7
        case .never: nil
        }
    }

    public var menuTitle: String {
        switch self {
        case .threeSeconds: "3 秒"
        case .fiveSeconds: "5 秒"
        case .sevenSeconds: "7 秒"
        case .never: "永不"
        }
    }
}

/// Appearance mode for regular UI and the expanded Dynamic Island's day/night surface tone.
/// Island panels keep dark foreground chrome for legibility in both modes.
public enum AppearanceMode: String, Codable, CaseIterable, Sendable, Equatable {
    case system
    case light
    case dark

    public var menuTitle: String {
        switch self {
        case .system: "跟随系统"
        case .light: "浅色"
        case .dark: "深色"
        }
    }
}

/// Target update channel for both automatic and manual checks.
public enum UpdateChannel: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case release
    case preview

    public var menuTitle: String {
        switch self {
        case .release: "Release"
        case .preview: "Preview"
        }
    }

    public var detail: String {
        switch self {
        case .release: "最新正式发布版本"
        case .preview: "最新预览构建，可能包含未稳定功能"
        }
    }
}

/// Music display style in the collapsed Dynamic Island.
public enum MediaCompactStyle: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case compact
    case detailed

    public var title: String {
        switch self {
        case .compact: "简洁模式"
        case .detailed: "详细模式"
        }
    }

    public var detail: String {
        switch self {
        case .compact: "仅在刘海两侧显示封面与音浪"
        case .detailed: "左侧封面、歌名与歌手，右侧音浪与滚动歌词"
        }
    }
}

/// Skip interval for the media header's backward and forward buttons.
public enum MediaSeekStep: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case off
    case fiveSeconds
    case tenSeconds
    case fifteenSeconds
    case thirtySeconds
    case sixtySeconds

    public var seconds: Int? {
        switch self {
        case .off: nil
        case .fiveSeconds: 5
        case .tenSeconds: 10
        case .fifteenSeconds: 15
        case .thirtySeconds: 30
        case .sixtySeconds: 60
        }
    }

    public var backwardSymbol: String? {
        seconds.map { "gobackward.\($0)" }
    }

    public var forwardSymbol: String? {
        seconds.map { "goforward.\($0)" }
    }

    public var title: String {
        switch self {
        case .off: "已关闭"
        case .fiveSeconds: "5 秒"
        case .tenSeconds: "10 秒"
        case .fifteenSeconds: "15 秒"
        case .thirtySeconds: "30 秒"
        case .sixtySeconds: "60 秒"
        }
    }
}

/// macOS Accessibility Background Sounds names used by the system asset catalog.
public enum SystemBackgroundSound: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case pinkNoise = "PinkNoise"
    case brownNoise = "BrownNoise"
    case whiteNoise = "WhiteNoise"
    // Compatibility with the name saved by macOS 14 and earlier.
    case balancedNoise = "BalancedNoise"
    case brightNoise = "BrightNoise"
    case darkNoise = "DarkNoise"
    case ocean = "Ocean"
    case rain = "Rain"
    case stream = "Stream"
    case night = "Night"
    case fire = "Fire"
    case babble = "Babble"
    case steam = "Steam"
    case airplane = "Airplane"
    case boat = "Boat"
    case bus = "Bus"
    case train = "Train"
    case rainOnRoof = "RainOnRoof"
    case quietNight = "QuietNight"

    public static let allCases: [Self] = [
        .pinkNoise, .brownNoise, .whiteNoise,
        .balancedNoise, .brightNoise, .darkNoise,
        .ocean, .rain, .stream, .night, .fire, .babble, .steam,
        .airplane, .boat, .bus, .train, .rainOnRoof, .quietNight,
    ]

    public var title: String {
        switch self {
        case .pinkNoise: "粉红噪声"
        case .brownNoise: "棕色噪声"
        case .whiteNoise: "白噪声"
        case .balancedNoise: "平衡噪声"
        case .brightNoise: "亮噪声"
        case .darkNoise: "暗噪声"
        case .ocean: "海洋"
        case .rain: "雨声"
        case .stream: "溪流"
        case .night: "夜晚"
        case .fire: "火苗"
        case .babble: "嘈杂声"
        case .steam: "蒸汽"
        case .airplane: "飞机"
        case .boat: "船"
        case .bus: "公交车"
        case .train: "火车"
        case .rainOnRoof: "屋顶雨声"
        case .quietNight: "静夜"
        }
    }
}

public enum MailCompactStyle: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case compact
    case detailed

    public var title: String {
        switch self {
        case .compact: "简洁模式"
        case .detailed: "详细模式"
        }
    }

    public var detail: String {
        switch self {
        case .compact: "左侧邮件图标，右侧新邮件数量"
        case .detailed: "左侧主题，右侧发件人与新邮件数量"
        }
    }
}

public enum IslandControlStyle: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case skeuomorphic
    case flat

    public var title: String {
        switch self {
        case .skeuomorphic: "拟物"
        case .flat: "扁平"
        }
    }
}

/// Visual style of the Dynamic Island surface.
public enum IslandVisualStyle: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    /// Existing smoky frosted glass; preserves the historical default look.
    case frosted
    /// More translucent transmissive glass, close to macOS 27 Liquid Glass.
    case transparent

    public var title: String {
        switch self {
        case .frosted: "磨砂玻璃"
        case .transparent: "Liquid Glass"
        }
    }

    public var detail: String {
        switch self {
        case .frosted: "可视化更好"
        case .transparent: "更美观"
        }
    }
}

/// Background of the collapsed notch surface.
public enum IslandNotchBackground: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case black
    case frosted
    case liquidGlass = "liquidGlassCrown"

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let rawValue = try container.decode(String.self)
        if rawValue == "liquidGlass" {
            self = .frosted
            return
        }
        guard let value = Self(rawValue: rawValue) else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unknown island notch background: \(rawValue)"
            )
        }
        self = value
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    public var title: String {
        switch self {
        case .black: "黑色"
        case .frosted: "磨砂玻璃"
        case .liquidGlass: "Liquid Glass"
        }
    }

    public var detail: String {
        switch self {
        case .black: "收起时保留刘海外观"
        case .frosted: "收起时显示磨砂玻璃背景"
        case .liquidGlass: "收起时上侧黑色，下侧透明"
        }
    }
}

/// The system Now Playing source the media module should follow; automatic mode keeps the current system target.
public enum MediaSourcePreference: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case automatic
    case appleMusic
    case spotify
    case qqMusic
    case amazonMusic
    case cider

    public var title: String {
        switch self {
        case .automatic: "自动"
        case .appleMusic: "Apple Music"
        case .spotify: "Spotify"
        case .qqMusic: "QQ 音乐"
        case .amazonMusic: "Amazon Music"
        case .cider: "Cider"
        }
    }

    public var detail: String {
        switch self {
        case .automatic: "跟随系统当前正在播放的媒体"
        default: "仅显示和控制所选播放器的媒体"
        }
    }

    public var bundleIdentifiers: [String] {
        switch self {
        case .automatic: []
        case .appleMusic: ["com.apple.Music"]
        case .spotify: ["com.spotify.client"]
        case .qqMusic: ["com.tencent.QQMusicMac"]
        case .amazonMusic: ["com.amazon.music"]
        case .cider: ["sh.cider.genten.mac", "sh.cider.genten"]
        }
    }

    public var bundleIdentifier: String? { bundleIdentifiers.first }

    public func matches(bundleIdentifier: String?) -> Bool {
        guard !bundleIdentifiers.isEmpty else { return true }
        guard let bundleIdentifier else { return false }
        return bundleIdentifiers.contains(bundleIdentifier)
    }
}

/// Metrics that can be pinned individually to the menu bar and jump to the system monitor panel on click.
public enum SystemMonitorMenuBarMetric: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case cpu
    case gpu
    case memory
    case disk
    case network
    case fan

    public var menuTitle: String {
        switch self {
        case .cpu: "CPU"
        case .gpu: "GPU"
        case .memory: "内存"
        case .disk: "磁盘"
        case .network: "网络"
        case .fan: "风扇"
        }
    }

    public var requiresFullMenuBarRow: Bool {
        self == .network || self == .fan
    }

    public var symbolName: String {
        switch self {
        case .cpu: "cpu"
        case .gpu: "memorychip"
        case .memory: "memorychip"
        case .disk: "internaldrive"
        case .network: "network"
        case .fan: "fan"
        }
    }
}

public enum StatusIconDestination: String, Codable, CaseIterable, Sendable, Equatable {
    case menuBar
    case island

    public var menuTitle: String {
        switch self {
        case .menuBar: "状态栏"
        case .island: "灵动岛"
        }
    }
}

/// Display style of the menu bar monitor status items.
public enum SystemMonitorMenuBarDisplayStyle: String, Codable, CaseIterable, Sendable, Equatable {
    case detailed
    case compact

    public var menuTitle: String {
        switch self {
        case .detailed: "详细"
        case .compact: "紧凑"
        }
    }
}

public enum SystemMonitorMenuBarLayout: String, Codable, CaseIterable, Sendable, Equatable {
    case individual
    case stacked
    case both
    case none

    public var individualEnabled: Bool {
        get { self == .individual || self == .both }
        set {
            self = newValue ? (stackedEnabled ? .both : .individual) : (stackedEnabled ? .stacked : .none)
        }
    }

    public var stackedEnabled: Bool {
        get { self == .stacked || self == .both }
        set {
            self = newValue ? (individualEnabled ? .both : .stacked) : (individualEnabled ? .individual : .none)
        }
    }

    public var menuTitle: String {
        switch self {
        case .individual: "独立"
        case .stacked: "合并"
        case .both: "独立与合并"
        case .none: "无"
        }
    }
}

public enum SystemMonitorCombinedIconMetric: String, Codable, CaseIterable, Sendable, Equatable {
    case cpu
    case gpu
    case memory
    case volume
    case brightness

    public var menuTitle: String {
        switch self {
        case .cpu: "CPU"
        case .gpu: "GPU"
        case .memory: "内存"
        case .volume: "音量"
        case .brightness: "屏幕亮度"
        }
    }
}

public enum SystemMonitorMenuBarRows {
    public static func selecting(
        _ metric: SystemMonitorMenuBarMetric,
        atRow rowIndex: Int,
        slot metricIndex: Int,
        in rows: [[SystemMonitorMenuBarMetric]]
    ) -> [[SystemMonitorMenuBarMetric]] {
        guard rows.count == 2,
              rows.indices.contains(rowIndex),
              rows[rowIndex].indices.contains(metricIndex)
        else { return rows }

        var updated = rows
        let current = updated[rowIndex][metricIndex]
        if let sourceRow = updated.indices.first(where: { updated[$0].contains(metric) }),
           let sourceIndex = updated[sourceRow].firstIndex(of: metric) {
            updated[sourceRow][sourceIndex] = current
        }
        updated[rowIndex][metricIndex] = metric
        return normalized(top: updated[0], bottom: updated[1])
    }

    public static func normalized(
        top: [SystemMonitorMenuBarMetric],
        bottom: [SystemMonitorMenuBarMetric]
    ) -> [[SystemMonitorMenuBarMetric]] {
        var seen: Set<SystemMonitorMenuBarMetric> = []
        let topRow = Array(top.filter { seen.insert($0).inserted }.prefix(2))
        seen = Set(topRow)
        let bottomRow = Array(bottom.filter { seen.insert($0).inserted }.prefix(2))
        var rows = [topRow, bottomRow]
        let wideMetrics = rows.flatMap { $0 }.filter(\.requiresFullMenuBarRow)
        if wideMetrics.count == 2 {
            return wideMetrics.map { [$0] }
        }
        var counts = rows.map { max(1, $0.count) }
        if let wide = wideMetrics.first {
            let wideRow = rows[0].contains(wide) ? 0 : 1
            let otherRow = 1 - wideRow
            rows[otherRow] += rows[wideRow].filter { $0 != wide }
            rows[wideRow] = [wide]
            counts[otherRow] = min(2, counts.reduce(0, +) - 1)
            counts[wideRow] = 1
        } else if counts.reduce(0, +) == 3 {
            counts = [2, 2]
        }
        return resized(rows, counts: counts)
    }

    public static func availableCounts(
        top: [SystemMonitorMenuBarMetric],
        bottom: [SystemMonitorMenuBarMetric]
    ) -> [Int] {
        let wideCount = normalized(top: top, bottom: bottom).joined().filter(\.requiresFullMenuBarRow).count
        return wideCount == 2 ? [2] : wideCount == 1 ? [2, 3] : [2, 4]
    }

    public static func adjusted(
        top: [SystemMonitorMenuBarMetric],
        bottom: [SystemMonitorMenuBarMetric],
        count: Int
    ) -> [[SystemMonitorMenuBarMetric]] {
        let rows = normalized(top: top, bottom: bottom)
        let counts = rows.map { row in
            count <= 2 || row.contains(where: \.requiresFullMenuBarRow) ? 1 : 2
        }
        return resized(rows, counts: counts)
    }

    private static func resized(
        _ rows: [[SystemMonitorMenuBarMetric]],
        counts: [Int]
    ) -> [[SystemMonitorMenuBarMetric]] {
        var result = zip(rows, counts).map { row, count in Array(row.prefix(count)) }
        for rowIndex in result.indices {
            let available = SystemMonitorMenuBarMetric.allCases.filter {
                !result.joined().contains($0)
            }
            result[rowIndex].append(contentsOf: available.prefix(counts[rowIndex] - result[rowIndex].count))
        }
        return result
    }
}

public enum VoiceRecordingCleanupPolicy: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case sevenDays
    case fifteenDays
    case thirtyDays
    case never

    public var menuTitle: String {
        switch self {
        case .sevenDays: "7 天"
        case .fifteenDays: "15 天"
        case .thirtyDays: "30 天"
        case .never: "永不清理"
        }
    }

    public var daysThreshold: Int? {
        switch self {
        case .sevenDays: 7
        case .fifteenDays: 15
        case .thirtyDays: 30
        case .never: nil
        }
    }
}

public enum SystemCleanupScope: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case trustedOnly
    case all

    public var menuTitle: String {
        switch self {
        case .trustedOnly: "仅可信"
        case .all: "全部（包含需人工复核）"
        }
    }
}

public enum ScreenshotHotkeyDefaults {
    public static let currentVersion = 3
    public static let smartRegionID = "region"
    public static let capture = VoiceInputHotkeyPreset(
        keyCode: 18,
        carbonModifiers: 0x1000,
        keyDisplayName: "1"
    )
    public static let pin = VoiceInputHotkeyPreset(
        keyCode: 18,
        carbonModifiers: 0x1000,
        keyDisplayName: "1"
    )
    public static let longCapture = VoiceInputHotkeyPreset(
        keyCode: 19,
        carbonModifiers: 0x1000,
        keyDisplayName: "2"
    )
    public static let stash = longCapture
    public static let editorLongCapture = VoiceInputHotkeyPreset(
        keyCode: 11, carbonModifiers: 0x1000, keyDisplayName: "B"
    )
    public static let tools: [String: VoiceInputHotkeyPreset] = [
        "rectangle": .init(keyCode: 20, carbonModifiers: 0x1000, keyDisplayName: "3"),
        "ellipse": .init(keyCode: 21, carbonModifiers: 0x1000, keyDisplayName: "4"),
        "brush": .init(keyCode: 23, carbonModifiers: 0x1000, keyDisplayName: "5"),
        "highlighter": .init(keyCode: 22, carbonModifiers: 0x1000, keyDisplayName: "6"),
        "arrow": .init(keyCode: 26, carbonModifiers: 0x1000, keyDisplayName: "7"),
        "number": .init(keyCode: 28, carbonModifiers: 0x1000, keyDisplayName: "8"),
        "text": .init(keyCode: 25, carbonModifiers: 0x1000, keyDisplayName: "9"),
        "mosaic": .init(keyCode: 29, carbonModifiers: 0x1000, keyDisplayName: "0"),
        "extraction": .init(keyCode: 0, carbonModifiers: 0x1000, keyDisplayName: "A"),
        smartRegionID: .init(keyCode: 8, carbonModifiers: 0x1000, keyDisplayName: "C"),
    ]
    static let versionOneTools: [String: VoiceInputHotkeyPreset] = [
        "rectangle": .init(keyCode: 20, carbonModifiers: 0x1000, keyDisplayName: "3"),
        "ellipse": .init(keyCode: 21, carbonModifiers: 0x1000, keyDisplayName: "4"),
        "brush": .init(keyCode: 23, carbonModifiers: 0x1000, keyDisplayName: "5"),
        "arrow": .init(keyCode: 22, carbonModifiers: 0x1000, keyDisplayName: "6"),
        "number": .init(keyCode: 26, carbonModifiers: 0x1000, keyDisplayName: "7"),
        "text": .init(keyCode: 28, carbonModifiers: 0x1000, keyDisplayName: "8"),
        "mosaic": .init(keyCode: 25, carbonModifiers: 0x1000, keyDisplayName: "9"),
    ]
    static let legacyTools: [String: VoiceInputHotkeyPreset] = [
        "rectangle": .init(keyCode: 21, carbonModifiers: 0x1000, keyDisplayName: "4"),
        "ellipse": .init(keyCode: 23, carbonModifiers: 0x1000, keyDisplayName: "5"),
        "brush": .init(keyCode: 22, carbonModifiers: 0x1000, keyDisplayName: "6"),
        "arrow": .init(keyCode: 26, carbonModifiers: 0x1000, keyDisplayName: "7"),
        "number": .init(keyCode: 28, carbonModifiers: 0x1000, keyDisplayName: "8"),
        "text": .init(keyCode: 25, carbonModifiers: 0x1000, keyDisplayName: "9"),
        "mosaic": .init(keyCode: 29, carbonModifiers: 0x1000, keyDisplayName: "0"),
    ]
    static let previousTools: [String: VoiceInputHotkeyPreset] = [
        "rectangle": .init(keyCode: 23, carbonModifiers: 0x1000, keyDisplayName: "5"),
        "ellipse": .init(keyCode: 22, carbonModifiers: 0x1000, keyDisplayName: "6"),
        "brush": .init(keyCode: 26, carbonModifiers: 0x1000, keyDisplayName: "7"),
        "arrow": .init(keyCode: 28, carbonModifiers: 0x1000, keyDisplayName: "8"),
        "number": .init(keyCode: 25, carbonModifiers: 0x1000, keyDisplayName: "9"),
        "text": .init(keyCode: 29, carbonModifiers: 0x1000, keyDisplayName: "0"),
        "mosaic": .init(keyCode: 22, carbonModifiers: 0x1200, keyDisplayName: "6"),
    ]
}

public enum CompactStatusPriority: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case transient
    case updateAvailable
    case mail
    case videoDownload
    case browserDownload
    case meeting
    case focusCountdown
    case toolboxReminder
    case aiActivity
    case aiAccountBalance
    case media
    case focusMode
    case systemMonitor

    public static let defaultOrder: [Self] = [
        .transient,
        .videoDownload,
        .browserDownload,
        .mail,
        .meeting,
        .focusCountdown,
        .focusMode,
        .aiActivity,
        .aiAccountBalance,
        .media,
        .toolboxReminder,
        .updateAvailable,
        .systemMonitor,
    ]

    public var title: String {
        switch self {
        case .transient: "临时提示"
        case .updateAvailable: "可用更新"
        case .mail: "新邮件"
        case .videoDownload: "视频下载"
        case .browserDownload: "浏览器下载"
        case .meeting: "会议倒计时"
        case .focusCountdown: "专注倒计时"
        case .toolboxReminder: "工具箱提醒"
        case .aiActivity: "AI 活动"
        case .aiAccountBalance: "账户剩余额度"
        case .media: "正在播放"
        case .focusMode: "专注模式"
        case .systemMonitor: "系统监控"
        }
    }

    public static func normalized(_ priorities: [Self]) -> [Self] {
        var seen: Set<Self> = []
        let uniquePriorities = priorities.filter { seen.insert($0).inserted }
        var result = uniquePriorities + defaultOrder.filter { !seen.contains($0) }
        if !seen.contains(.meeting) {
            result.removeAll { $0 == .meeting }
            result.insert(.meeting, at: result.firstIndex(of: .focusCountdown)!)
        }
        return result
    }
}

/// User-facing order of the expandable Dynamic Island modules.
public enum IslandModuleOrder: String, Codable, CaseIterable, Sendable, Equatable, Hashable {
    case dashboard
    case shelf
    case clipboard
    case download
    case agenda
    case toolbox
    case quickNotes
    case aiMonitor
    case keyboardSound
    case mail
    case system
    case battery
    case pdf
    case volumeMixer
    case agentChat = "plugin:dev.zisla.agent-chat"
    case orbit = "plugin:dev.zisla.orbit"
    case devPorts = "plugin:dev.zisla.dev-ports"
    case shortcutsPanel = "plugin:dev.zisla.shortcuts-panel"
    case markdownVault = "plugin:dev.zisla.markdown-vault"

    public static let defaultOrder: [Self] = [
        .dashboard, .shelf, .clipboard, .download, .agenda, .toolbox,
        .quickNotes, .aiMonitor, .keyboardSound, .mail, .system, .volumeMixer,
    ]

    public static func normalized(_ order: [Self]) -> [Self] {
        var seen: Set<Self> = []
        return order.map { module in
            switch module {
            case .battery: .system
            case .pdf: .volumeMixer
            default: module
            }
        }.filter { seen.insert($0).inserted }
            + defaultOrder.filter { !seen.contains($0) }
    }

    public static func normalized(rawValues: [String]) -> [Self] {
        normalized(rawValues.compactMap(Self.init(rawValue:)))
    }

    public var title: String {
        switch self {
        case .dashboard: "首页"
        case .shelf: "中转站"
        case .clipboard: "剪贴板"
        case .download: "下载"
        case .agenda: "天气日程"
        case .toolbox: "小工具"
        case .quickNotes: "随记"
        case .aiMonitor: "AI 信息"
        case .keyboardSound: "键盘信息"
        case .mail: "邮件"
        case .system: "CPU"
        case .battery: "电池"
        case .pdf: "PDF 工具"
        case .volumeMixer: "应用音量混音器"
        case .agentChat: "Luma"
        case .orbit: "Orbit"
        case .devPorts: "Harbor"
        case .shortcutsPanel: "Relay"
        case .markdownVault: "本地 Markdown"
        }
    }
}

public enum BatteryPowerMode: Int, Codable, CaseIterable, Sendable {
    case automatic = 0
    case lowPower = 1
    case highPower = 2

    public var menuTitle: String {
        switch self {
        case .automatic: "自动"
        case .lowPower: "省电"
        case .highPower: "高性能"
        }
    }
}

public struct DevPortsSettings: Codable, Equatable, Sendable {
    public static let defaultMinPort = 1024
    public static let defaultMaxPort = 65535
    public static let fixedRefreshIntervalSeconds = 15

    public var minPort: Int
    public var maxPort: Int
    public var ignoredPorts: [Int]
    public var showSystemPorts: Bool
    public var showCollapsedBadge: Bool

    public static let `default` = Self()

    public init(
        minPort: Int = defaultMinPort,
        maxPort: Int = defaultMaxPort,
        ignoredPorts: [Int] = [],
        showSystemPorts: Bool = false,
        showCollapsedBadge: Bool = false
    ) {
        self.minPort = minPort
        self.maxPort = maxPort
        self.ignoredPorts = ignoredPorts
        self.showSystemPorts = showSystemPorts
        self.showCollapsedBadge = showCollapsedBadge
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = Self.default
        minPort = try container.decodeIfPresent(Int.self, forKey: .minPort) ?? defaults.minPort
        maxPort = try container.decodeIfPresent(Int.self, forKey: .maxPort) ?? defaults.maxPort
        ignoredPorts = try container.decodeIfPresent([Int].self, forKey: .ignoredPorts) ?? defaults.ignoredPorts
        showSystemPorts = try container.decodeIfPresent(Bool.self, forKey: .showSystemPorts) ?? defaults.showSystemPorts
        showCollapsedBadge = try container.decodeIfPresent(Bool.self, forKey: .showCollapsedBadge) ?? defaults.showCollapsedBadge
    }

    public func normalized() -> Self {
        let clampedMin = min(max(minPort, 1), 65535)
        let clampedMax = min(max(maxPort, 1), 65535)
        let low = min(clampedMin, clampedMax)
        let high = max(clampedMin, clampedMax)
        let cleanedIgnored = Array(Set(ignoredPorts.filter { (1...65535).contains($0) })).sorted()
        return Self(
            minPort: low,
            maxPort: high,
            ignoredPorts: cleanedIgnored,
            showSystemPorts: showSystemPorts,
            showCollapsedBadge: showCollapsedBadge
        )
    }
}

public struct FeatureSettings: Codable, Equatable, Sendable {
    public var mediaEnabled: Bool
    public var mediaSource: MediaSourcePreference
    public var fileShelfEnabled: Bool
    public var shelfLANTransferEnabled: Bool
    public var desktopPinsEnabled: Bool
    public var fileShelfShakeEnabled: Bool
    public var shelfDropPresetsEnabled: Bool
    public var shelfDropPresets: [ShelfDropPreset]
    public var aiProgressEnabled: Bool
    public var aiMonitoredProviders: Set<AIProvider>
    public var downloaderEnabled: Bool
    public var calendarEnabled: Bool
    public var toolboxEnabled: Bool
    public var timedIdleSleepPreventionEnabled: Bool
    public var pdfToolsEnabled: Bool
    public var imageToolsEnabled: Bool
    public var audioToolsEnabled: Bool
    public var volumeMixerEnabled: Bool
    public var applicationVolumeMixingEnabled: Bool
    public var systemAVControls: SystemAVControlSettings
    public var toolboxReminderEnabled: Bool
    /// Whether to show a countdown in the collapsed Dynamic Island during Focus sessions.
    public var focusCountdownIslandEnabled: Bool
    /// Whether to show the source icon and percentage in the collapsed Dynamic Island during browser downloads.
    public var browserDownloadIslandEnabled: Bool
    /// Whether to show the source platform logo and percentage in the collapsed Dynamic Island while the native downloader is active.
    public var videoDownloadIslandEnabled: Bool
    public var systemMonitorEnabled: Bool
    public var systemCleanupPolicy: VoiceRecordingCleanupPolicy
    public var systemCleanupScope: SystemCleanupScope
    public var trashCleanupPolicy: VoiceRecordingCleanupPolicy
    public var automaticPowerModeEnabled: Bool
    public var powerAdapterDefaultMode: BatteryPowerMode
    public var batteryDefaultMode: BatteryPowerMode
    public var lowBatteryPowerModeEnabled: Bool
    /// When enabled, System Monitor appends one sample per minute to a local history that the history window charts and can export as a spreadsheet.
    public var systemMetricsHistoryEnabled: Bool
    public var dailyBriefing: DailyBriefingSettings
    /// Whether zisla should play the selected macOS background sound locally.
    public var systemBackgroundSoundEnabled: Bool
    /// The macOS background sound selected for local playback.
    public var systemBackgroundSound: SystemBackgroundSound
    /// Whether playback stops when the Mac is locked, enters the screen saver, or sleeps.
    public var systemBackgroundSoundStopsWhenUnused: Bool
    /// When empty, no additional monitor status bar items are added.
    public var systemMonitorMenuBarMetrics: Set<SystemMonitorMenuBarMetric>
    /// Detailed mode retains the existing icon and horizontal readings; compact mode hides the icon and reduces font size.
    public var systemMonitorMenuBarDisplayStyle: SystemMonitorMenuBarDisplayStyle
    public var systemMonitorMenuBarLayout: SystemMonitorMenuBarLayout
    public var systemMonitorMenuBarTopRow: [SystemMonitorMenuBarMetric]
    public var systemMonitorMenuBarBottomRow: [SystemMonitorMenuBarMetric]
    public var systemMonitorMenuBarCombinedIconEnabled: Bool
    public var systemMonitorMenuBarCombinedIconMetric: SystemMonitorCombinedIconMetric
    public var systemMonitorMenuBarCombinedIconAppearance: SystemMonitorCombinedIconAppearance
    public var systemMonitorMenuBarHeadphoneOptions: SystemMonitorHeadphoneOptions
    /// Whether to show Zisla's menu bar icon separately; does not affect monitor status items.
    public var menuBarAppIconEnabled: Bool
    public var islandAppIconEnabled: Bool
    public var statusIconDestination: StatusIconDestination
    public var supportsStatusIconsInIsland: Bool {
        islandLayoutStyle == .pill && islandPlacement.mode == .custom
    }
    public func supportsStatusIconsInIsland(on displayIDs: [String]) -> Bool {
        guard displayIDs.count > 1 else { return supportsStatusIconsInIsland }
        return displayIDs.contains { id in
            let settings = islandDisplaySettings(for: id)
            return settings.mode == .pill && settings.placement.mode == .custom
        }
    }
    public var effectiveStatusIconDestination: StatusIconDestination {
        supportsStatusIconsInIsland ? statusIconDestination : .menuBar
    }
    public var supportsHeadphoneConnectionAnimation: Bool {
        effectiveStatusIconDestination == .menuBar
    }
    public var weatherEnabled: Bool
    public var lockScreenInfoEnabled: Bool
    /// User-defined text shown above the native lock-screen clock; empty string means nothing is shown.
    public var lockScreenMessage: String
    /// Whether to show the lunar calendar above the native lock-screen clock; can be shown alongside the custom message.
    public var lockScreenShowsLunar: Bool
    /// Whether to show an active Pomodoro timer card on the lock screen (omits custom timer names).
    public var lockScreenShowsPomodoro: Bool
    /// Whether to show a privacy-safe AI task status summary pill on the lock screen (provider icon, status, count only).
    public var lockScreenShowsAIStatus: Bool
    /// Whether to show connected Bluetooth accessory battery badges on the lock screen.
    public var lockScreenShowsBluetoothBatteries: Bool
    public var quickNotesEnabled: Bool
    /// Mail integration; users can disable it in Settings if they don't want inbox metadata to be read.
    public var mailEnabled: Bool
    /// An empty set means all configured system Mail.app accounts are synced.
    public var mailAccountNames: Set<String>
    public var mailCompactStyle: MailCompactStyle
    public var recommendedToolsEnabled: Bool
    public var recommendedToolsAutomaticUpdatesEnabled: Bool
    public var dependencyToolsAutomaticUpdatesEnabled: Bool
    public var updateChecksEnabled: Bool
    public var automaticDownloadEnabled: Bool
    /// Target channel for automatic and manual update checks.
    public var updateChannel: UpdateChannel
    /// Optional proxy URL used by local update, install, and network download tasks.
    public var networkProxyURL: String
    /// Whether local update, install, and network download tasks should use the configured proxy.
    public var networkProxyEnabled: Bool
    /// Whether to save clipboard text and images locally; users can disable it in Settings if concerned about sensitive content.
    public var clipboardHistoryEnabled: Bool
    public var clipboardHistoryCleanupPolicy: VoiceRecordingCleanupPolicy
    public var clipboardPasteQueueEnabled: Bool
    public var clipboardPasteQueueToggleHotkey: VoiceInputHotkeyPreset?
    public var clipboardPasteQueueHotkey: VoiceInputHotkeyPreset?
    public var clipboardPasteQueueClearHotkey: VoiceInputHotkeyPreset?
    private var clipboardPasteQueueDefaultHotkeyApplied: Bool
    private var clipboardPasteQueueControlDefaultsApplied: Bool
    /// Legacy setting retained for backward-compatible decoding; link detection is governed by Quick Actions.
    public var clipboardDetectionEnabled: Bool
    /// Whether copying shows the assistant toast with a recognized result and next-step action.
    public var clipboardAssistantEnabled: Bool
    /// Whether completed browser downloads and AirDrop transfers offer an Open Folder action.
    public var downloadCompletionFolderActionEnabled: Bool
    public var applicationOpenFailureMonitoringEnabled: Bool
    public var applicationOpenRepairEnabled: Bool {
        clipboardAssistantEnabled
            && (clipboardAssistantEnabledKinds.isEmpty || clipboardAssistantEnabledKinds.contains(.appCannotOpen))
    }
    public var applicationOpenFailureMonitoringActive: Bool {
        applicationOpenRepairEnabled && applicationOpenFailureMonitoringEnabled
    }
    /// Quick trigger hotkey firing the assistant's primary action while its toast is visible.
    /// Modifier-only presets fire on double-tap; ordinary combos fire on key-down.
    public var clipboardAssistantTriggerConfiguration: ClipboardAssistantTriggerConfiguration
    /// Closing a prompt remains independent of the primary and numbered action shortcuts.
    public var clipboardAssistantDismissConfiguration: ClipboardAssistantTriggerConfiguration
    /// Mouse side button (CGEvent button number, e.g. 3 = back) firing the primary action; `nil` disables it.
    public var clipboardAssistantMouseButton: Int?
    /// Bundle identifiers of apps whose copies never trigger the assistant toast.
    public var clipboardAssistantBlacklist: Set<String>
    /// Recognized content kinds; an empty set falls back to all kinds.
    public var clipboardAssistantEnabledKinds: Set<ClipboardAssistantKind>
    private var clipboardAssistantCurrencyDefaultApplied: Bool
    private var clipboardAssistantConversionDefaultApplied: Bool
    private var clipboardAssistantAppDefaultApplied: Bool
    private var clipboardAssistantServiceLookupDefaultApplied: Bool
    /// Payload version of the clipboard-assistant kind preferences. Bumped when a
    /// new kind ships so the decoder can enable it once for existing users instead
    /// of silently leaving it off or resurrecting kinds they turned off.
    public var clipboardAssistantKindSetVersion: Int
    /// Primary action and expanded-menu order for each recognized content kind.
    public var clipboardAssistantActionOrders: [ClipboardAssistantKind: [ClipboardAssistantActionKind]]
    /// Source priority when Quick Actions searches Quick Notes and Clipboard History for copied text.
    public var clipboardAssistantSavedContentPriority: ClipboardAssistantSavedContentPriority
    /// Engine used by the assistant's "search" action for copied text.
    public var clipboardAssistantSearchEngine: ClipboardAssistantSearchEngine
    public var clipboardAssistantCustomSearchURL: String
    /// Lightweight reminder mode: compact toast without buttons; tapping it performs the primary action.
    public var clipboardAssistantLightweightMode: Bool
    /// Default time before the clipboard assistant closes automatically.
    public var clipboardAssistantDisplayDuration: ClipboardAssistantDisplayDuration
    /// Whether assistant file saves should ask for a destination instead of using the shared download directory.
    public var clipboardAssistantPromptsForImageSaveLocation: Bool
    /// Hold left mouse button + right-click to copy the selection (simulated ⌘C); off by default.
    /// Requires input monitoring and accessibility permissions.
    public var clipboardAssistantMouseGestureEnabled: Bool
    public var contextNotesEnabled: Bool
    public var contextNoteHoldHotkey: VoiceInputHotkeyPreset
    public var sideNoticesEnabled: Bool
    /// Mirrors third-party macOS notification banners via event-driven Accessibility access.
    public var systemNotificationMirroringEnabled: Bool
    public var systemNotificationMirroringActive: Bool {
        sideNoticesEnabled && systemNotificationMirroringEnabled
    }
    public var userCareEnabled: Bool
    public var userCareReminderInterval: TimeInterval {
        didSet { userCareReminderInterval = UserCareInterval.normalized(userCareReminderInterval) }
    }
    /// Whether collapsed notice bars show their playback, download, or dismissal progress glow.
    public var collapsedProgressGlowEnabled: Bool
    public var collapsedIslandBubblesEnabled: Bool
    public var aiTaskResultSweepEnabled: Bool
    public var aiTaskInlineInteractionEnabled: Bool
    public var aiAccountBalanceNoticeEnabled: Bool
    public var aiAccountBalanceCompactStyle: MediaCompactStyle
    public var aiAccountBalancePinnedInCustomIsland: Bool
    public var aiAccountBalanceMonitoredProviders: Set<AIProvider>
    public var aiAccountBalanceDisplayedProviders: Set<AIProvider>
    public var aiAccountBalanceQoderRegions: Set<AIAccountBalanceQoderRegion>
    public var aiAccountBalanceMonitoredAntigravityGroups: Set<AIAccountBalanceAntigravityGroup>
    public var aiAccountBalanceDisplayedAntigravityGroups: Set<AIAccountBalanceAntigravityGroup>
    public var aiAccountBalanceMonitoredGeminiSources: Set<AIAccountBalanceGeminiSource>
    public var aiAccountBalanceDisplayedGeminiSources: Set<AIAccountBalanceGeminiSource>
    public var compactStatusPriority: [CompactStatusPriority]
    public var moduleOrder: [IslandModuleOrder]
    /// Temporarily suppresses system notifications pushed by Zisla itself (Pomodoro, etc.).
    public var notificationsMuted: Bool
    public var commandPaletteEnabled: Bool
    public var commandPaletteAppleShortcutsEnabled: Bool
    public var commandPaletteHotkey: VoiceInputHotkeyPreset
    public var hoverActivationEnabled: Bool
    public var windowPreviewsEnabled: Bool
    public var activityNoticeDisplayDuration: ActivityNoticeDisplayDuration
    /// An unset choice preserves the previous visibility for the current display configuration.
    public var idleIslandVisible: Bool?
    public var focusModeNoticeDisplayDuration: FocusModeNoticeDisplayDuration
    /// An empty set means activity notices appear on all currently connected displays.
    public var activityNoticeDisplayIDs: Set<UInt32>
    public var appearanceMode: AppearanceMode
    /// Whether to keep a pet beside the Dynamic Island (compatible with Codex hatch-pet format; pets sourced from codex-pets.net and similar community libraries).
    public var petEnabled: Bool
    /// Retains the fixed selection while daily rotation is active.
    public var petID: String
    public var petSelectionMode: PetSelectionMode
    /// A nil pool includes the whole library, including future imports.
    public var petRandomPool: Set<String>?
    /// A nil interval rotates at local midnight.
    public var petRotationInterval: TimeInterval? {
        didSet { petRotationInterval = petRotationInterval.map(UserCareInterval.normalized) }
    }
    /// Which side of the Dynamic Island the pet appears on.
    public var petSide: PetSide
    /// Whether the Dynamic Island shows lyrics and song info while music plays.
    public var mediaShowLyricsAndInfo: Bool
    /// Display style for the collapsed Dynamic Island when music is playing.
    public var mediaCompactStyle: MediaCompactStyle
    public var mediaVisualizationStyle: MediaVisualizationStyle
    /// Skip step for the media header's backward/forward buttons.
    public var mediaSeekStep: MediaSeekStep
    public var islandShowMoreInformation: Bool
    public var islandLayoutStyle: IslandLayoutStyle
    public var islandDisplaySettings: [String: IslandDisplaySettings]
    public var islandPlacement: IslandPlacement {
        didSet {
            if islandPlacement.mode == .custom {
                lastCustomIslandPlacement = islandPlacement
            }
        }
    }
    public private(set) var lastCustomIslandPlacement: IslandPlacement?
    public func islandPlacement(for mode: IslandPlacementMode) -> IslandPlacement? {
        mode == .camera ? IslandPlacement() : lastCustomIslandPlacement
    }
    public func islandDisplaySettings(for persistentID: String) -> IslandDisplaySettings {
        islandDisplaySettings[persistentID] ?? IslandDisplaySettings(
            mode: islandLayoutStyle == .pill ? .pill : .notch,
            placement: islandPlacement, lastCustomPlacement: lastCustomIslandPlacement
        )
    }
    public func showsIdleIsland(displayCount: Int) -> Bool {
        idleIslandVisible ?? (islandLayoutStyle == .pill || displayCount > 1)
    }
    public var supportsHidingIdleIsland: Bool {
        islandLayoutStyle.supportsHidingIdleIsland(at: islandPlacement.mode)
    }
    public func supportsHidingIdleIsland(on displayID: String) -> Bool {
        let display = islandDisplaySettings(for: displayID)
        return display.mode.layoutStyle?.supportsHidingIdleIsland(at: display.placement.mode) == true
    }
    public private(set) var islandPillWidth: Double
    public private(set) var islandPillHeight: Double
    public var islandEdgeInset: Double {
        didSet { islandEdgeInset = Self.islandDimension(islandEdgeInset, range: 0...64, fallback: 8) }
    }
    /// Visual style of the Dynamic Island surface.
    public var islandVisualStyle: IslandVisualStyle
    public var islandControlStyle: IslandControlStyle
    /// Whether the expanded Dynamic Island displays seasonal, festival, and regional scenery artwork.
    public var islandSceneryEnabled: Bool
    /// Region whose landmarks and local festivals decorate the expanded Dynamic Island.
    public var islandSceneryRegion: IslandSceneryRegion
    /// Controls automatic date/festival resolution or pins a specific season.
    public var islandSceneryMode: IslandSceneryMode
    /// Background of the collapsed notch surface.
    public var islandNotchBackground: IslandNotchBackground
    /// Whether the collapsed Dynamic Island floats above other windows; when off, it is covered by other windows and menu bar icons.
    public var islandCollapsedOnTop: Bool
    /// Trackpad two-finger horizontal swipe on the expanded header to switch enabled modules.
    public var islandGestureModuleSwipeEnabled: Bool
    /// Trackpad two-finger horizontal swipe on a collapsed media capsule to skip tracks.
    public var islandGestureMediaSwipeEnabled: Bool
    /// Trackpad two-finger horizontal swipe on a collapsed transient notice to dismiss it.
    public var islandGestureNoticeDismissEnabled: Bool
    public var hasAnyIslandGestureEnabled: Bool {
        islandGestureModuleSwipeEnabled
            || islandGestureMediaSwipeEnabled
            || islandGestureNoticeDismissEnabled
    }
    public var voiceInputEnabled: Bool
    public var voiceInputMode: VoiceInputMode
    public var voiceInputLanguage: AppLanguage?
    public var voiceInputHotkeyPreset: VoiceInputHotkeyPreset
    public var voiceRecordingRetentionEnabled: Bool
    public var voiceRecordingCleanupPolicy: VoiceRecordingCleanupPolicy
    /// Current model configuration for voice processing. Endpoint and credentials remain in voice settings.
    public var voiceModelConfiguration: AIModelConfigurationReference?
    /// Built-in vocabulary sets used to bias ASR and guide transcript typo correction.
    public var voiceEnabledLexicons: Set<VoiceLexicon>
    /// User-defined hotwords used alongside the enabled built-in vocabulary sets.
    public var voiceCustomHotwords: [String]
    /// Whether to format explicitly enumerated items into numbered lists during voice transcript cleanup.
    public var voiceStructuredFormattingEnabled: Bool
    public var voiceLipReadingEnabled: Bool
    public var liveActivityEnabled: Bool
    public var cloudShareEnabled: Bool
    public var markdownVaultEnabled: Bool
    public var voiceLipReadingDefaultMode: VoiceInputRecognitionMode
    public var scrollReverserEnabled: Bool
    public var scrollReverserReverseMouseVertical: Bool
    public var scrollReverserReverseMouseHorizontal: Bool
    public var scrollReverserReverseTrackpadVertical: Bool
    public var scrollReverserReverseTrackpadHorizontal: Bool
    public var scrollReverserExcludedBundleIDs: [String]
    private var voiceHotkeyDefaultsVersion = 2
    public var voiceCombinedHotkey: VoiceInputHotkeyPreset?
    public var voiceAudioOnlyHotkey: VoiceInputHotkeyPreset?
    public var voiceLipOnlyHotkey: VoiceInputHotkeyPreset?
    public var voiceTranslationEnabled: Bool
    public var voiceTranslationTargetLanguage: VoiceTranslationTargetLanguage
    public var voiceTranslationHotkey: VoiceInputHotkeyPreset?
    public var voiceAppStyleEnabled: Bool
    public var voiceAppStyleRules: [VoiceAppStyleRule]
    public var shortcutsPanelEnabled: Bool

    public var activeVoiceInputBindings: [VoiceInputBinding] {
        guard voiceInputEnabled else { return [] }
        let primary = voiceLipReadingEnabled ? voiceLipReadingDefaultMode : .voiceOnly
        var result = [VoiceInputBinding(label: "语音输入", hotkey: voiceInputHotkeyPreset, mode: primary)]
        if voiceLipReadingEnabled {
            let alternatives: [(VoiceInputRecognitionMode, VoiceInputHotkeyPreset?)] = [
                (.audioAndLip, voiceCombinedHotkey), (.voiceOnly, voiceAudioOnlyHotkey), (.lipOnly, voiceLipOnlyHotkey),
            ]
            for (mode, shortcut) in alternatives where mode != primary {
                guard let shortcut, !result.contains(where: { $0.hotkey.conflicts(with: shortcut) }) else { continue }
                result.append(.init(label: mode.shortcutTitle, hotkey: shortcut, mode: mode))
            }
        }
        if voiceTranslationEnabled, let translationHotkey = voiceTranslationHotkey,
           !result.contains(where: { $0.hotkey.conflicts(with: translationHotkey) }) {
            result.append(.init(label: "语音直译快捷键", hotkey: translationHotkey, mode: primary, translates: true))
        }
        return result
    }

    public func matchingVoiceAppStyleRule(forBundleIdentifier bundleIdentifier: String?) -> VoiceAppStyleRule? {
        guard voiceAppStyleEnabled,
              let rawID = bundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawID.isEmpty else { return nil }
        let normalized = rawID.lowercased()
        return voiceAppStyleRules.first {
            $0.isEnabled && $0.bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == normalized
        }
    }

    public var activeVoiceInputHotkeys: [(label: String, hotkey: VoiceInputHotkeyPreset)] {
        activeVoiceInputBindings.map { ($0.label, $0.hotkey) }
    }
    /// Whether screenshot capture and its global hotkeys are enabled.
    public var screenshotEnabled: Bool
    /// Global hotkey for capturing a screenshot.
    public var screenshotHotkey: VoiceInputHotkeyPreset
    /// Editor shortcut for toggling screenshot pin state.
    public var screenshotPinHotkey: VoiceInputHotkeyPreset
    /// Opens screenshot selection and starts manual scrolling capture after a region is selected.
    public var screenshotLongHotkey: VoiceInputHotkeyPreset
    public var screenshotStashHotkey: VoiceInputHotkeyPreset
    public var screenshotEditableStashEnabled: Bool
    public var screenshotEditorLongHotkey: VoiceInputHotkeyPreset
    private var screenshotHotkeyVersion: Int
    /// Shortcuts that select annotation tools while the screenshot editor is active.
    public var screenshotToolHotkeys: [String: VoiceInputHotkeyPreset]
    /// Whether the pinned screenshot shows its bottom control bar.
    public var screenshotPinnedToolbarVisible: Bool
    public var screenRecordingEnabled: Bool
    public var screenRecordingIncludesIsland: Bool
    public var screenRecordingHotkeys: [String: VoiceInputHotkeyPreset]
    /// Whether the integrated keyboard sounds are enabled.
    public var keyboardEnabled: Bool
    public var keyboardSelectedProfileID: String
    public var keyboardVolume: Double
    public var keyboardPlaysReleaseSound: Bool
    public var keyboardUsesPitchVariation: Bool
    public var keyboardTypingStatsEnabled: Bool
    /// Whether closing a compatible MacBook lid plays the screen depth animation.
    public var lidCloseAnimationEnabled: Bool
    public var devPortsEnabled: Bool
    public var devPortsSettings: DevPortsSettings

    /// Marks migrations complete for new settings so supplied preferences are not treated as legacy defaults.
    /// Quota monitoring and display remain independent; dimensions and priorities follow placement constraints.
    public init(
        mediaEnabled: Bool = true,
        mediaSource: MediaSourcePreference = .automatic,
        fileShelfEnabled: Bool = true,
        shelfLANTransferEnabled: Bool = true,
        desktopPinsEnabled: Bool = true,
        fileShelfShakeEnabled: Bool = true,
        shelfDropPresetsEnabled: Bool = true,
        shelfDropPresets: [ShelfDropPreset] = [],
        aiProgressEnabled: Bool = true,
        aiMonitoredProviders: Set<AIProvider> = Set(AIProvider.allCases),
        downloaderEnabled: Bool = true,
        calendarEnabled: Bool = true,
        toolboxEnabled: Bool = true,
        timedIdleSleepPreventionEnabled: Bool = true,
        pdfToolsEnabled: Bool = true,
        imageToolsEnabled: Bool = true,
        audioToolsEnabled: Bool = true,
        volumeMixerEnabled: Bool = true,
        applicationVolumeMixingEnabled: Bool = true,
        systemAVControls: SystemAVControlSettings = .init(),
        toolboxReminderEnabled: Bool = true,
        focusCountdownIslandEnabled: Bool = true,
        browserDownloadIslandEnabled: Bool = true,
        videoDownloadIslandEnabled: Bool = true,
        systemMonitorEnabled: Bool = true,
        systemCleanupPolicy: VoiceRecordingCleanupPolicy = .never,
        systemCleanupScope: SystemCleanupScope = .trustedOnly,
        trashCleanupPolicy: VoiceRecordingCleanupPolicy = .never,
        automaticPowerModeEnabled: Bool = false,
        powerAdapterDefaultMode: BatteryPowerMode = .automatic,
        batteryDefaultMode: BatteryPowerMode = .lowPower,
        lowBatteryPowerModeEnabled: Bool = true,
        systemMetricsHistoryEnabled: Bool = true,
        dailyBriefing: DailyBriefingSettings = DailyBriefingSettings(),
        systemBackgroundSoundEnabled: Bool = false,
        systemBackgroundSound: SystemBackgroundSound = .rain,
        systemBackgroundSoundStopsWhenUnused: Bool = true,
        systemMonitorMenuBarMetrics: Set<SystemMonitorMenuBarMetric> = [.cpu],
        systemMonitorMenuBarDisplayStyle: SystemMonitorMenuBarDisplayStyle = .compact,
        systemMonitorMenuBarLayout: SystemMonitorMenuBarLayout = .stacked,
        systemMonitorMenuBarTopRow: [SystemMonitorMenuBarMetric] = [.cpu],
        systemMonitorMenuBarBottomRow: [SystemMonitorMenuBarMetric] = [.gpu],
        systemMonitorMenuBarCombinedIconEnabled: Bool = true,
        systemMonitorMenuBarCombinedIconMetric: SystemMonitorCombinedIconMetric = .memory,
        systemMonitorMenuBarCombinedIconAppearance: SystemMonitorCombinedIconAppearance = SystemMonitorCombinedIconAppearance(),
        systemMonitorMenuBarHeadphoneOptions: SystemMonitorHeadphoneOptions = SystemMonitorHeadphoneOptions(),
        menuBarAppIconEnabled: Bool = true,
        islandAppIconEnabled: Bool = true,
        statusIconDestination: StatusIconDestination = .island,
        weatherEnabled: Bool = true,
        lockScreenInfoEnabled: Bool = true,
        lockScreenMessage: String = "",
        lockScreenShowsLunar: Bool = true,
        lockScreenShowsPomodoro: Bool = true,
        lockScreenShowsAIStatus: Bool = false,
        lockScreenShowsBluetoothBatteries: Bool = true,
        quickNotesEnabled: Bool = true,
        mailEnabled: Bool = true,
        mailAccountNames: Set<String> = [],
        mailCompactStyle: MailCompactStyle = .compact,
        recommendedToolsEnabled: Bool = true,
        recommendedToolsAutomaticUpdatesEnabled: Bool = false,
        dependencyToolsAutomaticUpdatesEnabled: Bool = false,
        updateChecksEnabled: Bool = true,
        automaticDownloadEnabled: Bool = true,
        updateChannel: UpdateChannel = .release,
        networkProxyURL: String = "",
        networkProxyEnabled: Bool = false,
        clipboardHistoryEnabled: Bool = true,
        clipboardHistoryCleanupPolicy: VoiceRecordingCleanupPolicy = .never,
        clipboardPasteQueueEnabled: Bool = false,
        clipboardPasteQueueToggleHotkey: VoiceInputHotkeyPreset? = ClipboardPasteQueueShortcut.defaultToggleHotkey,
        clipboardPasteQueueHotkey: VoiceInputHotkeyPreset? = ClipboardPasteQueueShortcut.defaultHotkey,
        clipboardPasteQueueClearHotkey: VoiceInputHotkeyPreset? = ClipboardPasteQueueShortcut.defaultClearHotkey,
        clipboardDetectionEnabled: Bool = true,
        clipboardAssistantEnabled: Bool = true,
        downloadCompletionFolderActionEnabled: Bool = true,
        applicationOpenFailureMonitoringEnabled: Bool = true,
        clipboardAssistantTriggerConfiguration: ClipboardAssistantTriggerConfiguration = .default,
        clipboardAssistantDismissConfiguration: ClipboardAssistantTriggerConfiguration = .hotkey(ClipboardAssistantDefaults.dismissHotkey),
        clipboardAssistantMouseButton: Int? = nil,
        clipboardAssistantBlacklist: Set<String> = [],
        clipboardAssistantEnabledKinds: Set<ClipboardAssistantKind> = Set(ClipboardAssistantKind.allCases),
        clipboardAssistantKindSetVersion: Int = FeatureSettings.clipboardAssistantKindSetVersionCurrent,
        clipboardAssistantActionOrders: [ClipboardAssistantKind: [ClipboardAssistantActionKind]] = [:],
        clipboardAssistantSavedContentPriority: ClipboardAssistantSavedContentPriority = .quickNotesFirst,
        clipboardAssistantSearchEngine: ClipboardAssistantSearchEngine = .regionalDefault(),
        clipboardAssistantCustomSearchURL: String = "",
        clipboardAssistantLightweightMode: Bool = false,
        clipboardAssistantDisplayDuration: ClipboardAssistantDisplayDuration = .fiveSeconds,
        clipboardAssistantPromptsForImageSaveLocation: Bool = false,
        clipboardAssistantMouseGestureEnabled: Bool = false,
        contextNotesEnabled: Bool = true,
        contextNoteHoldHotkey: VoiceInputHotkeyPreset = VoiceInputHotkeyPreset(keyCode: 55, carbonModifiers: 0x0100, keyDisplayName: "Command"),
        sideNoticesEnabled: Bool = true,
        systemNotificationMirroringEnabled: Bool = false,
        userCareEnabled: Bool = true,
        userCareReminderInterval: TimeInterval = UserCareInterval.defaultSeconds,
        collapsedProgressGlowEnabled: Bool = true,
        collapsedIslandBubblesEnabled: Bool = false,
        aiTaskResultSweepEnabled: Bool = true,
        aiTaskInlineInteractionEnabled: Bool = false,
        aiAccountBalanceNoticeEnabled: Bool = true,
        aiAccountBalanceCompactStyle: MediaCompactStyle = .compact,
        aiAccountBalancePinnedInCustomIsland: Bool = false,
        aiAccountBalanceMonitoredProviders: Set<AIProvider> = [],
        aiAccountBalanceDisplayedProviders: Set<AIProvider> = [],
        aiAccountBalanceQoderRegions: Set<AIAccountBalanceQoderRegion> = [.global],
        aiAccountBalanceMonitoredAntigravityGroups: Set<AIAccountBalanceAntigravityGroup> = Set(AIAccountBalanceAntigravityGroup.allCases),
        aiAccountBalanceDisplayedAntigravityGroups: Set<AIAccountBalanceAntigravityGroup> = Set(AIAccountBalanceAntigravityGroup.allCases),
        aiAccountBalanceMonitoredGeminiSources: Set<AIAccountBalanceGeminiSource> = Set(AIAccountBalanceGeminiSource.allCases),
        aiAccountBalanceDisplayedGeminiSources: Set<AIAccountBalanceGeminiSource> = Set(AIAccountBalanceGeminiSource.allCases),
        compactStatusPriority: [CompactStatusPriority] = CompactStatusPriority.defaultOrder,
        moduleOrder: [IslandModuleOrder] = IslandModuleOrder.defaultOrder,
        notificationsMuted: Bool = false,
        commandPaletteEnabled: Bool = true,
        commandPaletteAppleShortcutsEnabled: Bool = false,
        commandPaletteHotkey: VoiceInputHotkeyPreset = .init(keyCode: 1, carbonModifiers: 0x0100 | 0x0200, keyDisplayName: "S"),
        hoverActivationEnabled: Bool = true,
        windowPreviewsEnabled: Bool = true,
        activityNoticeDisplayDuration: ActivityNoticeDisplayDuration = .threeSeconds,
        idleIslandVisible: Bool? = nil,
        focusModeNoticeDisplayDuration: FocusModeNoticeDisplayDuration = .threeSeconds,
        activityNoticeDisplayIDs: Set<UInt32> = [],
        appearanceMode: AppearanceMode = .system,
        petEnabled: Bool = true,
        petID: String = "chiikawa",
        petSelectionMode: PetSelectionMode = .fixed,
        petRandomPool: Set<String>? = nil,
        petRotationInterval: TimeInterval? = nil,
        petSide: PetSide = .left,
        mediaShowLyricsAndInfo: Bool = true,
        mediaCompactStyle: MediaCompactStyle = .compact,
        mediaVisualizationStyle: MediaVisualizationStyle = .waveform,
        mediaSeekStep: MediaSeekStep = .fifteenSeconds,
        islandShowMoreInformation: Bool = true,
        islandLayoutStyle: IslandLayoutStyle = .notch,
        islandDisplaySettings: [String: IslandDisplaySettings] = [:],
        islandPlacement: IslandPlacement = IslandPlacement(),
        islandPillWidth: Double = 180,
        islandPillHeight: Double = 32,
        islandEdgeInset: Double = 8,
        islandVisualStyle: IslandVisualStyle = .transparent,
        islandControlStyle: IslandControlStyle = .flat,
        islandSceneryEnabled: Bool = false,
        islandSceneryRegion: IslandSceneryRegion = .followLanguage,
        islandSceneryMode: IslandSceneryMode = .automatic,
        islandNotchBackground: IslandNotchBackground = .black,
        islandCollapsedOnTop: Bool = true,
        islandGestureModuleSwipeEnabled: Bool = true,
        islandGestureMediaSwipeEnabled: Bool = true,
        islandGestureNoticeDismissEnabled: Bool = true,
        voiceInputEnabled: Bool = true,
        voiceInputMode: VoiceInputMode = .toggle,
        voiceInputLanguage: AppLanguage? = nil,
        voiceInputHotkeyPreset: VoiceInputHotkeyPreset = .rightOption,
        voiceRecordingRetentionEnabled: Bool = true,
        voiceRecordingCleanupPolicy: VoiceRecordingCleanupPolicy = .never,
        voiceModelConfiguration: AIModelConfigurationReference? = nil,
        voiceEnabledLexicons: Set<VoiceLexicon> = VoiceLexicon.defaultEnabled,
        voiceCustomHotwords: [String] = [],
        voiceStructuredFormattingEnabled: Bool = true,
        voiceLipReadingEnabled: Bool = false,
        liveActivityEnabled: Bool = false,
        cloudShareEnabled: Bool = false,
        markdownVaultEnabled: Bool = false,
        voiceLipReadingDefaultMode: VoiceInputRecognitionMode = .voiceOnly,
        scrollReverserEnabled: Bool = false,
        scrollReverserReverseMouseVertical: Bool = true,
        scrollReverserReverseMouseHorizontal: Bool = false,
        scrollReverserReverseTrackpadVertical: Bool = false,
        scrollReverserReverseTrackpadHorizontal: Bool = false,
        scrollReverserExcludedBundleIDs: [String] = [],
        voiceCombinedHotkey: VoiceInputHotkeyPreset? = .rightOptionLM,
        voiceAudioOnlyHotkey: VoiceInputHotkeyPreset? = .rightOptionM,
        voiceLipOnlyHotkey: VoiceInputHotkeyPreset? = .rightOptionL,
        voiceTranslationEnabled: Bool = true,
        voiceTranslationTargetLanguage: VoiceTranslationTargetLanguage = .english,
        voiceTranslationHotkey: VoiceInputHotkeyPreset? = .optionT,
        voiceAppStyleEnabled: Bool = false,
        voiceAppStyleRules: [VoiceAppStyleRule] = [],
        shortcutsPanelEnabled: Bool = false,
        screenshotEnabled: Bool = true,
        screenshotHotkey: VoiceInputHotkeyPreset = ScreenshotHotkeyDefaults.capture,
        screenshotPinHotkey: VoiceInputHotkeyPreset = ScreenshotHotkeyDefaults.pin,
        screenshotLongHotkey: VoiceInputHotkeyPreset = ScreenshotHotkeyDefaults.longCapture,
        screenshotStashHotkey: VoiceInputHotkeyPreset = ScreenshotHotkeyDefaults.stash,
        screenshotEditableStashEnabled: Bool = true,
        screenshotEditorLongHotkey: VoiceInputHotkeyPreset = ScreenshotHotkeyDefaults.editorLongCapture,
        screenshotToolHotkeys: [String: VoiceInputHotkeyPreset] = ScreenshotHotkeyDefaults.tools,
        screenshotPinnedToolbarVisible: Bool = true,
        screenRecordingEnabled: Bool = true,
        screenRecordingIncludesIsland: Bool = false,
        screenRecordingHotkeys: [String: VoiceInputHotkeyPreset] = [:],
        keyboardEnabled: Bool = true,
        keyboardSelectedProfileID: String = "holypanda",
        keyboardVolume: Double = 0.75,
        keyboardPlaysReleaseSound: Bool = true,
        keyboardUsesPitchVariation: Bool = true,
        keyboardTypingStatsEnabled: Bool = true,
        lidCloseAnimationEnabled: Bool = true,
        devPortsEnabled: Bool = false,
        devPortsSettings: DevPortsSettings = .default
    ) {
        self.mediaEnabled = mediaEnabled
        self.mediaSource = mediaSource
        self.fileShelfEnabled = fileShelfEnabled
        self.shelfLANTransferEnabled = shelfLANTransferEnabled
        self.desktopPinsEnabled = desktopPinsEnabled
        self.fileShelfShakeEnabled = fileShelfShakeEnabled
        self.shelfDropPresetsEnabled = shelfDropPresetsEnabled
        self.shelfDropPresets = shelfDropPresets
        self.aiProgressEnabled = aiProgressEnabled
        self.aiMonitoredProviders = aiMonitoredProviders
        self.downloaderEnabled = downloaderEnabled
        self.calendarEnabled = calendarEnabled
        self.toolboxEnabled = toolboxEnabled
        self.timedIdleSleepPreventionEnabled = timedIdleSleepPreventionEnabled
        self.pdfToolsEnabled = pdfToolsEnabled
        self.imageToolsEnabled = imageToolsEnabled
        self.audioToolsEnabled = audioToolsEnabled
        self.volumeMixerEnabled = volumeMixerEnabled
        self.applicationVolumeMixingEnabled = applicationVolumeMixingEnabled
        self.systemAVControls = systemAVControls
        self.toolboxReminderEnabled = toolboxReminderEnabled
        self.focusCountdownIslandEnabled = focusCountdownIslandEnabled
        self.browserDownloadIslandEnabled = browserDownloadIslandEnabled
        self.videoDownloadIslandEnabled = videoDownloadIslandEnabled
        self.systemMonitorEnabled = systemMonitorEnabled
        self.systemCleanupPolicy = systemCleanupPolicy
        self.systemCleanupScope = systemCleanupScope
        self.trashCleanupPolicy = trashCleanupPolicy
        self.automaticPowerModeEnabled = automaticPowerModeEnabled
        self.powerAdapterDefaultMode = powerAdapterDefaultMode
        self.batteryDefaultMode = batteryDefaultMode
        self.lowBatteryPowerModeEnabled = lowBatteryPowerModeEnabled
        self.systemMetricsHistoryEnabled = systemMetricsHistoryEnabled
        self.dailyBriefing = dailyBriefing
        self.systemBackgroundSoundEnabled = systemBackgroundSoundEnabled
        self.systemBackgroundSound = systemBackgroundSound
        self.systemBackgroundSoundStopsWhenUnused = systemBackgroundSoundStopsWhenUnused
        self.systemMonitorMenuBarMetrics = systemMonitorMenuBarMetrics
        self.systemMonitorMenuBarDisplayStyle = systemMonitorMenuBarDisplayStyle
        self.systemMonitorMenuBarLayout = systemMonitorMenuBarLayout
        self.systemMonitorMenuBarTopRow = systemMonitorMenuBarTopRow
        self.systemMonitorMenuBarBottomRow = systemMonitorMenuBarBottomRow
        self.systemMonitorMenuBarCombinedIconEnabled = systemMonitorMenuBarCombinedIconEnabled
        self.systemMonitorMenuBarCombinedIconMetric = systemMonitorMenuBarCombinedIconMetric
        self.systemMonitorMenuBarCombinedIconAppearance = systemMonitorMenuBarCombinedIconAppearance
        self.systemMonitorMenuBarHeadphoneOptions = systemMonitorMenuBarHeadphoneOptions
        self.menuBarAppIconEnabled = menuBarAppIconEnabled
        self.islandAppIconEnabled = islandAppIconEnabled
        self.statusIconDestination = statusIconDestination
        self.weatherEnabled = weatherEnabled
        self.lockScreenInfoEnabled = lockScreenInfoEnabled
        self.lockScreenMessage = lockScreenMessage
        self.lockScreenShowsLunar = lockScreenShowsLunar
        self.lockScreenShowsPomodoro = lockScreenShowsPomodoro
        self.lockScreenShowsAIStatus = lockScreenShowsAIStatus
        self.lockScreenShowsBluetoothBatteries = lockScreenShowsBluetoothBatteries
        self.quickNotesEnabled = quickNotesEnabled
        self.mailEnabled = mailEnabled
        self.mailAccountNames = mailAccountNames
        self.mailCompactStyle = mailCompactStyle
        self.recommendedToolsEnabled = recommendedToolsEnabled
        self.recommendedToolsAutomaticUpdatesEnabled = recommendedToolsAutomaticUpdatesEnabled
        self.dependencyToolsAutomaticUpdatesEnabled = dependencyToolsAutomaticUpdatesEnabled
        self.updateChecksEnabled = updateChecksEnabled
        self.automaticDownloadEnabled = automaticDownloadEnabled
        self.updateChannel = updateChannel
        self.networkProxyURL = networkProxyURL
        self.networkProxyEnabled = networkProxyEnabled
        self.clipboardHistoryEnabled = clipboardHistoryEnabled
        self.clipboardHistoryCleanupPolicy = clipboardHistoryCleanupPolicy
        self.clipboardPasteQueueEnabled = clipboardPasteQueueEnabled
        self.clipboardPasteQueueToggleHotkey = clipboardPasteQueueToggleHotkey
        self.clipboardPasteQueueHotkey = clipboardPasteQueueHotkey
        self.clipboardPasteQueueClearHotkey = clipboardPasteQueueClearHotkey
        self.clipboardPasteQueueDefaultHotkeyApplied = true
        self.clipboardPasteQueueControlDefaultsApplied = true
        self.clipboardDetectionEnabled = clipboardDetectionEnabled
        self.clipboardAssistantEnabled = clipboardAssistantEnabled
        self.downloadCompletionFolderActionEnabled = downloadCompletionFolderActionEnabled
        self.applicationOpenFailureMonitoringEnabled = applicationOpenFailureMonitoringEnabled
        self.clipboardAssistantTriggerConfiguration = clipboardAssistantTriggerConfiguration
        self.clipboardAssistantDismissConfiguration = clipboardAssistantDismissConfiguration
        self.clipboardAssistantMouseButton = clipboardAssistantMouseButton
        self.clipboardAssistantBlacklist = clipboardAssistantBlacklist
        var enabledKinds = clipboardAssistantEnabledKinds
        if enabledKinds.remove(.currency) != nil {
            enabledKinds.insert(.conversion)
        }
        self.clipboardAssistantEnabledKinds =
            enabledKinds.isEmpty
                ? Set(ClipboardAssistantKind.allCases)
                : enabledKinds
        self.clipboardAssistantCurrencyDefaultApplied = true
        self.clipboardAssistantConversionDefaultApplied = true
        self.clipboardAssistantAppDefaultApplied = true
        self.clipboardAssistantServiceLookupDefaultApplied = true
        self.clipboardAssistantKindSetVersion = clipboardAssistantKindSetVersion
        var actionOrders = clipboardAssistantActionOrders
        if let legacyCurrencyOrder = actionOrders.removeValue(forKey: .currency), actionOrders[.conversion] == nil {
            actionOrders[.conversion] = legacyCurrencyOrder
        }
        self.clipboardAssistantActionOrders = ClipboardAssistantActionOrder.normalized(
            actionOrders
        )
        self.clipboardAssistantSavedContentPriority = clipboardAssistantSavedContentPriority
        self.clipboardAssistantSearchEngine = clipboardAssistantSearchEngine
        self.clipboardAssistantCustomSearchURL = clipboardAssistantCustomSearchURL
        self.clipboardAssistantLightweightMode = clipboardAssistantLightweightMode
        self.clipboardAssistantDisplayDuration = clipboardAssistantDisplayDuration
        self.clipboardAssistantPromptsForImageSaveLocation = clipboardAssistantPromptsForImageSaveLocation
        self.clipboardAssistantMouseGestureEnabled = clipboardAssistantMouseGestureEnabled
        self.contextNotesEnabled = contextNotesEnabled
        self.contextNoteHoldHotkey = contextNoteHoldHotkey
        self.sideNoticesEnabled = sideNoticesEnabled
        self.systemNotificationMirroringEnabled = systemNotificationMirroringEnabled
        self.userCareEnabled = userCareEnabled
        self.userCareReminderInterval = UserCareInterval.normalized(userCareReminderInterval)
        self.collapsedProgressGlowEnabled = collapsedProgressGlowEnabled
        self.collapsedIslandBubblesEnabled = collapsedIslandBubblesEnabled
        self.aiTaskResultSweepEnabled = aiTaskResultSweepEnabled
        self.aiTaskInlineInteractionEnabled = aiTaskInlineInteractionEnabled
        self.aiAccountBalanceNoticeEnabled = aiAccountBalanceNoticeEnabled
        self.aiAccountBalanceCompactStyle = aiAccountBalanceCompactStyle
        self.aiAccountBalancePinnedInCustomIsland = aiAccountBalancePinnedInCustomIsland
        self.aiAccountBalanceMonitoredProviders = aiAccountBalanceMonitoredProviders
        self.aiAccountBalanceDisplayedProviders = aiAccountBalanceDisplayedProviders
        self.aiAccountBalanceQoderRegions = aiAccountBalanceQoderRegions
        self.aiAccountBalanceMonitoredAntigravityGroups = aiAccountBalanceMonitoredAntigravityGroups
        self.aiAccountBalanceDisplayedAntigravityGroups = aiAccountBalanceDisplayedAntigravityGroups
        self.aiAccountBalanceMonitoredGeminiSources = aiAccountBalanceMonitoredGeminiSources
        self.aiAccountBalanceDisplayedGeminiSources = aiAccountBalanceDisplayedGeminiSources
        self.compactStatusPriority = CompactStatusPriority.normalized(compactStatusPriority)
        self.moduleOrder = IslandModuleOrder.normalized(moduleOrder)
        self.notificationsMuted = notificationsMuted
        self.commandPaletteEnabled = commandPaletteEnabled
        self.commandPaletteAppleShortcutsEnabled = commandPaletteAppleShortcutsEnabled
        self.commandPaletteHotkey = commandPaletteHotkey
        self.hoverActivationEnabled = hoverActivationEnabled
        self.windowPreviewsEnabled = windowPreviewsEnabled
        self.activityNoticeDisplayDuration = activityNoticeDisplayDuration
        self.idleIslandVisible = idleIslandVisible
        self.focusModeNoticeDisplayDuration = focusModeNoticeDisplayDuration
        self.activityNoticeDisplayIDs = activityNoticeDisplayIDs
        self.appearanceMode = appearanceMode
        self.petEnabled = petEnabled
        self.petID = petID
        self.petSelectionMode = petSelectionMode
        self.petRandomPool = petRandomPool
        self.petRotationInterval = petRotationInterval.map(UserCareInterval.normalized)
        self.petSide = petSide
        self.mediaShowLyricsAndInfo = mediaShowLyricsAndInfo
        self.mediaCompactStyle = mediaCompactStyle
        self.mediaVisualizationStyle = mediaVisualizationStyle
        self.mediaSeekStep = mediaSeekStep
        self.islandShowMoreInformation = islandShowMoreInformation
        self.islandLayoutStyle = islandLayoutStyle
        self.islandDisplaySettings = islandDisplaySettings
        self.islandPlacement = islandPlacement
        self.lastCustomIslandPlacement = islandPlacement.mode == .custom ? islandPlacement : nil
        self.islandPillWidth = 80
        self.islandPillHeight = 24
        self.islandEdgeInset = Self.islandDimension(islandEdgeInset, range: 0...64, fallback: 8)
        self.islandVisualStyle = islandVisualStyle
        self.islandControlStyle = islandControlStyle
        self.islandSceneryEnabled = islandSceneryEnabled
        self.islandSceneryRegion = islandSceneryRegion
        self.islandSceneryMode = islandSceneryMode
        self.islandNotchBackground = islandNotchBackground
        self.islandCollapsedOnTop = islandCollapsedOnTop
        self.islandGestureModuleSwipeEnabled = islandGestureModuleSwipeEnabled
        self.islandGestureMediaSwipeEnabled = islandGestureMediaSwipeEnabled
        self.islandGestureNoticeDismissEnabled = islandGestureNoticeDismissEnabled
        self.voiceInputEnabled = voiceInputEnabled
        self.voiceInputMode = voiceInputMode
        self.voiceInputLanguage = voiceInputLanguage
        self.voiceInputHotkeyPreset = voiceInputHotkeyPreset
        self.voiceRecordingRetentionEnabled = voiceRecordingRetentionEnabled
        self.voiceRecordingCleanupPolicy = voiceRecordingCleanupPolicy
        self.voiceModelConfiguration = voiceModelConfiguration
        self.voiceEnabledLexicons = voiceEnabledLexicons
        self.voiceCustomHotwords = VoiceLexicon.normalizedCustomTerms(voiceCustomHotwords)
        self.voiceStructuredFormattingEnabled = voiceStructuredFormattingEnabled
        self.voiceLipReadingEnabled = voiceLipReadingEnabled
        self.liveActivityEnabled = liveActivityEnabled
        self.cloudShareEnabled = cloudShareEnabled
        self.markdownVaultEnabled = markdownVaultEnabled
        self.voiceLipReadingDefaultMode = voiceLipReadingDefaultMode
        self.scrollReverserEnabled = scrollReverserEnabled
        self.scrollReverserReverseMouseVertical = scrollReverserReverseMouseVertical
        self.scrollReverserReverseMouseHorizontal = scrollReverserReverseMouseHorizontal
        self.scrollReverserReverseTrackpadVertical = scrollReverserReverseTrackpadVertical
        self.scrollReverserReverseTrackpadHorizontal = scrollReverserReverseTrackpadHorizontal
        self.scrollReverserExcludedBundleIDs = Self.normalizedScrollReverserBundleIDs(scrollReverserExcludedBundleIDs)
        self.voiceCombinedHotkey = voiceCombinedHotkey
        self.voiceAudioOnlyHotkey = voiceAudioOnlyHotkey
        self.voiceLipOnlyHotkey = voiceLipOnlyHotkey
        self.voiceTranslationEnabled = voiceTranslationEnabled
        self.voiceTranslationTargetLanguage = voiceTranslationTargetLanguage
        self.voiceTranslationHotkey = voiceTranslationHotkey
        self.voiceAppStyleEnabled = voiceAppStyleEnabled
        self.voiceAppStyleRules = voiceAppStyleRules
        self.shortcutsPanelEnabled = shortcutsPanelEnabled
        self.screenshotEnabled = screenshotEnabled
        self.screenshotHotkey = screenshotHotkey
        self.screenshotPinHotkey = screenshotPinHotkey
        self.screenshotLongHotkey = screenshotLongHotkey
        self.screenshotStashHotkey = screenshotStashHotkey
        self.screenshotEditableStashEnabled = screenshotEditableStashEnabled
        self.screenshotEditorLongHotkey = screenshotEditorLongHotkey
        self.screenshotHotkeyVersion = ScreenshotHotkeyDefaults.currentVersion
        self.screenshotToolHotkeys = screenshotToolHotkeys.filter { ScreenshotHotkeyDefaults.tools[$0.key] != nil }
        self.screenshotPinnedToolbarVisible = screenshotPinnedToolbarVisible
        self.screenRecordingEnabled = screenRecordingEnabled
        self.screenRecordingIncludesIsland = screenRecordingIncludesIsland
        self.screenRecordingHotkeys = screenRecordingHotkeys
        self.keyboardEnabled = keyboardEnabled
        self.keyboardSelectedProfileID = keyboardSelectedProfileID
        self.keyboardVolume = keyboardVolume
        self.keyboardPlaysReleaseSound = keyboardPlaysReleaseSound
        self.keyboardUsesPitchVariation = keyboardUsesPitchVariation
        self.keyboardTypingStatsEnabled = keyboardTypingStatsEnabled
        self.lidCloseAnimationEnabled = lidCloseAnimationEnabled
        self.devPortsEnabled = devPortsEnabled
        self.devPortsSettings = devPortsSettings.normalized()
    }

    /// Falls back to all current displays when all selected displays are disconnected, so activity notices remain visible.
    public func resolvedActivityNoticeDisplayIDs(
        from connectedDisplayIDs: Set<UInt32>
    ) -> Set<UInt32> {
        let selected = activityNoticeDisplayIDs.intersection(connectedDisplayIDs)
        return selected.isEmpty ? connectedDisplayIDs : selected
    }

    /// Syncs all accounts when the user has not narrowed the scope; does not automatically add new accounts once a filter has been set.
    public func resolvedMailAccountNames(from availableAccountNames: Set<String>) -> Set<String> {
        guard !mailAccountNames.isEmpty else { return availableAccountNames }
        return mailAccountNames.intersection(availableAccountNames)
    }

    /// Current clipboard-assistant kind preference payload version.
    public static let clipboardAssistantKindSetVersionCurrent = 6
    /// Kinds shipped after the previous version; enabled once when a stored
    /// preference from an older version is decoded. Empty stored sets keep
    /// their "all kinds" meaning and need no migration.
    private static let kindsIntroducedByVersion: [Int: Set<ClipboardAssistantKind>] = [
        1: [.emojiName],
        2: [.address, .flight, .train, .tracking, .meeting],
        3: [.shellCommand],
        4: [.ipAddress],
        5: [.appCannotOpen],
        6: [.savedContentMatch],
    ]

    public static let `default` = FeatureSettings()

    private enum LegacyClipboardPasteQueueShortcutKey: String, CodingKey {
        case start = "clipboardPasteQueueStartHotkey"
        case stop = "clipboardPasteQueueStopHotkey"
    }

    private enum CodingKeys: String, CodingKey {
        case mediaEnabled
        case mediaSource
        case fileShelfEnabled
        case shelfLANTransferEnabled
        case desktopPinsEnabled
        case fileShelfShakeEnabled
        case shelfDropPresetsEnabled
        case shelfDropPresets
        case aiProgressEnabled
        case aiMonitoredProviders
        case downloaderEnabled
        case calendarEnabled
        case toolboxEnabled
        case timedIdleSleepPreventionEnabled
        case pdfToolsEnabled
        case imageToolsEnabled
        case audioToolsEnabled
        case volumeMixerEnabled
        case applicationVolumeMixingEnabled
        case systemAVControls
        case toolboxReminderEnabled
        case focusCountdownIslandEnabled
        case browserDownloadIslandEnabled
        case videoDownloadIslandEnabled
        case systemMonitorEnabled
        case systemCleanupPolicy
        case systemCleanupScope
        case trashCleanupPolicy
        case automaticPowerModeEnabled
        case powerAdapterDefaultMode
        case batteryDefaultMode
        case lowBatteryPowerModeEnabled
        case systemMetricsHistoryEnabled
        case dailyBriefing
        case systemBackgroundSoundEnabled
        case systemBackgroundSound
        case systemBackgroundSoundStopsWhenUnused
        case systemMonitorMenuBarMetrics
        case systemMonitorMenuBarDisplayStyle
        case systemMonitorMenuBarLayout
        case systemMonitorMenuBarTopRow
        case systemMonitorMenuBarBottomRow
        case systemMonitorMenuBarCombinedIconEnabled
        case systemMonitorMenuBarCombinedIconMetric
        case systemMonitorMenuBarCombinedIconAppearance
        case systemMonitorMenuBarHeadphoneOptions
        case menuBarAppIconEnabled
        case islandAppIconEnabled
        case statusIconDestination
        case weatherEnabled
        case lockScreenInfoEnabled
        case lockScreenMessage
        case lockScreenShowsLunar
        case lockScreenShowsPomodoro
        case lockScreenShowsAIStatus
        case lockScreenShowsBluetoothBatteries
        case quickNotesEnabled
        case mailEnabled
        case mailAccountNames
        case mailCompactStyle
        case recommendedToolsEnabled
        case recommendedToolsAutomaticUpdatesEnabled
        case dependencyToolsAutomaticUpdatesEnabled
        case updateChecksEnabled
        case automaticDownloadEnabled
        case updateChannel
        case networkProxyURL
        case networkProxyEnabled
        case clipboardHistoryEnabled
        case clipboardHistoryCleanupPolicy
        case clipboardPasteQueueEnabled
        case clipboardPasteQueueToggleHotkey
        case clipboardPasteQueueHotkey
        case clipboardPasteQueueClearHotkey
        case clipboardPasteQueueDefaultHotkeyApplied
        case clipboardPasteQueueControlDefaultsApplied
        case clipboardDetectionEnabled
        case clipboardAssistantEnabled
        case downloadCompletionFolderActionEnabled
        case applicationOpenFailureMonitoringEnabled
        case clipboardAssistantTriggerConfiguration
        case clipboardAssistantDismissConfiguration
        case clipboardAssistantMouseButton
        case clipboardAssistantBlacklist
        case clipboardAssistantEnabledKinds
        case clipboardAssistantCurrencyDefaultApplied
        case clipboardAssistantConversionDefaultApplied
        case clipboardAssistantAppDefaultApplied
        case clipboardAssistantServiceLookupDefaultApplied
        case clipboardAssistantKindSetVersion
        case clipboardAssistantActionOrders
        case clipboardAssistantSavedContentPriority
        case clipboardAssistantSearchEngine
        case clipboardAssistantCustomSearchURL
        case clipboardAssistantLightweightMode
        case clipboardAssistantDisplayDuration
        case clipboardAssistantPromptsForImageSaveLocation
        case clipboardAssistantMouseGestureEnabled
        case contextNotesEnabled
        case contextNoteHoldHotkey
        case sideNoticesEnabled
        case systemNotificationMirroringEnabled
        case userCareEnabled
        case userCareReminderInterval
        case collapsedProgressGlowEnabled
        case collapsedIslandBubblesEnabled
        case aiTaskResultSweepEnabled
        case aiTaskInlineInteractionEnabled
        case aiAccountBalanceNoticeEnabled, aiAccountBalanceCompactStyle, aiAccountBalancePinnedInCustomIsland
        case aiAccountBalanceMonitoredProviders, aiAccountBalanceDisplayedProviders
        case aiAccountBalanceQoderRegions
        case aiAccountBalanceMonitoredAntigravityGroups, aiAccountBalanceDisplayedAntigravityGroups
        case aiAccountBalanceMonitoredGeminiSources, aiAccountBalanceDisplayedGeminiSources
        case compactStatusPriority
        case moduleOrder
        case notificationsMuted
        case commandPaletteEnabled
        case commandPaletteAppleShortcutsEnabled
        case commandPaletteHotkey
        case hoverActivationEnabled
        case windowPreviewsEnabled
        case activityNoticeDisplayDuration
        case idleIslandVisible
        case focusModeNoticeDisplayDuration
        case activityNoticeDisplayIDs
        case appearanceMode
        case petEnabled
        case petID
        case petSelectionMode
        case petRandomPool
        case petRotationInterval
        case petSide
        case mediaShowLyricsAndInfo
        case mediaCompactStyle
        case mediaVisualizationStyle
        case mediaSeekStep
        case islandShowMoreInformation
        case islandLayoutStyle
        case islandDisplaySettings
        case islandPlacement
        case lastCustomIslandPlacement
        case islandPillWidth
        case islandPillHeight
        case islandEdgeInset
        case islandVisualStyle
        case islandControlStyle
        case islandSceneryEnabled
        case islandSceneryRegion
        case islandSceneryMode
        case islandNotchBackground
        case islandCollapsedOnTop
        case islandGestureModuleSwipeEnabled
        case islandGestureMediaSwipeEnabled
        case islandGestureNoticeDismissEnabled
        case voiceInputEnabled
        case voiceInputMode
        case voiceInputLanguage
        case voiceInputHotkeyPreset
        case voiceRecordingRetentionEnabled
        case voiceRecordingCleanupPolicy
        case voiceModelConfiguration
        case voiceEnabledLexicons
        case voiceCustomHotwords
        case voiceStructuredFormattingEnabled
        case voiceLipReadingEnabled
        case liveActivityEnabled
        case cloudShareEnabled
        case markdownVaultEnabled
        case voiceLipReadingDefaultMode
        case scrollReverserEnabled
        case scrollReverserReverseMouseVertical
        case scrollReverserReverseMouseHorizontal
        case scrollReverserReverseTrackpadVertical
        case scrollReverserReverseTrackpadHorizontal
        case scrollReverserExcludedBundleIDs
        case voiceHotkeyDefaultsVersion
        case voiceCombinedHotkey
        case voiceAudioOnlyHotkey
        case voiceLipOnlyHotkey
        case voiceTranslationEnabled
        case voiceTranslationTargetLanguage
        case voiceTranslationHotkey
        case voiceAppStyleEnabled
        case voiceAppStyleRules
        case shortcutsPanelEnabled
        case screenshotEnabled
        case screenshotHotkey
        case screenshotPinHotkey
        case screenshotLongHotkey
        case screenshotStashHotkey
        case screenshotEditableStashEnabled
        case screenshotEditorLongHotkey
        case screenshotHotkeyVersion
        case screenshotToolHotkeys
        case screenshotPinnedToolbarVisible
        case screenRecordingEnabled
        case screenRecordingIncludesIsland
        case screenRecordingHotkeys
        case keyboardEnabled
        case keyboardSelectedProfileID
        case keyboardVolume
        case keyboardPlaysReleaseSound
        case keyboardUsesPitchVariation
        case keyboardTypingStatsEnabled
        case lidCloseAnimationEnabled
        case devPortsEnabled
        case devPortsSettings
    }

    private enum LegacyCodingKeys: String, CodingKey {
        case automaticUpdatesEnabled
        case aiAccountBalanceQoderRegion
    }

    /// Missing keys identify legacy settings; persisted migration markers protect later user choices.
    /// Unknown provider IDs are ignored, while explicit empty quota selections remain empty.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = FeatureSettings.default
        mediaEnabled = try container.decodeIfPresent(Bool.self, forKey: .mediaEnabled) ?? defaults.mediaEnabled
        mediaSource = try container.decodeIfPresent(MediaSourcePreference.self, forKey: .mediaSource) ?? defaults.mediaSource
        fileShelfEnabled = try container.decodeIfPresent(Bool.self, forKey: .fileShelfEnabled) ?? defaults.fileShelfEnabled
        shelfLANTransferEnabled = try container.decodeIfPresent(Bool.self, forKey: .shelfLANTransferEnabled) ?? defaults.shelfLANTransferEnabled
        desktopPinsEnabled = try container.decodeIfPresent(Bool.self, forKey: .desktopPinsEnabled) ?? defaults.desktopPinsEnabled
        fileShelfShakeEnabled = try container.decodeIfPresent(Bool.self, forKey: .fileShelfShakeEnabled) ?? defaults.fileShelfShakeEnabled
        shelfDropPresetsEnabled = (try? container.decode(Bool.self, forKey: .shelfDropPresetsEnabled)) ?? defaults.shelfDropPresetsEnabled
        shelfDropPresets = (try? container.decode([ShelfDropPreset].self, forKey: .shelfDropPresets)) ?? defaults.shelfDropPresets
        aiProgressEnabled = try container.decodeIfPresent(Bool.self, forKey: .aiProgressEnabled) ?? defaults.aiProgressEnabled
        aiMonitoredProviders = try container.decodeIfPresent([String].self, forKey: .aiMonitoredProviders)
            .map { Set($0.compactMap(AIProvider.init(rawValue:))) } ?? defaults.aiMonitoredProviders
        downloaderEnabled = try container.decodeIfPresent(Bool.self, forKey: .downloaderEnabled) ?? defaults.downloaderEnabled
        calendarEnabled = try container.decodeIfPresent(Bool.self, forKey: .calendarEnabled) ?? defaults.calendarEnabled
        toolboxEnabled = try container.decodeIfPresent(Bool.self, forKey: .toolboxEnabled) ?? defaults.toolboxEnabled
        timedIdleSleepPreventionEnabled = try container.decodeIfPresent(Bool.self, forKey: .timedIdleSleepPreventionEnabled)
            ?? defaults.timedIdleSleepPreventionEnabled
        pdfToolsEnabled = try container.decodeIfPresent(Bool.self, forKey: .pdfToolsEnabled) ?? defaults.pdfToolsEnabled
        imageToolsEnabled = try container.decodeIfPresent(Bool.self, forKey: .imageToolsEnabled) ?? defaults.imageToolsEnabled
        audioToolsEnabled = try container.decodeIfPresent(Bool.self, forKey: .audioToolsEnabled) ?? defaults.audioToolsEnabled
        volumeMixerEnabled = try container.decodeIfPresent(Bool.self, forKey: .volumeMixerEnabled) ?? defaults.volumeMixerEnabled
        applicationVolumeMixingEnabled = try container.decodeIfPresent(Bool.self, forKey: .applicationVolumeMixingEnabled)
            ?? defaults.applicationVolumeMixingEnabled
        systemAVControls = (try? container.decode(SystemAVControlSettings.self, forKey: .systemAVControls)) ?? defaults.systemAVControls
        toolboxReminderEnabled = try container.decodeIfPresent(Bool.self, forKey: .toolboxReminderEnabled) ?? defaults.toolboxReminderEnabled
        focusCountdownIslandEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .focusCountdownIslandEnabled
        ) ?? defaults.focusCountdownIslandEnabled
        browserDownloadIslandEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .browserDownloadIslandEnabled
        ) ?? defaults.browserDownloadIslandEnabled
        videoDownloadIslandEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .videoDownloadIslandEnabled
        ) ?? defaults.videoDownloadIslandEnabled
        systemMonitorEnabled = try container.decodeIfPresent(Bool.self, forKey: .systemMonitorEnabled) ?? defaults.systemMonitorEnabled
        systemCleanupPolicy = try container.decodeIfPresent(
            VoiceRecordingCleanupPolicy.self, forKey: .systemCleanupPolicy
        ) ?? defaults.systemCleanupPolicy
        systemCleanupScope = try container.decodeIfPresent(
            SystemCleanupScope.self, forKey: .systemCleanupScope
        ) ?? defaults.systemCleanupScope
        trashCleanupPolicy = try container.decodeIfPresent(
            VoiceRecordingCleanupPolicy.self, forKey: .trashCleanupPolicy
        ) ?? defaults.trashCleanupPolicy
        automaticPowerModeEnabled = try container.decodeIfPresent(
            Bool.self, forKey: .automaticPowerModeEnabled
        ) ?? defaults.automaticPowerModeEnabled
        powerAdapterDefaultMode = try container.decodeIfPresent(
            BatteryPowerMode.self, forKey: .powerAdapterDefaultMode
        ) ?? defaults.powerAdapterDefaultMode
        batteryDefaultMode = try container.decodeIfPresent(
            BatteryPowerMode.self, forKey: .batteryDefaultMode
        ) ?? defaults.batteryDefaultMode
        lowBatteryPowerModeEnabled = try container.decodeIfPresent(
            Bool.self, forKey: .lowBatteryPowerModeEnabled
        ) ?? defaults.lowBatteryPowerModeEnabled
        systemMetricsHistoryEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .systemMetricsHistoryEnabled
        ) ?? defaults.systemMetricsHistoryEnabled
        dailyBriefing = try container.decodeIfPresent(DailyBriefingSettings.self, forKey: .dailyBriefing) ?? defaults.dailyBriefing
        systemBackgroundSoundEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .systemBackgroundSoundEnabled
        ) ?? defaults.systemBackgroundSoundEnabled
        systemBackgroundSound = try container.decodeIfPresent(
            SystemBackgroundSound.self,
            forKey: .systemBackgroundSound
        ) ?? defaults.systemBackgroundSound
        systemBackgroundSoundStopsWhenUnused = try container.decodeIfPresent(
            Bool.self,
            forKey: .systemBackgroundSoundStopsWhenUnused
        ) ?? defaults.systemBackgroundSoundStopsWhenUnused
        systemMonitorMenuBarMetrics = try container.decodeIfPresent(
            Set<SystemMonitorMenuBarMetric>.self,
            forKey: .systemMonitorMenuBarMetrics
        ) ?? defaults.systemMonitorMenuBarMetrics
        systemMonitorMenuBarDisplayStyle = try container.decodeIfPresent(
            SystemMonitorMenuBarDisplayStyle.self,
            forKey: .systemMonitorMenuBarDisplayStyle
        ) ?? defaults.systemMonitorMenuBarDisplayStyle
        systemMonitorMenuBarLayout = try container.decodeIfPresent(
            SystemMonitorMenuBarLayout.self,
            forKey: .systemMonitorMenuBarLayout
        ) ?? defaults.systemMonitorMenuBarLayout
        systemMonitorMenuBarTopRow = try container.decodeIfPresent(
            [SystemMonitorMenuBarMetric].self,
            forKey: .systemMonitorMenuBarTopRow
        ) ?? defaults.systemMonitorMenuBarTopRow
        systemMonitorMenuBarBottomRow = try container.decodeIfPresent(
            [SystemMonitorMenuBarMetric].self,
            forKey: .systemMonitorMenuBarBottomRow
        ) ?? defaults.systemMonitorMenuBarBottomRow
        systemMonitorMenuBarCombinedIconEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .systemMonitorMenuBarCombinedIconEnabled
        ) ?? defaults.systemMonitorMenuBarCombinedIconEnabled
        systemMonitorMenuBarCombinedIconMetric = try container.decodeIfPresent(
            SystemMonitorCombinedIconMetric.self,
            forKey: .systemMonitorMenuBarCombinedIconMetric
        ) ?? defaults.systemMonitorMenuBarCombinedIconMetric
        systemMonitorMenuBarCombinedIconAppearance = try container.decodeIfPresent(
            SystemMonitorCombinedIconAppearance.self,
            forKey: .systemMonitorMenuBarCombinedIconAppearance
        ) ?? defaults.systemMonitorMenuBarCombinedIconAppearance
        systemMonitorMenuBarHeadphoneOptions = try container.decodeIfPresent(
            SystemMonitorHeadphoneOptions.self,
            forKey: .systemMonitorMenuBarHeadphoneOptions
        ) ?? defaults.systemMonitorMenuBarHeadphoneOptions
        menuBarAppIconEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .menuBarAppIconEnabled
        ) ?? defaults.menuBarAppIconEnabled
        islandAppIconEnabled = (try? container.decode(Bool.self, forKey: .islandAppIconEnabled))
            ?? defaults.islandAppIconEnabled
        // A malformed destination must not make the store reset unrelated preferences.
        statusIconDestination = (try? container.decode(StatusIconDestination.self, forKey: .statusIconDestination))
            ?? defaults.statusIconDestination
        weatherEnabled = try container.decodeIfPresent(Bool.self, forKey: .weatherEnabled) ?? defaults.weatherEnabled
        lockScreenInfoEnabled = try container.decodeIfPresent(Bool.self, forKey: .lockScreenInfoEnabled) ?? defaults.lockScreenInfoEnabled
        lockScreenMessage = try container.decodeIfPresent(String.self, forKey: .lockScreenMessage) ?? defaults.lockScreenMessage
        lockScreenShowsLunar = try container.decodeIfPresent(Bool.self, forKey: .lockScreenShowsLunar) ?? defaults.lockScreenShowsLunar
        lockScreenShowsPomodoro = try container.decodeIfPresent(Bool.self, forKey: .lockScreenShowsPomodoro) ?? defaults.lockScreenShowsPomodoro
        lockScreenShowsAIStatus = try container.decodeIfPresent(Bool.self, forKey: .lockScreenShowsAIStatus) ?? defaults.lockScreenShowsAIStatus
        lockScreenShowsBluetoothBatteries = try container.decodeIfPresent(Bool.self, forKey: .lockScreenShowsBluetoothBatteries) ?? defaults.lockScreenShowsBluetoothBatteries
        quickNotesEnabled = try container.decodeIfPresent(Bool.self, forKey: .quickNotesEnabled) ?? defaults.quickNotesEnabled
        mailEnabled = try container.decodeIfPresent(Bool.self, forKey: .mailEnabled) ?? defaults.mailEnabled
        mailAccountNames = try container.decodeIfPresent(Set<String>.self, forKey: .mailAccountNames) ?? defaults.mailAccountNames
        mailCompactStyle = try container.decodeIfPresent(MailCompactStyle.self, forKey: .mailCompactStyle) ?? defaults.mailCompactStyle
        recommendedToolsEnabled = try container.decodeIfPresent(Bool.self, forKey: .recommendedToolsEnabled) ?? defaults.recommendedToolsEnabled
        recommendedToolsAutomaticUpdatesEnabled = try container.decodeIfPresent(Bool.self, forKey: .recommendedToolsAutomaticUpdatesEnabled) ?? defaults.recommendedToolsAutomaticUpdatesEnabled
        dependencyToolsAutomaticUpdatesEnabled = try container.decodeIfPresent(Bool.self, forKey: .dependencyToolsAutomaticUpdatesEnabled) ?? defaults.dependencyToolsAutomaticUpdatesEnabled
        updateChecksEnabled = try container.decodeIfPresent(Bool.self, forKey: .updateChecksEnabled) ?? defaults.updateChecksEnabled
        if let automaticDownload = try container.decodeIfPresent(Bool.self, forKey: .automaticDownloadEnabled) {
            automaticDownloadEnabled = automaticDownload
        } else {
            let legacyContainer = try decoder.container(keyedBy: LegacyCodingKeys.self)
            automaticDownloadEnabled = try legacyContainer.decodeIfPresent(Bool.self, forKey: .automaticUpdatesEnabled) ?? defaults.automaticDownloadEnabled
        }
        updateChannel = try container.decodeIfPresent(UpdateChannel.self, forKey: .updateChannel) ?? defaults.updateChannel
        networkProxyURL = try container.decodeIfPresent(String.self, forKey: .networkProxyURL) ?? defaults.networkProxyURL
        networkProxyEnabled = try container.decodeIfPresent(Bool.self, forKey: .networkProxyEnabled)
            ?? (!networkProxyURL.isEmpty)
        clipboardHistoryEnabled = try container.decodeIfPresent(Bool.self, forKey: .clipboardHistoryEnabled) ?? defaults.clipboardHistoryEnabled
        clipboardHistoryCleanupPolicy = try container.decodeIfPresent(
            VoiceRecordingCleanupPolicy.self,
            forKey: .clipboardHistoryCleanupPolicy
        ) ?? defaults.clipboardHistoryCleanupPolicy
        clipboardPasteQueueEnabled = try container.decodeIfPresent(Bool.self, forKey: .clipboardPasteQueueEnabled)
            ?? defaults.clipboardPasteQueueEnabled
        let hasAppliedPasteQueueDefault = try container.decodeIfPresent(
            Bool.self,
            forKey: .clipboardPasteQueueDefaultHotkeyApplied
        ) ?? false
        if container.contains(.clipboardPasteQueueHotkey) {
            clipboardPasteQueueHotkey = try container.decodeIfPresent(
                VoiceInputHotkeyPreset.self,
                forKey: .clipboardPasteQueueHotkey
            )
        } else {
            clipboardPasteQueueHotkey = hasAppliedPasteQueueDefault ? nil : defaults.clipboardPasteQueueHotkey
        }
        clipboardPasteQueueDefaultHotkeyApplied = true
        let savedClearHotkey = try container.decodeIfPresent(VoiceInputHotkeyPreset.self, forKey: .clipboardPasteQueueClearHotkey)
        let hasAppliedControlDefaults = try container.decodeIfPresent(Bool.self, forKey: .clipboardPasteQueueControlDefaultsApplied) ?? false
        clipboardPasteQueueControlDefaultsApplied = true
        if hasAppliedControlDefaults {
            clipboardPasteQueueToggleHotkey = try container.decodeIfPresent(VoiceInputHotkeyPreset.self, forKey: .clipboardPasteQueueToggleHotkey)
            clipboardPasteQueueClearHotkey = savedClearHotkey
        } else {
            let legacy = try decoder.container(keyedBy: LegacyClipboardPasteQueueShortcutKey.self)
            let savedToggleHotkey = try legacy.decodeIfPresent(VoiceInputHotkeyPreset.self, forKey: .start)
                ?? legacy.decodeIfPresent(VoiceInputHotkeyPreset.self, forKey: .stop)
            // Leave migrated defaults unset when they would displace an already configured action.
            let toggleDefault = ClipboardPasteQueueShortcut.defaultToggleHotkey
            let clearDefault = ClipboardPasteQueueShortcut.defaultClearHotkey
            let pasteNext = clipboardPasteQueueHotkey
            let canUseToggleDefault = savedClearHotkey?.conflicts(with: toggleDefault) != true
                && pasteNext?.conflicts(with: toggleDefault) != true
            let canUseClearDefault = !container.contains(.clipboardPasteQueueClearHotkey)
                && savedToggleHotkey?.conflicts(with: clearDefault) != true
                && pasteNext?.conflicts(with: clearDefault) != true
            clipboardPasteQueueToggleHotkey = savedToggleHotkey ?? (canUseToggleDefault ? toggleDefault : nil)
            clipboardPasteQueueClearHotkey = savedClearHotkey ?? (canUseClearDefault ? clearDefault : nil)
        }
        clipboardDetectionEnabled = try container.decodeIfPresent(Bool.self, forKey: .clipboardDetectionEnabled) ?? defaults.clipboardDetectionEnabled
        clipboardAssistantEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .clipboardAssistantEnabled
        ) ?? defaults.clipboardAssistantEnabled
        downloadCompletionFolderActionEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .downloadCompletionFolderActionEnabled
        ) ?? defaults.downloadCompletionFolderActionEnabled
        clipboardAssistantTriggerConfiguration = try container.decodeIfPresent(
            ClipboardAssistantTriggerConfiguration.self,
            forKey: .clipboardAssistantTriggerConfiguration
        ) ?? .default
        clipboardAssistantDismissConfiguration = try container.decodeIfPresent(
            ClipboardAssistantTriggerConfiguration.self,
            forKey: .clipboardAssistantDismissConfiguration
        ) ?? defaults.clipboardAssistantDismissConfiguration
        if container.contains(.clipboardAssistantMouseButton) {
            clipboardAssistantMouseButton = try container.decodeIfPresent(
                Int.self,
                forKey: .clipboardAssistantMouseButton
            )
        } else {
            clipboardAssistantMouseButton = defaults.clipboardAssistantMouseButton
        }
        clipboardAssistantBlacklist = try container.decodeIfPresent(
            Set<String>.self,
            forKey: .clipboardAssistantBlacklist
        ) ?? defaults.clipboardAssistantBlacklist
        let hasAppliedCurrencyDefault = try container.decodeIfPresent(
            Bool.self,
            forKey: .clipboardAssistantCurrencyDefaultApplied
        ) ?? false
        let hasAppliedConversionDefault = try container.decodeIfPresent(
            Bool.self,
            forKey: .clipboardAssistantConversionDefaultApplied
        ) ?? false
        let hasAppliedAppDefault = try container.decodeIfPresent(
            Bool.self,
            forKey: .clipboardAssistantAppDefaultApplied
        ) ?? false
        let storedKindSetVersion = try container.decodeIfPresent(
            Int.self,
            forKey: .clipboardAssistantKindSetVersion
        ) ?? 0
        var enabledKinds = try container.decodeIfPresent(
            Set<ClipboardAssistantKind>.self,
            forKey: .clipboardAssistantEnabledKinds
        ) ?? defaults.clipboardAssistantEnabledKinds
        if enabledKinds.remove(.currency) != nil {
            enabledKinds.insert(.conversion)
        } else if !hasAppliedConversionDefault, !hasAppliedCurrencyDefault, !enabledKinds.isEmpty {
            enabledKinds.insert(.conversion)
        }
        if !hasAppliedAppDefault, !enabledKinds.isEmpty {
            enabledKinds.insert(.app)
        }
        clipboardAssistantCurrencyDefaultApplied = true
        clipboardAssistantConversionDefaultApplied = true
        clipboardAssistantAppDefaultApplied = true
        if !enabledKinds.isEmpty {
            for (version, kinds) in Self.kindsIntroducedByVersion
                where storedKindSetVersion < version {
                enabledKinds.formUnion(kinds)
            }
        }
        clipboardAssistantEnabledKinds = enabledKinds
        clipboardAssistantKindSetVersion = Self.clipboardAssistantKindSetVersionCurrent
        applicationOpenFailureMonitoringEnabled = try container.decodeIfPresent(
            Bool.self, forKey: .applicationOpenFailureMonitoringEnabled
        ) ?? defaults.applicationOpenFailureMonitoringEnabled
        var actionOrders = try container.decodeIfPresent(
            [ClipboardAssistantKind: [ClipboardAssistantActionKind]].self,
            forKey: .clipboardAssistantActionOrders
        ) ?? defaults.clipboardAssistantActionOrders
        if let legacyCurrencyOrder = actionOrders.removeValue(forKey: .currency), actionOrders[.conversion] == nil {
            actionOrders[.conversion] = legacyCurrencyOrder
        }
        let hasAppliedServiceLookupDefault = try container.decodeIfPresent(
            Bool.self,
            forKey: .clipboardAssistantServiceLookupDefaultApplied
        ) ?? false
        if !hasAppliedServiceLookupDefault {
            // Migrate only the former defaults; later explicit search priorities must survive restarts.
            for kind in [ClipboardAssistantKind.flight, .train]
                where actionOrders[kind] == [.search, .openURL, .copyText, .addToQuickNote, .share] {
                actionOrders[kind] = ClipboardAssistantActionOrder.defaults(for: kind)
            }
        }
        clipboardAssistantServiceLookupDefaultApplied = true
        clipboardAssistantActionOrders = ClipboardAssistantActionOrder.normalized(
            actionOrders
        )
        // A malformed priority value must not reset unrelated preferences.
        clipboardAssistantSavedContentPriority = (try? container.decode(
            ClipboardAssistantSavedContentPriority.self,
            forKey: .clipboardAssistantSavedContentPriority
        )) ?? defaults.clipboardAssistantSavedContentPriority
        clipboardAssistantSearchEngine = try container.decodeIfPresent(
            ClipboardAssistantSearchEngine.self,
            forKey: .clipboardAssistantSearchEngine
        ) ?? defaults.clipboardAssistantSearchEngine
        clipboardAssistantCustomSearchURL = try container.decodeIfPresent(
            String.self,
            forKey: .clipboardAssistantCustomSearchURL
        ) ?? defaults.clipboardAssistantCustomSearchURL
        clipboardAssistantLightweightMode = try container.decodeIfPresent(
            Bool.self,
            forKey: .clipboardAssistantLightweightMode
        ) ?? defaults.clipboardAssistantLightweightMode
        clipboardAssistantDisplayDuration = try container.decodeIfPresent(
            ClipboardAssistantDisplayDuration.self,
            forKey: .clipboardAssistantDisplayDuration
        ) ?? defaults.clipboardAssistantDisplayDuration
        clipboardAssistantPromptsForImageSaveLocation = try container.decodeIfPresent(
            Bool.self,
            forKey: .clipboardAssistantPromptsForImageSaveLocation
        ) ?? defaults.clipboardAssistantPromptsForImageSaveLocation
        clipboardAssistantMouseGestureEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .clipboardAssistantMouseGestureEnabled
        ) ?? defaults.clipboardAssistantMouseGestureEnabled
        contextNotesEnabled = try container.decodeIfPresent(Bool.self, forKey: .contextNotesEnabled) ?? defaults.contextNotesEnabled
        contextNoteHoldHotkey = try container.decodeIfPresent(VoiceInputHotkeyPreset.self, forKey: .contextNoteHoldHotkey) ?? defaults.contextNoteHoldHotkey
        sideNoticesEnabled = try container.decodeIfPresent(Bool.self, forKey: .sideNoticesEnabled) ?? defaults.sideNoticesEnabled
        systemNotificationMirroringEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .systemNotificationMirroringEnabled
        ) ?? defaults.systemNotificationMirroringEnabled
        userCareEnabled = try container.decodeIfPresent(Bool.self, forKey: .userCareEnabled) ?? defaults.userCareEnabled
        userCareReminderInterval = UserCareInterval.normalized(
            try container.decodeIfPresent(TimeInterval.self, forKey: .userCareReminderInterval)
                ?? defaults.userCareReminderInterval
        )
        collapsedProgressGlowEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .collapsedProgressGlowEnabled
        ) ?? defaults.collapsedProgressGlowEnabled
        collapsedIslandBubblesEnabled = try container.decodeIfPresent(Bool.self, forKey: .collapsedIslandBubblesEnabled)
            ?? defaults.collapsedIslandBubblesEnabled
        aiTaskResultSweepEnabled = try container.decodeIfPresent(Bool.self, forKey: .aiTaskResultSweepEnabled) ?? defaults.aiTaskResultSweepEnabled
        aiTaskInlineInteractionEnabled = try container.decodeIfPresent(Bool.self, forKey: .aiTaskInlineInteractionEnabled) ?? defaults.aiTaskInlineInteractionEnabled
        aiAccountBalanceNoticeEnabled = try container.decodeIfPresent(Bool.self, forKey: .aiAccountBalanceNoticeEnabled) ?? defaults.aiAccountBalanceNoticeEnabled
        aiAccountBalanceCompactStyle = try container.decodeIfPresent(MediaCompactStyle.self, forKey: .aiAccountBalanceCompactStyle) ?? defaults.aiAccountBalanceCompactStyle
        aiAccountBalancePinnedInCustomIsland = try container.decodeIfPresent(Bool.self, forKey: .aiAccountBalancePinnedInCustomIsland) ?? defaults.aiAccountBalancePinnedInCustomIsland
        aiAccountBalanceMonitoredProviders = try container.decodeIfPresent([String].self, forKey: .aiAccountBalanceMonitoredProviders)
            .map { Set($0.compactMap(AIProvider.init(rawValue:))) } ?? defaults.aiAccountBalanceMonitoredProviders
        aiAccountBalanceDisplayedProviders = try container.decodeIfPresent([String].self, forKey: .aiAccountBalanceDisplayedProviders)
            .map { Set($0.compactMap(AIProvider.init(rawValue:))) } ?? defaults.aiAccountBalanceDisplayedProviders
        aiAccountBalanceMonitoredAntigravityGroups = try container.decodeIfPresent([String].self, forKey: .aiAccountBalanceMonitoredAntigravityGroups)
            .map { Set($0.compactMap(AIAccountBalanceAntigravityGroup.init(rawValue:))) } ?? defaults.aiAccountBalanceMonitoredAntigravityGroups
        aiAccountBalanceDisplayedAntigravityGroups = try container.decodeIfPresent([String].self, forKey: .aiAccountBalanceDisplayedAntigravityGroups)
            .map { Set($0.compactMap(AIAccountBalanceAntigravityGroup.init(rawValue:))) } ?? defaults.aiAccountBalanceDisplayedAntigravityGroups
        aiAccountBalanceMonitoredGeminiSources = try container.decodeIfPresent([String].self, forKey: .aiAccountBalanceMonitoredGeminiSources)
            .map { Set($0.compactMap(AIAccountBalanceGeminiSource.init(rawValue:))) } ?? defaults.aiAccountBalanceMonitoredGeminiSources
        aiAccountBalanceDisplayedGeminiSources = try container.decodeIfPresent([String].self, forKey: .aiAccountBalanceDisplayedGeminiSources)
            .map { Set($0.compactMap(AIAccountBalanceGeminiSource.init(rawValue:))) } ?? defaults.aiAccountBalanceDisplayedGeminiSources
        if let regions = try container.decodeIfPresent([String].self, forKey: .aiAccountBalanceQoderRegions) {
            aiAccountBalanceQoderRegions = Set(regions.compactMap(AIAccountBalanceQoderRegion.init(rawValue:)))
        } else if let region = try decoder.container(keyedBy: LegacyCodingKeys.self)
            .decodeIfPresent(String.self, forKey: .aiAccountBalanceQoderRegion) {
            aiAccountBalanceQoderRegions = Set([region].compactMap(AIAccountBalanceQoderRegion.init(rawValue:)))
        } else {
            aiAccountBalanceQoderRegions = defaults.aiAccountBalanceQoderRegions
        }
        compactStatusPriority = CompactStatusPriority.normalized(
            try container.decodeIfPresent([CompactStatusPriority].self, forKey: .compactStatusPriority)
                ?? defaults.compactStatusPriority
        )
        if let rawValues = try container.decodeIfPresent([String].self, forKey: .moduleOrder) {
            moduleOrder = IslandModuleOrder.normalized(rawValues: rawValues)
        } else {
            moduleOrder = defaults.moduleOrder
        }
        notificationsMuted = try container.decodeIfPresent(Bool.self, forKey: .notificationsMuted) ?? defaults.notificationsMuted
        commandPaletteEnabled = try container.decodeIfPresent(Bool.self, forKey: .commandPaletteEnabled) ?? defaults.commandPaletteEnabled
        commandPaletteAppleShortcutsEnabled = try container.decodeIfPresent(Bool.self, forKey: .commandPaletteAppleShortcutsEnabled) ?? defaults.commandPaletteAppleShortcutsEnabled
        commandPaletteHotkey = try container.decodeIfPresent(VoiceInputHotkeyPreset.self, forKey: .commandPaletteHotkey) ?? defaults.commandPaletteHotkey
        hoverActivationEnabled = try container.decodeIfPresent(Bool.self, forKey: .hoverActivationEnabled) ?? defaults.hoverActivationEnabled
        windowPreviewsEnabled = try container.decodeIfPresent(Bool.self, forKey: .windowPreviewsEnabled) ?? defaults.windowPreviewsEnabled
        activityNoticeDisplayDuration = try container.decodeIfPresent(
            ActivityNoticeDisplayDuration.self,
            forKey: .activityNoticeDisplayDuration
        ) ?? defaults.activityNoticeDisplayDuration
        idleIslandVisible = try? container.decode(Bool.self, forKey: .idleIslandVisible)
        focusModeNoticeDisplayDuration = try container.decodeIfPresent(
            FocusModeNoticeDisplayDuration.self,
            forKey: .focusModeNoticeDisplayDuration
        ) ?? defaults.focusModeNoticeDisplayDuration
        activityNoticeDisplayIDs = try container.decodeIfPresent(
            Set<UInt32>.self,
            forKey: .activityNoticeDisplayIDs
        ) ?? defaults.activityNoticeDisplayIDs
        appearanceMode = try container.decodeIfPresent(
            AppearanceMode.self,
            forKey: .appearanceMode
        ) ?? defaults.appearanceMode
        petEnabled = try container.decodeIfPresent(Bool.self, forKey: .petEnabled) ?? defaults.petEnabled
        petID = try container.decodeIfPresent(String.self, forKey: .petID) ?? defaults.petID
        if [
            "cow", "dog", "duck", "frog", "horse", "monkey", "owl",
            "panda", "parrot", "penguin", "pig", "rabbit", "sloth", "whale",
        ].contains(petID) {
            petID = defaults.petID
        }
        petSelectionMode = (try? container.decode(PetSelectionMode.self, forKey: .petSelectionMode)) ?? defaults.petSelectionMode
        petRandomPool = try? container.decode(Set<String>.self, forKey: .petRandomPool)
        petRotationInterval = (try? container.decode(TimeInterval.self, forKey: .petRotationInterval))
            .map(UserCareInterval.normalized)
        petSide = try container.decodeIfPresent(PetSide.self, forKey: .petSide) ?? defaults.petSide
        mediaShowLyricsAndInfo = try container.decodeIfPresent(Bool.self, forKey: .mediaShowLyricsAndInfo) ?? defaults.mediaShowLyricsAndInfo
        mediaCompactStyle = try container.decodeIfPresent(
            MediaCompactStyle.self,
            forKey: .mediaCompactStyle
        ) ?? defaults.mediaCompactStyle
        mediaVisualizationStyle = try container.decodeIfPresent(MediaVisualizationStyle.self, forKey: .mediaVisualizationStyle)
            ?? defaults.mediaVisualizationStyle
        mediaSeekStep = (try? container.decode(MediaSeekStep.self, forKey: .mediaSeekStep))
            ?? defaults.mediaSeekStep
        islandShowMoreInformation = (try? container.decode(Bool.self, forKey: .islandShowMoreInformation))
            ?? defaults.islandShowMoreInformation
        islandLayoutStyle = try container.decodeIfPresent(IslandLayoutStyle.self, forKey: .islandLayoutStyle)
            ?? defaults.islandLayoutStyle
        islandDisplaySettings = (try? container.decode([String: IslandDisplaySettings].self, forKey: .islandDisplaySettings)) ?? [:]
        islandPlacement = try container.decodeIfPresent(IslandPlacement.self, forKey: .islandPlacement)
            ?? defaults.islandPlacement
        if islandPlacement.mode == .custom {
            lastCustomIslandPlacement = islandPlacement
        } else {
            let savedPlacement = try container.decodeIfPresent(IslandPlacement.self, forKey: .lastCustomIslandPlacement)
            lastCustomIslandPlacement = savedPlacement?.mode == .custom ? savedPlacement : nil
        }
        islandPillWidth = defaults.islandPillWidth
        islandPillHeight = defaults.islandPillHeight
        islandEdgeInset = Self.islandDimension(
            try container.decodeIfPresent(Double.self, forKey: .islandEdgeInset) ?? defaults.islandEdgeInset,
            range: 0...64, fallback: 8
        )
        islandVisualStyle = try container.decodeIfPresent(
            IslandVisualStyle.self,
            forKey: .islandVisualStyle
        ) ?? defaults.islandVisualStyle
        islandControlStyle = try container.decodeIfPresent(
            IslandControlStyle.self,
            forKey: .islandControlStyle
        ) ?? defaults.islandControlStyle
        islandSceneryEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .islandSceneryEnabled
        ) ?? defaults.islandSceneryEnabled
        islandSceneryRegion = try container.decodeIfPresent(
            IslandSceneryRegion.self,
            forKey: .islandSceneryRegion
        ) ?? defaults.islandSceneryRegion
        islandSceneryMode = try container.decodeIfPresent(
            IslandSceneryMode.self,
            forKey: .islandSceneryMode
        ) ?? defaults.islandSceneryMode
        islandNotchBackground = try container.decodeIfPresent(
            IslandNotchBackground.self,
            forKey: .islandNotchBackground
        ) ?? defaults.islandNotchBackground
        islandCollapsedOnTop = try container.decodeIfPresent(
            Bool.self,
            forKey: .islandCollapsedOnTop
        ) ?? defaults.islandCollapsedOnTop
        islandGestureModuleSwipeEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .islandGestureModuleSwipeEnabled
        ) ?? defaults.islandGestureModuleSwipeEnabled
        islandGestureMediaSwipeEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .islandGestureMediaSwipeEnabled
        ) ?? defaults.islandGestureMediaSwipeEnabled
        islandGestureNoticeDismissEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .islandGestureNoticeDismissEnabled
        ) ?? defaults.islandGestureNoticeDismissEnabled
        voiceInputEnabled = try container.decodeIfPresent(Bool.self, forKey: .voiceInputEnabled) ?? defaults.voiceInputEnabled
        voiceInputMode = try container.decodeIfPresent(VoiceInputMode.self, forKey: .voiceInputMode) ?? defaults.voiceInputMode
        voiceInputLanguage = try container.decodeIfPresent(String.self, forKey: .voiceInputLanguage).flatMap(AppLanguage.init(rawValue:))
        voiceInputHotkeyPreset = try container.decodeIfPresent(VoiceInputHotkeyPreset.self, forKey: .voiceInputHotkeyPreset) ?? defaults.voiceInputHotkeyPreset
        voiceRecordingRetentionEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .voiceRecordingRetentionEnabled
        ) ?? defaults.voiceRecordingRetentionEnabled
        voiceRecordingCleanupPolicy = try container.decodeIfPresent(
            VoiceRecordingCleanupPolicy.self,
            forKey: .voiceRecordingCleanupPolicy
        ) ?? defaults.voiceRecordingCleanupPolicy
        voiceModelConfiguration = try container.decodeIfPresent(
            AIModelConfigurationReference.self,
            forKey: .voiceModelConfiguration
        )
        voiceEnabledLexicons = try container.decodeIfPresent(
            Set<VoiceLexicon>.self,
            forKey: .voiceEnabledLexicons
        ) ?? defaults.voiceEnabledLexicons
        voiceCustomHotwords = VoiceLexicon.normalizedCustomTerms(
            try container.decodeIfPresent([String].self, forKey: .voiceCustomHotwords)
                ?? defaults.voiceCustomHotwords
        )
        voiceStructuredFormattingEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .voiceStructuredFormattingEnabled
        ) ?? defaults.voiceStructuredFormattingEnabled
        voiceLipReadingEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .voiceLipReadingEnabled
        ) ?? defaults.voiceLipReadingEnabled
        liveActivityEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .liveActivityEnabled
        ) ?? defaults.liveActivityEnabled
        cloudShareEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .cloudShareEnabled
        ) ?? defaults.cloudShareEnabled
        markdownVaultEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .markdownVaultEnabled
        ) ?? defaults.markdownVaultEnabled
        voiceLipReadingDefaultMode = try container.decodeIfPresent(
            VoiceInputRecognitionMode.self,
            forKey: .voiceLipReadingDefaultMode
        ) ?? defaults.voiceLipReadingDefaultMode
        scrollReverserEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .scrollReverserEnabled
        ) ?? defaults.scrollReverserEnabled
        scrollReverserReverseMouseVertical = try container.decodeIfPresent(
            Bool.self,
            forKey: .scrollReverserReverseMouseVertical
        ) ?? defaults.scrollReverserReverseMouseVertical
        scrollReverserReverseMouseHorizontal = try container.decodeIfPresent(
            Bool.self,
            forKey: .scrollReverserReverseMouseHorizontal
        ) ?? defaults.scrollReverserReverseMouseHorizontal
        scrollReverserReverseTrackpadVertical = try container.decodeIfPresent(
            Bool.self,
            forKey: .scrollReverserReverseTrackpadVertical
        ) ?? defaults.scrollReverserReverseTrackpadVertical
        scrollReverserReverseTrackpadHorizontal = try container.decodeIfPresent(
            Bool.self,
            forKey: .scrollReverserReverseTrackpadHorizontal
        ) ?? defaults.scrollReverserReverseTrackpadHorizontal
        scrollReverserExcludedBundleIDs = Self.normalizedScrollReverserBundleIDs(
            try container.decodeIfPresent([String].self, forKey: .scrollReverserExcludedBundleIDs)
                ?? defaults.scrollReverserExcludedBundleIDs
        )
        voiceCombinedHotkey = try container.decodeIfPresent(
            VoiceInputHotkeyPreset.self,
            forKey: .voiceCombinedHotkey
        )
        voiceAudioOnlyHotkey = try container.decodeIfPresent(
            VoiceInputHotkeyPreset.self,
            forKey: .voiceAudioOnlyHotkey
        )
        voiceLipOnlyHotkey = try container.decodeIfPresent(
            VoiceInputHotkeyPreset.self,
            forKey: .voiceLipOnlyHotkey
        )
        voiceTranslationEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .voiceTranslationEnabled
        ) ?? defaults.voiceTranslationEnabled
        voiceTranslationTargetLanguage = try container.decodeIfPresent(
            String.self,
            forKey: .voiceTranslationTargetLanguage
        ).flatMap(VoiceTranslationTargetLanguage.init(rawValue:)) ?? defaults.voiceTranslationTargetLanguage
        voiceTranslationHotkey = try container.decodeIfPresent(
            VoiceInputHotkeyPreset.self,
            forKey: .voiceTranslationHotkey
        )
        voiceAppStyleEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .voiceAppStyleEnabled
        ) ?? defaults.voiceAppStyleEnabled
        voiceAppStyleRules = try container.decodeIfPresent(
            [VoiceAppStyleRule].self,
            forKey: .voiceAppStyleRules
        ) ?? defaults.voiceAppStyleRules
        shortcutsPanelEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .shortcutsPanelEnabled
        ) ?? defaults.shortcutsPanelEnabled
        // After migration, absent optional bindings mean the user deliberately cleared them.
        let decodedVoiceHotkeyVersion = try container.decodeIfPresent(Int.self, forKey: .voiceHotkeyDefaultsVersion) ?? 0
        if decodedVoiceHotkeyVersion < 1 {
            if voiceInputHotkeyPreset == .optionSpace, voiceCombinedHotkey == nil,
               voiceAudioOnlyHotkey == nil, voiceLipOnlyHotkey == nil {
                voiceInputHotkeyPreset = defaults.voiceInputHotkeyPreset
                if voiceLipReadingDefaultMode == .audioAndLip { voiceLipReadingDefaultMode = defaults.voiceLipReadingDefaultMode }
            }
            voiceCombinedHotkey = voiceCombinedHotkey ?? defaults.voiceCombinedHotkey
            voiceAudioOnlyHotkey = voiceAudioOnlyHotkey ?? defaults.voiceAudioOnlyHotkey
            voiceLipOnlyHotkey = voiceLipOnlyHotkey ?? defaults.voiceLipOnlyHotkey
        }
        if decodedVoiceHotkeyVersion < 2, voiceTranslationHotkey == nil,
           let defaultTranslationHotkey = defaults.voiceTranslationHotkey {
            let occupiedVoiceHotkeys = [voiceInputHotkeyPreset]
                + [voiceCombinedHotkey, voiceAudioOnlyHotkey, voiceLipOnlyHotkey].compactMap { $0 }
            if !occupiedVoiceHotkeys.contains(where: { defaultTranslationHotkey.conflicts(with: $0) }) {
                voiceTranslationHotkey = defaultTranslationHotkey
            }
        }
        voiceHotkeyDefaultsVersion = 2
        screenshotEnabled = try container.decodeIfPresent(
            Bool.self,
            forKey: .screenshotEnabled
        ) ?? defaults.screenshotEnabled
        screenRecordingEnabled = try container.decodeIfPresent(Bool.self, forKey: .screenRecordingEnabled)
            ?? defaults.screenRecordingEnabled
        screenRecordingIncludesIsland = try container.decodeIfPresent(
            Bool.self,
            forKey: .screenRecordingIncludesIsland
        ) ?? defaults.screenRecordingIncludesIsland
        let decodedRecordingHotkeys = try container.decodeIfPresent(
            [String: VoiceInputHotkeyPreset].self, forKey: .screenRecordingHotkeys
        ) ?? defaults.screenRecordingHotkeys
        let recordingShortcutKeys = Set(RecordingShortcutAction.allCases.map { String($0.rawValue) })
        screenRecordingHotkeys = decodedRecordingHotkeys.filter { recordingShortcutKeys.contains($0.key) }
        screenshotHotkey = try container.decodeIfPresent(
            VoiceInputHotkeyPreset.self,
            forKey: .screenshotHotkey
        ) ?? defaults.screenshotHotkey
        screenshotPinHotkey = try container.decodeIfPresent(
            VoiceInputHotkeyPreset.self,
            forKey: .screenshotPinHotkey
        ) ?? defaults.screenshotPinHotkey
        screenshotLongHotkey = try container.decodeIfPresent(
            VoiceInputHotkeyPreset.self,
            forKey: .screenshotLongHotkey
        ) ?? defaults.screenshotLongHotkey
        screenshotEditableStashEnabled = try container.decodeIfPresent(Bool.self, forKey: .screenshotEditableStashEnabled)
            ?? defaults.screenshotEditableStashEnabled
        screenshotToolHotkeys = try (container.decodeIfPresent(
            [String: VoiceInputHotkeyPreset].self,
            forKey: .screenshotToolHotkeys
        ) ?? defaults.screenshotToolHotkeys).filter { ScreenshotHotkeyDefaults.tools[$0.key] != nil }
        let version = try container.decodeIfPresent(Int.self, forKey: .screenshotHotkeyVersion) ?? 0
        let storedStashHotkey = try container.decodeIfPresent(VoiceInputHotkeyPreset.self, forKey: .screenshotStashHotkey)
        let storedEditorLongHotkey = try container.decodeIfPresent(VoiceInputHotkeyPreset.self, forKey: .screenshotEditorLongHotkey)
        let oldEditorLongHotkey = VoiceInputHotkeyPreset(keyCode: 29, carbonModifiers: 0x1000, keyDisplayName: "0")
        let legacyPin = VoiceInputHotkeyPreset(keyCode: 19, carbonModifiers: 0x1000, keyDisplayName: "2")
        let legacyLong = VoiceInputHotkeyPreset(keyCode: 20, carbonModifiers: 0x1000, keyDisplayName: "3")
        let hasLegacyTools = screenshotToolHotkeys == ScreenshotHotkeyDefaults.legacyTools
            || screenshotToolHotkeys == ScreenshotHotkeyDefaults.previousTools
        let isCompleteLegacyDefault = version == 0 && screenshotHotkey == ScreenshotHotkeyDefaults.capture
            && screenshotPinHotkey == legacyPin && screenshotLongHotkey == legacyLong && hasLegacyTools
        let isCompleteVersionOneDefault = version < 2
            && screenshotHotkey == defaults.screenshotHotkey && screenshotPinHotkey == defaults.screenshotPinHotkey
            && screenshotLongHotkey == defaults.screenshotLongHotkey
            && screenshotToolHotkeys == ScreenshotHotkeyDefaults.versionOneTools
        let migratesCompleteDefault = (isCompleteLegacyDefault || isCompleteVersionOneDefault)
            && (storedStashHotkey == nil || storedStashHotkey == defaults.screenshotStashHotkey)
            && (storedEditorLongHotkey == nil || storedEditorLongHotkey == oldEditorLongHotkey)
        if migratesCompleteDefault {
            screenshotPinHotkey = defaults.screenshotPinHotkey
            screenshotLongHotkey = defaults.screenshotLongHotkey
            screenshotToolHotkeys = [:]
        }
        let savedStashHotkey = migratesCompleteDefault ? defaults.screenshotStashHotkey : storedStashHotkey
        let savedEditorLongHotkey = migratesCompleteDefault ? nil : storedEditorLongHotkey
        // Reserve every saved editor action before filling gaps, including customized new-tool shortcuts.
        var occupied = [screenshotPinHotkey] + Array(screenshotToolHotkeys.values)
        occupied += [savedStashHotkey, savedEditorLongHotkey].compactMap { $0 }
        if voiceInputEnabled {
            occupied.append(voiceInputHotkeyPreset)
            if voiceLipReadingEnabled {
                occupied.append(contentsOf: [voiceCombinedHotkey, voiceAudioOnlyHotkey, voiceLipOnlyHotkey].compactMap { $0 })
            }
            if voiceTranslationEnabled, let voiceTranslationHotkey {
                occupied.append(voiceTranslationHotkey)
            }
        }
        if clipboardAssistantEnabled, let hotkey = clipboardAssistantTriggerConfiguration.hotkey {
            occupied.append(hotkey)
        }
        func available(_ preferred: VoiceInputHotkeyPreset) -> VoiceInputHotkeyPreset {
            if !occupied.contains(where: { preferred.conflicts(with: $0) }) { return preferred }
            // Q/M/N/W are omitted because a mistaken Command press can quit, minimize, open, or close a window.
            let candidates: [(UInt32, String)] = [
                (18, "1"), (19, "2"), (20, "3"), (21, "4"), (23, "5"), (22, "6"), (26, "7"), (28, "8"), (25, "9"), (29, "0"),
                (0, "A"), (11, "B"), (8, "C"), (2, "D"), (14, "E"),
            ]
            // At most 14 distinct bindings occupy keys while filling a gap, so one of these 15 keys is free.
            return candidates.map { VoiceInputHotkeyPreset(keyCode: $0.0, carbonModifiers: 0x1000, keyDisplayName: $0.1) }
                .first { candidate in !occupied.contains { candidate.conflicts(with: $0) } }!
        }
        screenshotStashHotkey = savedStashHotkey ?? available(defaults.screenshotStashHotkey)
        occupied.append(screenshotStashHotkey)
        let toolIDs = migratesCompleteDefault
            ? ["rectangle", "ellipse", "brush", "highlighter", "arrow", "number", "text", "mosaic", "extraction"]
            : version < 2 ? ["highlighter", "extraction"] : []
        for id in toolIDs where screenshotToolHotkeys[id] == nil {
            let hotkey = available(ScreenshotHotkeyDefaults.tools[id]!)
            screenshotToolHotkeys[id] = hotkey
            occupied.append(hotkey)
        }
        screenshotEditorLongHotkey = savedEditorLongHotkey ?? available(defaults.screenshotEditorLongHotkey)
        occupied.append(screenshotEditorLongHotkey)
        let smartRegion = ScreenshotHotkeyDefaults.smartRegionID
        if version < 3, screenshotToolHotkeys[smartRegion] == nil {
            screenshotToolHotkeys[smartRegion] = available(ScreenshotHotkeyDefaults.tools[smartRegion]!)
        }
        screenshotHotkeyVersion = ScreenshotHotkeyDefaults.currentVersion
        screenshotPinnedToolbarVisible = try container.decodeIfPresent(
            Bool.self,
            forKey: .screenshotPinnedToolbarVisible
        ) ?? defaults.screenshotPinnedToolbarVisible
        keyboardEnabled = try container.decodeIfPresent(Bool.self, forKey: .keyboardEnabled) ?? defaults.keyboardEnabled
        keyboardSelectedProfileID = try container.decodeIfPresent(String.self, forKey: .keyboardSelectedProfileID) ?? defaults.keyboardSelectedProfileID
        keyboardVolume = try container.decodeIfPresent(Double.self, forKey: .keyboardVolume) ?? defaults.keyboardVolume
        keyboardPlaysReleaseSound = try container.decodeIfPresent(Bool.self, forKey: .keyboardPlaysReleaseSound) ?? defaults.keyboardPlaysReleaseSound
        keyboardUsesPitchVariation = try container.decodeIfPresent(Bool.self, forKey: .keyboardUsesPitchVariation) ?? defaults.keyboardUsesPitchVariation
        keyboardTypingStatsEnabled = try container.decodeIfPresent(Bool.self, forKey: .keyboardTypingStatsEnabled) ?? defaults.keyboardTypingStatsEnabled
        lidCloseAnimationEnabled = try container.decodeIfPresent(Bool.self, forKey: .lidCloseAnimationEnabled) ?? defaults.lidCloseAnimationEnabled
        devPortsEnabled = try container.decodeIfPresent(Bool.self, forKey: .devPortsEnabled) ?? defaults.devPortsEnabled
        devPortsSettings = (try? container.decode(DevPortsSettings.self, forKey: .devPortsSettings))?.normalized()
            ?? defaults.devPortsSettings
    }

    public static func normalizedScrollReverserBundleIDs(_ raw: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for item in raw {
            let trimmed = item.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { continue }
            result.append(trimmed)
        }
        return result.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    private static func islandDimension(_ value: Double, range: ClosedRange<Double>, fallback: Double) -> Double {
        value.isFinite ? min(range.upperBound, max(range.lowerBound, value)) : fallback
    }
}

/// Which side of the Dynamic Island the pet appears on.
public enum PetSide: String, Codable, Sendable {
    case left
    case right
}
