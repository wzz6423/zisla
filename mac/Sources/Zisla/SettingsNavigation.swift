import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

enum SettingsSectionGroup: CaseIterable, Identifiable, Hashable {
    case basics
    case information
    case files
    case capture
    case aiAndVoice
    case sound
    case others
    case plugins
    case permissions
    case recommendationsAndUpdates

    var id: Self { self }

    var title: String {
        switch self {
        case .basics: "基础功能"
        case .information: "信息"
        case .sound: "声音"
        case .files: "工具"
        case .capture: "截图与录屏"
        case .aiAndVoice: "AI 与语音"
        case .others: "其他"
        case .plugins: "插件"
        case .permissions: "权限"
        case .recommendationsAndUpdates: "关于"
        }
    }
}

enum SettingsSection: String, CaseIterable, Identifiable {
    case general
    case features
    case plugins
    case info
    case workflow
    case clipboardAssistant
    case notifications
    case dailyBriefing
    case systemAV
    case mail
    case weather
    case informationOthers
    case screenshot
    case recording
    case pdfTools
    case imageTools
    case audioTools
    case ai
    case voice
    case keyboardSound
    case scheduledCleanup
    case saveLocations
    case download
    case networkProxy
    case pet
    case recommendations
    case glide
    case agentChat
    case orbit
    case lipReading
    case devPorts
    case cloudShare
    case shortcutsPanel
    case liveActivity
    case scrollReverser
    case markdownVault
    case permissions
    case updates

    var id: Self { self }

    var group: SettingsSectionGroup {
        switch self {
        case .general, .features, .plugins: .basics
        case .info, .dailyBriefing, .notifications, .workflow, .clipboardAssistant, .systemAV, .mail, .weather, .informationOthers: .information
        case .keyboardSound: .sound
        case .pdfTools, .imageTools, .audioTools: .files
        case .screenshot, .recording: .capture
        case .ai, .voice: .aiAndVoice
        case .download, .saveLocations, .scheduledCleanup, .networkProxy, .pet, .recommendations: .others
        case .glide, .agentChat, .orbit, .lipReading, .devPorts, .cloudShare, .shortcutsPanel, .liveActivity, .scrollReverser, .markdownVault: .plugins
        case .permissions: .permissions
        case .updates: .recommendationsAndUpdates
        }
    }

    /// AI and voice settings need room for their dense content.
    var prefersWideLayout: Bool {
        self == .ai || self == .voice
    }

    var title: String {
        switch self {
        case .general: "通用"
        case .features: "功能"
        case .plugins: "插件"
        case .keyboardSound: "键盘音效"
        case .clipboardAssistant: "快捷操作"
        case .screenshot: "截图"
        case .pdfTools: "PDF 工具"
        case .imageTools: "图片工具"
        case .audioTools: "音频工具"
        case .recording: "录屏"
        case .info: "灵动岛布局"
        case .dailyBriefing: "每日简报"
        case .notifications: "通知与关怀"
        case .workflow: "系统信息"
        case .systemAV: "系统音视频设置"
        case .mail: "邮件"
        case .ai: "AI"
        case .voice: "语音输入"
        case .pet: "宠物"
        case .download: "依赖组件"
        case .saveLocations: "保存位置"
        case .scheduledCleanup: "系统状态与清理"
        case .networkProxy: "网络"
        case .weather: "天气"
        case .informationOthers: "其他"
        case .glide: GlidePlugin.name
        case .agentChat: AgentChatPlugin.titleKey
        case .orbit: IslandModuleOrder.orbit.title
        case .lipReading: LipReadingPlugin.titleKey
        case .devPorts: DevPortsPlugin.titleKey
        case .cloudShare: CloudSharePlugin.titleKey
        case .shortcutsPanel: ShortcutsPanelPlugin.titleKey
        case .liveActivity: "实时活动"
        case .scrollReverser: ScrollReverserPlugin.titleKey
        case .markdownVault: MarkdownVaultPlugin.titleKey
        case .permissions: "权限"
        case .updates: "反馈与更新"
        case .recommendations: "推荐"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape.fill"
        case .features: "switch.2"
        case .plugins: "puzzlepiece.extension.fill"
        case .keyboardSound: "keyboard.badge.ellipsis"
        case .clipboardAssistant: "sparkles.rectangle.stack"
        case .screenshot: "camera.viewfinder"
        case .pdfTools: "doc.text.fill"
        case .imageTools: "photo.stack.fill"
        case .audioTools: "waveform.circle.fill"
        case .recording: "record.circle"
        case .info: "info.circle.fill"
        case .dailyBriefing: "doc.text.image"
        case .notifications: "heart.fill"
        case .workflow: "arrow.triangle.branch"
        case .systemAV: "slider.horizontal.3"
        case .mail: "envelope.fill"
        case .ai: "sparkles"
        case .voice: "mic.fill"
        case .pet: "pawprint.fill"
        case .download: "arrow.down.circle.fill"
        case .saveLocations: "folder.fill"
        case .scheduledCleanup: "calendar.badge.clock"
        case .networkProxy: "network"
        case .weather: "cloud.sun.fill"
        case .informationOthers: "ellipsis.circle.fill"
        case .glide: "cursorarrow.motionlines"
        case .agentChat: AgentChatPlugin.symbol
        case .orbit: IslandModule.orbit.symbol
        case .lipReading: LipReadingPlugin.symbol
        case .devPorts: DevPortsPlugin.symbol
        case .cloudShare: CloudSharePlugin.symbol
        case .shortcutsPanel: ShortcutsPanelPlugin.symbol
        case .liveActivity: "bolt.horizontal.circle"
        case .scrollReverser: ScrollReverserPlugin.symbol
        case .markdownVault: MarkdownVaultPlugin.symbol
        case .permissions: "lock.shield"
        case .updates: "arrow.up.circle"
        case .recommendations: "sparkles"
        }
    }

    static func badgeSymbolFontSize(for symbol: String, base: CGFloat, maxExtent: CGFloat) -> CGFloat {
        let configuration = NSImage.SymbolConfiguration(pointSize: base, weight: .medium)
        guard let size = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)?.size else { return base }
        let extent = max(size.width, size.height)
        guard extent > maxExtent, extent > 0 else { return base }
        return max(8, (base * maxExtent / extent).rounded(.down))
    }

    var iconColor: Color {
        switch self {
        case .general, .features, .informationOthers, .keyboardSound, .permissions: Color(nsColor: .systemGray)
        case .info, .dailyBriefing, .systemAV, .mail, .saveLocations, .networkProxy, .weather, .glide, .agentChat, .orbit, .lipReading, .devPorts, .cloudShare, .shortcutsPanel, .liveActivity, .scrollReverser, .markdownVault: Color(nsColor: .systemBlue)
        case .clipboardAssistant, .screenshot, .imageTools, .ai, .recommendations, .plugins: Color(nsColor: .systemIndigo)
        case .notifications, .recording, .pdfTools, .audioTools, .voice, .scheduledCleanup: Color(nsColor: .systemRed)
        case .workflow, .download, .updates: Color(nsColor: .systemGreen)
        case .pet: Color(nsColor: .systemOrange)
        }
    }

    func iconColor(for symbol: String) -> Color {
        if self == .general, symbol == "sparkles" {
            return Self.general.iconColor
        }
        if let section = Self.allCases.first(where: { $0.symbol == symbol }) {
            return section.iconColor
        }
        if self == .keyboardSound,
           ["waveform", "speaker.wave.2", "arrow.uturn.backward", "waveform.path.ecg", "chart.bar.xaxis"].contains(symbol) {
            return iconColor
        }
        switch symbol {
        case "power", "power.circle.fill", "battery.100percent", "arrow.down.circle", "arrow.down.square.fill",
             "square.and.arrow.down", "arrow.triangle.2.circlepath", "arrow.triangle.branch", "checkmark.seal.fill":
            return Self.download.iconColor
        case "calendar", "calendar.badge.clock", "bell.fill", "bell.badge.fill", "bell.slash.fill",
             SystemNotificationMirror.fallbackSymbolName:
            return Self.recording.iconColor
        case "heart.fill", "music.note", "music.note.list", "play.square.fill",
             "text.quote", "waveform", "speaker.wave.2":
            return Self.voice.iconColor
        case "folder", "folder.fill", "folder.badge.plus", "tray.full.fill", "tray.and.arrow.down":
            return Self.mail.iconColor
        case "clipboard", "clipboard.fill", "note.text", "wrench.and.screwdriver.fill", "wrench.and.screwdriver":
            return Color(nsColor: .systemOrange)
        case "camera.fill", "pin.fill", "sparkle":
            return Self.screenshot.iconColor
        case "doc.viewfinder":
            return Self.pdfTools.iconColor
        case "rectangle.stack":
            return Self.recording.iconColor
        case "doc.richtext", "terminal", "terminal.fill", "chevron.left.forwardslash.chevron.right", "hammer":
            return Self.ai.iconColor
        case "cpu", "chart.bar.fill", "chart.bar.xaxis", "chart.xyaxis.line",
             "gauge.with.dots.needle.67percent", "waveform.path.ecg", "display":
            return Self.info.iconColor
        case "character.bubble", "envelope", "link":
            return Self.mail.iconColor
        case "capsule", "viewfinder", "menubar.rectangle", "macwindow.on.rectangle", "lock.display",
             "rectangle.on.rectangle", "rectangle.on.rectangle.angled", "rectangle.topthird.inset.filled",
             "rectangle.bottomhalf.inset.filled", "rectangle.compress.vertical", "rectangle.split.2x1",
             "laptopcomputer.and.iphone", "keyboard", "computermouse", "hand.tap", "hand.draw.fill":
            return Self.general.iconColor
        case "shippingbox.fill":
            return Self.pet.iconColor
        default:
            return iconColor
        }
    }

    var subtitle: String {
        switch self {
        case .general: "调整语言、外观、启动与展开方式。"
        case .features: "集中开启或关闭所有功能模块。"
        case .plugins: "管理插件开关、目录与本机安装。"
        case .keyboardSound: "键盘音效与输入统计。"
        case .clipboardAssistant: "复制、浏览器下载或 AirDrop 接收完成后显示下一步操作"
        case .screenshot: "启用截图、钉图与全局快捷键"
        case .pdfTools: "在设置中合并、拆分、加密与转换 PDF。"
        case .imageTools: "在本机压缩、转换、缩放与批量导出图片。"
        case .audioTools: "转换、剪辑与处理本地音频。"
        case .recording: "录制屏幕、编辑视频与保存项目。"
        case .info: "调整灵动岛功能顺序、模式与收起态展示优先级。"
        case .dailyBriefing: "设置每日简报的内容、模板与导出时间。"
        case .notifications: "配置锁屏信息、通知展示与关怀提醒。"
        case .workflow: "配置媒体播放与系统监控。"
        case .systemAV: "调节系统音量和亮度，管理摄像头和麦克风提醒。"
        case .mail: "读取已配置的 Mail.app 账户并提醒新邮件"
        case .ai: "管理 AI CLI 与 Skills。"
        case .voice: "选择识别语言，配置快捷键、录音模式和本机记录。"
        case .pet: "设置灵动岛内部的宠物形象。"
        case .download: "管理下载与文档转换所需组件。"
        case .saveLocations: "分别设置各类内容的默认保存位置。"
        case .scheduledCleanup: "管理电源模式与系统垃圾、剪贴板历史和废纸篓的定时清理。"
        case .networkProxy: "配置本地代理，用于更新、安装、下载与 GitHub 访问。"
        case .weather: "管理天气显示、地点和刷新。"
        case .informationOthers: "快捷键"
        case .glide: "用语音或文字操作 Mac。"
        case .agentChat: "对话和工具结果会发送给所选模型。"
        case .orbit: "在灵动岛管理助手、语音和定时任务。"
        case .lipReading: LipReadingPlugin.subtitleKey
        case .devPorts: DevPortsPlugin.subtitleKey
        case .cloudShare: CloudSharePlugin.subtitleKey
        case .shortcutsPanel: ShortcutsPanelPlugin.subtitleKey
        case .liveActivity: "让外部脚本和本地工具将实时进度与状态推送到灵动岛。"
        case .scrollReverser: ScrollReverserPlugin.subtitleKey
        case .markdownVault: MarkdownVaultPlugin.subtitleKey
        case .permissions: "管理 zisla 使用的系统权限。"
        case .updates: "提交问题反馈、管理版本检查与自动更新。"
        case .recommendations: "一键下载和更新精选效率、网络、开发与桌面工具。"
        }
    }

    /// Information configuration stays reachable when its optional features are disabled.
    func isVisible(settings: FeatureSettings, enabledPlugins: Set<SettingsSection> = []) -> Bool {
        switch self {
        case .general, .features, .plugins, .info, .dailyBriefing, .notifications, .workflow, .informationOthers,
             .saveLocations, .scheduledCleanup, .networkProxy, .permissions:
            return true
        case .glide, .agentChat, .orbit, .devPorts, .cloudShare, .shortcutsPanel, .liveActivity, .scrollReverser, .markdownVault:
            return enabledPlugins.contains(self)
        case .lipReading:
            return false
        case .recommendations:
            return settings.recommendedToolsEnabled
        case .keyboardSound:
            return settings.keyboardEnabled
        case .clipboardAssistant:
            return settings.clipboardAssistantEnabled
        case .screenshot:
            return settings.screenshotEnabled
        case .pdfTools:
            return settings.pdfToolsEnabled
        case .imageTools:
            return settings.imageToolsEnabled
        case .audioTools:
            return settings.audioToolsEnabled
        case .recording:
            return settings.screenRecordingEnabled
        case .systemAV:
            return settings.volumeMixerEnabled
        case .mail:
            return settings.mailEnabled
        case .ai:
            return settings.aiProgressEnabled || !enabledPlugins.isDisjoint(with: [.glide, .agentChat, .orbit])
        case .voice:
            return settings.voiceInputEnabled
        case .pet:
            return settings.petEnabled
        case .download:
            return settings.downloaderEnabled || settings.pdfToolsEnabled || settings.imageToolsEnabled
        case .weather:
            return settings.weatherEnabled
        case .updates:
            return settings.updateChecksEnabled
        }
    }
}

struct SettingsSidebar: View {
    @ObservedObject var input: SettingsInput
    let settings: FeatureSettings
    var enabledPluginSections: Set<SettingsSection> = []
    let appVersion: String
    var settingsSearchFieldFocused: FocusState<Bool>.Binding
    let onSelect: (SettingsSection) -> Void
    let onSubmitSearch: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var focusPulse = SettingsSidebarFocusPulse()

    private struct SelectionBounds: PreferenceKey {
        static var defaultValue: Anchor<CGRect>? { nil }
        static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
            value = nextValue() ?? value
        }
    }

    var body: some View {
        let selection = input.selection
        let raised = focusPulse.isRaised && !reduceMotion
        let focus = SettingsSidebarFocus(
            visible: SettingsSection.allCases.filter { $0.isVisible(settings: settings, enabledPlugins: enabledPluginSections) },
            selection: raised ? selection : nil
        )
        VStack(alignment: .leading, spacing: 0) {
            settingsSearchField
                .padding(.trailing, 12)

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ForEach(SettingsSectionGroup.allCases) { group in
                        if let sections = focus.groups[group] {
                            VStack(alignment: .leading, spacing: 5) {
                                AppLocalizedText(group.title)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 10)
                                    .padding(.bottom, 2)
                                    .blur(radius: raised ? 1.6 : 0)
                                    .opacity(raised ? 0.56 : 1)
                                    .settingsScrollTopRecede(
                                        topZone: 64,
                                        bottomZone: 68,
                                        anchor: .leading
                                    )
                                ForEach(sections) { section in
                                    sidebarButton(section, depth: focus.depth(of: section))
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
                .padding(.trailing, 6)
                .coordinateSpace(name: SettingsScrollTopRecede.sidebarContentSpace)
                .background(
                    SidebarDocumentWidth(scrollersHidden: raised) { offset in
                        focusPulse.observeScrollOffset(offset)
                    }
                    .frame(width: 0, height: 0)
                )
                .animation(reduceMotion ? nil : .smooth(duration: raised ? 0.18 : 0.36), value: raised)
            }
            .coordinateSpace(name: "settings-sidebar-scroll")
            .scrollIndicators(.visible)
            .thinScrollChrome(softensEdges: true)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .environment(\.settingsScrollTopRecedeEnabled, true)
            .backgroundPreferenceValue(SelectionBounds.self) { anchor in
                if let anchor {
                    GeometryReader { geometry in
                        let row = geometry[anchor]
                        let frame = SettingsSidebarSelectionStyle.selectionFrame(
                            viewportWidth: geometry.size.width,
                            row: row,
                            raised: raised,
                            scrollerWidth: NSScroller.scrollerWidth(for: .mini, scrollerStyle: .legacy)
                        )
                        Group {
                            if raised {
                                SettingsSidebarSelection(raised: true, glowColor: selection.iconColor)
                            } else {
                                SettingsSelectionGlass(
                                    shape: RoundedRectangle(cornerRadius: 8, style: .continuous),
                                    showsShadow: false,
                                    selected: true,
                                    glowColor: selection.iconColor
                                )
                            }
                        }
                        .frame(width: frame.width, height: frame.height)
                        .position(x: frame.midX, y: frame.midY)
                        .animation(raised ? ZislaMotion.selection : nil, value: selection)
                        .animation(reduceMotion ? nil : .smooth(duration: raised ? 0.32 : 0.56), value: raised)
                    }
                    .clipped()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
            .padding(.top, 18)

            Spacer(minLength: 12)

            HStack(spacing: 6) {
                Text(AppLocalization.format("版本 %@", locale: locale, [appVersion]))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .fitsSingleLine(0.7)
                Spacer(minLength: 0)
                Button {
                    ApplicationTermination.request()
                } label: {
                    HStack(spacing: 6) {
                        IconButtonLabel(
                            symbol: "power",
                            size: .compact,
                            showsInactiveBackground: false
                        )
                        Text(AppLocalization.string("退出", locale: locale))
                            .font(.system(size: 11, weight: .medium))
                            .fitsSingleLine(0.7)
                    }
                    .padding(.trailing, 7)
                    .background { ControlGlassBackground(isCapsule: true) }
                    .clipShape(Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(PressableStyle(hoverScale: 1.018, pressedScale: 0.965))
                .help(AppLocalization.string("退出应用", locale: locale))
                .accessibilityLabel(AppLocalization.string("退出应用", locale: locale))
            }
            .frame(maxWidth: .infinity)
            .padding(.trailing, 12)
        }
        .padding(.leading, 12)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(Color.primary.opacity(colorScheme == .dark ? 0.035 : 0.025))
        .overlay(alignment: .bottom) {
            SettingsWeatherAmbientOverlay(height: SettingsWeatherGeometry.ambientBandHeight, particleCount: 7)
        }
    }

    private func sidebarButton(_ section: SettingsSection, depth: CGFloat) -> some View {
        let selected = input.selection == section
        return Button {
            focusPulse.select(reduceMotion: reduceMotion)
            onSelect(section)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: section.symbol)
                    .font(.system(size: SettingsSection.badgeSymbolFontSize(for: section.symbol, base: 15, maxExtent: 20), weight: .medium))
                    .foregroundStyle(.white)
                    .skeuomorphicSymbolMotion(section.symbol)
                    .frame(width: 24, height: 24)
                    .background(section.iconColor, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                AppLocalizedText(section.title)
                    .font(.system(size: 13, weight: .medium))
                    .fitsLines(2, minScale: 0.85)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 38)
            .contentShape(Rectangle())
            .skeuomorphicHoverGroup()
        }
        .buttonStyle(PressableStyle(hoverScale: 1.018, pressedScale: 0.965))
        .foregroundStyle(selected ? Color.accentColor : Color.primary)
        .blur(radius: depth * 2.9)
        .opacity(1 - depth * 0.46)
        .settingsScrollTopRecede(
            topZone: 64,
            bottomZone: 68,
            anchor: .center
        )
        .animation(selected || reduceMotion ? nil : ZislaMotion.selection, value: selected)
        .anchorPreference(key: SelectionBounds.self, value: .bounds) { selected ? $0 : nil }
        .accessibilityLabel(AppLocalization.format("%@设置", locale: locale, [AppLocalization.string(section.title, locale: locale)]))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var settingsSearchField: some View {
        HStack(spacing: 5) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField(AppLocalization.string("搜索设置", locale: locale), text: $input.settingsQuery)
                .textFieldStyle(.plain)
                .focused(settingsSearchFieldFocused)
                .accessibilityIdentifier("settings-search-field")
                .accessibilityLabel(AppLocalization.string("搜索设置", locale: locale))
                .onSubmit {
                    onSubmitSearch()
                }
                .onExitCommand { input.settingsQuery = "" }
            if !input.settingsQuery.isEmpty {
                Button {
                    input.settingsQuery = ""
                    settingsSearchFieldFocused.wrappedValue = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help(AppLocalization.string("清除", locale: locale))
                .accessibilityLabel(AppLocalization.string("清除", locale: locale))
            }
        }
        .font(.system(size: 13))
        .padding(.horizontal, 12)
        .frame(height: 34)
        .background { ControlGlassBackground(isCapsule: true) }
        .overlay { SettingsWeatherInputDecoration(isCapsule: true) }
    }
}

@MainActor
final class SettingsInput: ObservableObject {
    let imageTools = ImageToolsModel()
    let imageRecognition = ImageToolsRecognitionModel()

    private struct Destination: Equatable {
        let section: SettingsSection
        let searchTarget: SettingsSearchAnchor?
        let voicePage: VoiceSettingsPage?
    }

    @Published var selection: SettingsSection = .general {
        didSet {
            if selection != oldValue {
                searchTarget = nil
                recordDestination()
            }
        }
    }
    @Published var voicePage: VoiceSettingsPage = .settings {
        didSet {
            if voicePage != oldValue && selection == .voice {
                searchTarget = nil
                recordDestination()
            }
        }
    }
    @Published var isSidebarVisible = true
    @Published var weatherQuery = ""
    @Published var settingsQuery = "" {
        didSet {
            // The native field editor can write the cleared value again after selecting a result.
            if settingsQuery != oldValue { searchTarget = nil }
        }
    }
    @Published var searchTarget: SettingsSearchAnchor? {
        didSet {
            if case .imageOperation(let operation) = searchTarget {
                selectImageOperation(operation)
                if operation != selectedImageOperation { searchTarget = .imageOperation(selectedImageOperation) }
            }
        }
    }
    @Published private(set) var selectedImageOperation: ImageToolOperation = .compress
    @Published var imageOptions = ImageToolsPendingOptions()
    @Published var pendingTrashCleanupPolicy: VoiceRecordingCleanupPolicy?
    private var history = [Destination(section: .general, searchTarget: nil, voicePage: nil)]
    private var historyIndex = 0
    private var isRestoringDestination = false

    var isSearching: Bool {
        !settingsQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var selectedPDFOperation: PDFToolOperation {
        if case .pdfOperation(let operation) = searchTarget { return operation }
        return .merge
    }

    func selectImageOperation(_ operation: ImageToolOperation) {
        guard operation != selectedImageOperation, !imageTools.isProcessing, !imageRecognition.isProcessing else { return }
        imageTools.discardResults()
        imageTools.discardEdits()
        imageTools.message = nil
        imageRecognition.clear()
        selectedImageOperation = operation
        searchTarget = .imageOperation(operation)
        recordDestination()
    }

    var selectedAudioOperation: AudioToolOperation {
        if case .audioOperation(let operation) = searchTarget { return operation }
        return .convert
    }

    func select(_ section: SettingsSection, searchTarget: SettingsSearchAnchor? = nil) {
        isRestoringDestination = true
        selection = section
        settingsQuery = ""
        if section == .voice && searchTarget != nil {
            voicePage = .settings
        }
        self.searchTarget = searchTarget
        isRestoringDestination = false
        recordDestination()
    }

    func requestTrashCleanupPolicy(_ policy: VoiceRecordingCleanupPolicy, settings: inout FeatureSettings) {
        if settings.trashCleanupPolicy == .never && policy != .never {
            pendingTrashCleanupPolicy = policy
        } else {
            pendingTrashCleanupPolicy = nil
            settings.trashCleanupPolicy = policy
        }
    }

    func confirmTrashCleanupPolicy(settings: inout FeatureSettings) {
        guard let policy = pendingTrashCleanupPolicy else { return }
        pendingTrashCleanupPolicy = nil
        settings.trashCleanupPolicy = policy
    }

    func canNavigate(backward: Bool, settings: FeatureSettings, enabledPlugins: Set<SettingsSection> = []) -> Bool {
        destinationIndex(backward: backward, settings: settings, enabledPlugins: enabledPlugins) != nil
    }

    func navigate(backward: Bool, settings: FeatureSettings, enabledPlugins: Set<SettingsSection> = []) {
        guard let index = destinationIndex(backward: backward, settings: settings, enabledPlugins: enabledPlugins) else { return }
        let destination = history[index]
        isRestoringDestination = true
        selection = destination.section
        settingsQuery = ""
        if let page = destination.voicePage { voicePage = page }
        searchTarget = destination.searchTarget
        historyIndex = index
        isRestoringDestination = false
    }

    private func recordDestination() {
        guard !isRestoringDestination else { return }
        let destination = Destination(
            section: selection,
            searchTarget: searchTarget,
            voicePage: selection == .voice ? voicePage : nil
        )
        guard history[historyIndex] != destination else { return }
        history.removeSubrange((historyIndex + 1)..<history.count)
        history.append(destination)
        historyIndex = history.count - 1
    }

    private func destinationIndex(backward: Bool, settings: FeatureSettings, enabledPlugins: Set<SettingsSection>) -> Int? {
        stride(
            from: historyIndex + (backward ? -1 : 1),
            to: backward ? -1 : history.count,
            by: backward ? -1 : 1
        ).first { index in
            history[index].section.isVisible(settings: settings, enabledPlugins: enabledPlugins)
                && history[index] != history[historyIndex]
        }
    }
}

enum VoiceSettingsPage: String, CaseIterable, Identifiable {
    case settings
    case history

    var id: Self { self }

    var title: String {
        switch self {
        case .settings: "语音设置"
        case .history: "语音记录"
        }
    }
}

struct SidebarDocumentWidth: NSViewRepresentable {
    let scrollersHidden: Bool
    let onScrollOffset: (CGFloat) -> Void

    func makeNSView(context: Context) -> Marker {
        let marker = Marker()
        marker.scrollersHidden = scrollersHidden
        marker.onScrollOffset = onScrollOffset
        return marker
    }

    func updateNSView(_ view: Marker, context: Context) {
        let changed = view.scrollersHidden != scrollersHidden
        view.scrollersHidden = scrollersHidden
        view.onScrollOffset = onScrollOffset
        if changed || view.needsConfiguration {
            view.scheduleUpdate()
        }
    }

    static func dismantleNSView(_ view: Marker, coordinator: ()) {
        view.tearDown()
    }

    final class Marker: NSView {
        var scrollersHidden = false
        var onScrollOffset: ((CGFloat) -> Void)?
        private weak var configuredScroller: NSScroller?
        private weak var observedClipView: NSClipView?
        private var boundsObserver: NSObjectProtocol?
        private var originalScrollerAlpha: CGFloat = 1
        private var widthConstraint: NSLayoutConstraint?
        private var previousAutoresizingMaskTranslation = false
        private var updateScheduled = false
        private var isTornDown = false

        var needsConfiguration: Bool {
            observedClipView == nil || widthConstraint == nil
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            scheduleUpdate()
        }

        func scheduleUpdate() {
            guard !isTornDown, !updateScheduled else { return }
            updateScheduled = true
            DispatchQueue.main.async { [weak self] in
                guard let self, !isTornDown else { return }
                self.updateScheduled = false
                self.updateWidthConstraint()
            }
        }

        func updateWidthConstraint() {
            let scroll = window == nil ? nil : enclosingScrollView
            let document = scroll?.documentView
            let clip = scroll?.contentView
            let scroller = scroll?.verticalScroller
            if configuredScroller !== scroller {
                restoreScrollerAlpha()
                configuredScroller = scroller
                originalScrollerAlpha = scroller?.alphaValue ?? 1
            }
            scroller?.alphaValue = scrollersHidden ? 0 : originalScrollerAlpha
            observeClipView(clip)
            guard widthConstraint?.firstItem !== document || widthConstraint?.secondItem !== clip else { return }

            if let previous = widthConstraint?.firstItem as? NSView {
                widthConstraint?.isActive = false
                previous.translatesAutoresizingMaskIntoConstraints = previousAutoresizingMaskTranslation
            }
            widthConstraint = nil
            guard let document, let clip else { return }
            // The legacy scrollbar occupies part of SwiftUI's proposed document width.
            previousAutoresizingMaskTranslation = document.translatesAutoresizingMaskIntoConstraints
            document.translatesAutoresizingMaskIntoConstraints = false
            widthConstraint = document.widthAnchor.constraint(equalTo: clip.widthAnchor)
            widthConstraint?.isActive = true
        }

        private func observeClipView(_ clip: NSClipView?) {
            guard observedClipView !== clip else { return }
            if let boundsObserver {
                NotificationCenter.default.removeObserver(boundsObserver)
                self.boundsObserver = nil
            }
            observedClipView = clip
            guard let clip else { return }
            clip.postsBoundsChangedNotifications = true
            boundsObserver = NotificationCenter.default.addObserver(
                forName: NSView.boundsDidChangeNotification,
                object: clip,
                queue: .main
            ) { [weak self, weak clip] _ in
                MainActor.assumeIsolated {
                    guard let self, let clip, self.observedClipView === clip else { return }
                    let distanceFromTop: CGFloat
                    if let document = clip.enclosingScrollView?.documentView {
                        distanceFromTop = document.isFlipped
                            ? max(0, clip.bounds.origin.y)
                            : max(0, document.bounds.height - clip.bounds.maxY)
                    } else {
                        distanceFromTop = max(0, clip.bounds.origin.y)
                    }
                    self.onScrollOffset?(distanceFromTop)
                }
            }
        }

        func tearDown() {
            isTornDown = true
            onScrollOffset = nil
            if let boundsObserver {
                NotificationCenter.default.removeObserver(boundsObserver)
                self.boundsObserver = nil
            }
            observedClipView = nil
            restoreScrollerAlpha()
            if let document = widthConstraint?.firstItem as? NSView {
                widthConstraint?.isActive = false
                document.translatesAutoresizingMaskIntoConstraints = previousAutoresizingMaskTranslation
            }
            widthConstraint = nil
        }

        func restoreScrollerAlpha() {
            configuredScroller?.alphaValue = originalScrollerAlpha
            configuredScroller = nil
        }
    }
}
