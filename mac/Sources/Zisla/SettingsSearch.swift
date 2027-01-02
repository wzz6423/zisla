import AppKit
import Foundation
import ZislaCore
import ZislaKit

enum SettingsSearchAnchor: Hashable {
    case row(String)
    case group(String)
    case pdfOperation(PDFToolOperation)
    case imageOperation(ImageToolOperation)
    case audioOperation(AudioToolOperation)

    func localized(locale: Locale) -> Self {
        switch self {
        case .row(let key): .row(AppLocalization.string(key, locale: locale))
        case .group(let key): .group(AppLocalization.string(key, locale: locale))
        case .pdfOperation, .imageOperation, .audioOperation: self
        }
    }
}

struct SettingsSearchItem: Identifiable, Equatable {
    let section: SettingsSection
    let title: String
    let anchor: SettingsSearchAnchor
    let keywords: [String]

    var id: String { "\(section.rawValue):\(title)" }
}

enum SettingsSearchIndex {
    static func results(for query: String, settings: FeatureSettings, locale: Locale,
                        displayCount: Int = NSScreen.screens.count, displayIDs: [String]? = nil,
                        availableProviders: Set<AIProvider> = Set(AIProvider.allCases),
                        enabledPlugins: Set<SettingsSection> = []) -> [SettingsSearchItem] {
        let terms = query.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !terms.isEmpty else { return [] }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive, .widthInsensitive]

        let matches = items(settings: settings, displayCount: displayCount, displayIDs: displayIDs,
                            availableProviders: availableProviders, enabledPlugins: enabledPlugins).filter { item in
            let keys = [item.title, item.section.title] + item.keywords
            let text = keys.flatMap {
                [$0, AppLocalization.string($0, locale: locale)]
            }.joined(separator: "\n")
            return terms.allSatisfy {
                text.range(of: $0, options: options, locale: locale) != nil
            }
        }
        let titleQuery = terms.joined(separator: " ")
        func exactMatchRank(_ item: SettingsSearchItem) -> Int {
            for key in [item.title] + item.keywords {
                if [key, AppLocalization.string(key, locale: locale)].contains(where: {
                    $0.compare(titleQuery, options: options, locale: locale) == .orderedSame
                }) {
                    return key == item.title ? 2 : 1
                }
            }
            return 0
        }
        return matches.sorted { exactMatchRank($0) > exactMatchRank($1) }
    }

    /// Aliases stay attached to typed destinations so localized searches retain row targets and feature visibility.
    static func items(settings: FeatureSettings, displayCount: Int = NSScreen.screens.count,
                      displayIDs: [String]? = nil, availableProviders: Set<AIProvider> = Set(AIProvider.allCases),
                      enabledPlugins: Set<SettingsSection> = []) -> [SettingsSearchItem] {
        var items: [SettingsSearchItem] = []
        let supportsCustomIsland = displayIDs.map { settings.supportsStatusIconsInIsland(on: $0) }
            ?? settings.supportsStatusIconsInIsland
        let supportsPersistentAIAccountBalance = settings.supportsPersistentAIAccountBalance(on: displayIDs ?? [])

        func rows(_ section: SettingsSection, _ titles: [String]) {
            items += titles.map {
                SettingsSearchItem(section: section, title: $0, anchor: .row($0), keywords: [])
            }
        }

        func entry(_ section: SettingsSection, _ title: String, anchor: SettingsSearchAnchor, keywords: [String] = []) {
            items.append(SettingsSearchItem(section: section, title: title, anchor: anchor, keywords: keywords))
        }

        rows(.general, ["界面语言", "界面外观", "灵动岛展开材质"])
        entry(.general, "zisla风格", anchor: .row("zisla风格"), keywords: ["拟物", "扁平"])
        entry(.general, "四季节日城市", anchor: .row("四季节日城市"),
              keywords: ["灵动岛样式", "春季", "夏季", "秋季", "冬季"])
        if displayCount > 1 {
            entry(.general, "显示器模式", anchor: .group("显示器模式"),
                  keywords: ["灵动岛样式", "灵动岛位置", "灵动岛模式", "刘海模式", "在该屏幕不显示", "摄像头位置", "其他位置", "调整位置"])
            entry(.general, "灵动岛收起材质", anchor: .group("显示器模式"))
        } else {
            rows(.general, ["灵动岛收起材质", "灵动岛样式"])
            if settings.islandLayoutStyle == .pill { rows(.general, ["灵动岛位置"]) }
        }
        entry(.general, "登录时启动", anchor: .row("登录时启动"), keywords: ["开机或登录后自动在后台运行", "需要系统批准"])
        entry(.general, "触控板手势", anchor: .group("触控板手势"), keywords: ["灵动岛样式"])
        for title in ["切换功能页", "控制媒体播放", "关闭临时提示"] {
            entry(.general, title, anchor: .row(title), keywords: ["触控板手势", "灵动岛样式"])
        }
        entry(.plugins, "插件", anchor: .group("插件"),
              keywords: ["官方插件", "第三方插件", "插件来源", "插件目录", "网址"])
        entry(.plugins, "添加插件", anchor: .row("添加插件"),
              keywords: ["插件", "将插件文件夹或 ZIP 拖到此处"])
        for plugin in BuiltInOfficialPlugin.all {
            let section: SettingsSection = enabledPlugins.contains(plugin.section)
                && plugin.section.isVisible(settings: settings, enabledPlugins: enabledPlugins)
                ? plugin.section
                : .plugins
            entry(section, plugin.titleKey,
                  anchor: .row(plugin.titleKey),
                  keywords: ["官方插件", "plugin:\(plugin.id)"] + plugin.keywords)
        }
        if enabledPlugins.contains(.shortcutsPanel) {
            rows(.shortcutsPanel, ["已固定快捷指令", "可用快捷指令"])
        }
        if enabledPlugins.contains(.scrollReverser) {
            rows(.scrollReverser, [
                "反转鼠标垂直滚动", "反转鼠标水平滚动",
                "反转触控板垂直滚动", "反转触控板水平滚动", "排除的应用",
            ])
        }
        if enabledPlugins.contains(.markdownVault) {
            entry(.markdownVault, "笔记库文件夹", anchor: .group("笔记库文件夹"), keywords: ["添加笔记库", "Obsidian", "Markdown"])
            rows(.markdownVault, ["默认子文件夹", "Frontmatter 模板"])
        }
        if settings.voiceInputEnabled {
            rows(.voice, ["组合识别"])
            if enabledPlugins.contains(.lipReading) {
                let alternatives = VoiceInputRecognitionMode.allCases.filter { $0 != settings.voiceLipReadingDefaultMode }
                rows(.voice, ["LipSense（英文）", "LipSense（中文）", "默认识别方式"] + alternatives.map(\.shortcutTitle))
            }
        }
        if enabledPlugins.contains(.liveActivity) {
            entry(.liveActivity, "本机 HTTP 接口", anchor: .row("本机 HTTP 接口"), keywords: ["HTTP", "127.0.0.1", "Bearer", "API", "Live Activity"])
            entry(.liveActivity, "接入方式", anchor: .row("接入方式"), keywords: ["zislactl", "Unix Socket", "curl", "Live Activity SDK"])
        }
        if enabledPlugins.contains(.devPorts) {
            rows(.devPorts, ["端口范围", "显示系统端口", "收起态显示端口数量", "忽略端口"])
        }
        if enabledPlugins.contains(.cloudShare) {
            rows(.cloudShare, [
                "端点地址（HTTPS）", "存储桶名称", "区域",
                "对象前缀（可选）", "自定义 CDN 地址（可选）", "寻址样式", "默认有效期",
                "访问凭据（钥匙串）", "分享历史",
            ])
        }

        rows(.features, [
            "每日简报",
            "显示推荐工具", "媒体播放", "Mac 未使用时关闭背景音", "中转站",
            "链接下载", "剪贴板历史", "剪贴板顺序粘贴", "快捷操作", "日历日程", "天气", "邮件",
            "侧翼通知", "锁屏信息", "专注倒计时", "工具箱提醒", "用户关怀", "AI 进度与用量",
            "语音输入", "窗口预览", "桌面固定", "小工具", "随记", "PDF 工具", "图片工具", "音频工具", "应用音量混音器",
            "键盘音效", "合盖动画", "预览动画", "启用截图", "鼠标移入展开", "显示 zisla 图标",
            "始终置顶", "提示条进度光效", "收起态浮岛", "浏览器下载进度", "原生下载进度", "静音 Zisla 通知",
            "宠物", "自动检查更新", "自动下载更新",
        ])
        entry(.systemAV, "系统音视频设置", anchor: .group("系统音视频设置"))
        rows(.systemAV, [
            "应用音量", "系统输出音量", "屏幕亮度", "摄像头占用提醒", "麦克风占用提醒",
            "键盘背光反馈", "大写锁定反馈",
        ])
        entry(.systemAV, "外接显示器亮度与音量", anchor: .row("外接显示器亮度与音量"), keywords: ["DDC/CI"])
        entry(.systemAV, "麦克风静音", anchor: .row("麦克风静音"),
              keywords: ["快捷键", OnboardingPermissionID.inputMonitoring.titleKey])
        entry(.systemAV, "在灵动岛显示音量和亮度", anchor: .row("在灵动岛显示音量和亮度"),
              keywords: ["HUD", OnboardingPermissionID.inputMonitoring.titleKey, OnboardingPermissionID.accessibility.titleKey])
        entry(.systemAV, "显示样式", anchor: .row("显示样式"), keywords: SystemAVHUDStyle.allCases.map(\.titleKey))
        entry(.informationOthers, "其他", anchor: .group("中转站"), keywords: ["中转站"])
        rows(.informationOthers, ["晃动唤出中转窗口", "投放预设", "局域网快传"])
        entry(.features, "命令面板", anchor: .row("命令面板"),
              keywords: ["搜索命令", "Apple 快捷指令", "command palette"])
        rows(.informationOthers, ["命令面板快捷键", "Apple 快捷指令"])

        entry(.features, "限时亮屏防休眠", anchor: .row("小工具"),
              keywords: ["保持亮屏", "防止空闲休眠"])
        entry(.informationOthers, "剪贴板顺序粘贴", anchor: .group("剪贴板顺序粘贴"), keywords: ["快捷键"])
        for action in ClipboardPasteQueueShortcutAction.allCases {
            let keywords = action == .toggleCollection ? ["开始收集", "完成收集", "停止收集"] : []
            entry(.informationOthers, action.title, anchor: .row(action.title), keywords: keywords)
        }
        entry(.informationOthers, "系统通知镜像", anchor: .row("系统通知镜像"),
              keywords: ["侧翼通知", OnboardingPermissionID.accessibility.titleKey])
        entry(.features, "系统状态与清理", anchor: .row("系统状态与清理"),
              keywords: ["电池监控"])
        if settings.systemMonitorEnabled {
            entry(.scheduledCleanup, "自动切换电源模式", anchor: .row("自动切换电源模式"),
                  keywords: ["电源模式"])
        }
        if settings.systemMonitorEnabled && settings.automaticPowerModeEnabled {
            entry(.scheduledCleanup, "插电默认模式", anchor: .row("插电默认模式"),
                  keywords: ["电源模式"] + BatteryPowerMode.allCases.map(\.menuTitle))
            entry(.scheduledCleanup, "脱电默认模式", anchor: .row("脱电默认模式"),
                  keywords: ["电源模式"] + BatteryPowerMode.allCases.map(\.menuTitle))
            entry(.scheduledCleanup, "20%及以下固定省电", anchor: .row("20%及以下固定省电"),
                  keywords: ["电量不高于20%时保持省电，插电也不切换；超过20%后恢复对应默认模式"])
        }
        if settings.recommendedToolsEnabled {
            rows(.features, ["自动更新推荐工具"])
        }
        rows(.features, ["自动更新依赖组件"])
        if settings.systemMonitorEnabled {
            entry(.scheduledCleanup, "记录历史", anchor: .row("记录历史"),
                  keywords: ["系统历史", "系统状态与清理", "查看历史记录", "导出", "清空", "按分钟记录 CPU、GPU、内存、硬盘、风扇与网络，可随时查看趋势并导出表格"])
            entry(.scheduledCleanup, "自动清理系统垃圾", anchor: .row("自动清理系统垃圾"),
                  keywords: ["系统状态与清理"] + VoiceRecordingCleanupPolicy.allCases.map(\.menuTitle))
            entry(.scheduledCleanup, "清理范围", anchor: .row("清理范围"),
                  keywords: ["自动清理系统垃圾"] + SystemCleanupScope.allCases.map(\.menuTitle))
        }
        entry(.scheduledCleanup, "自动删除剪贴板历史", anchor: .row("自动删除剪贴板历史"),
              keywords: ["按所选周期删除过期历史，常用项目继续保留"] + VoiceRecordingCleanupPolicy.allCases.map(\.menuTitle))
        entry(.scheduledCleanup, "定时倾倒废纸篓", anchor: .row("定时倾倒废纸篓"),
              keywords: ["按所选间隔永久删除废纸篓中的所有项目，无法恢复"] + VoiceRecordingCleanupPolicy.allCases.map(\.menuTitle))
        entry(.scheduledCleanup, "自动清理录音", anchor: .row("自动清理录音"),
              keywords: ["按所选周期删除过期音频，文字记录继续保留"] + VoiceRecordingCleanupPolicy.allCases.map(\.menuTitle))

        for operation in PDFToolOperation.allCases {
            entry(.pdfTools, operation.title, anchor: .pdfOperation(operation),
                  keywords: [operation.detail] + (operation == .watermark ? ["文字水印", "图片水印"] : []))
        }
        for operation in ImageToolOperation.allCases {
            entry(.imageTools, operation.title, anchor: .imageOperation(operation),
                  keywords: [operation.detail, "PNG", "JPEG", "WebP", "AVIF", "JPEG XL", "HEIC", "SVG", "TinyPNG"])
        }
        for operation in AudioToolOperation.allCases {
            entry(.audioTools, operation.title, anchor: .audioOperation(operation),
                  keywords: [operation.detail, "FFmpeg"] + AudioExportFormat.allCases.map(\.title))
        }

        entry(.info, "灵动岛功能顺序", anchor: .group("灵动岛功能顺序"),
              keywords: ["恢复默认顺序"] + IslandModuleOrder.defaultOrder.flatMap { [$0.title, "builtin:\($0.rawValue)"] })
        entry(.dailyBriefing, "每日简报", anchor: .group("每日简报"), keywords: ["简报模板", "简报内容", "导出时间", "读取系统屏幕使用时间"])
        entry(.dailyBriefing, "简报内容", anchor: .row("简报内容"), keywords: DailyBriefingContent.allCases.map(\.title))
        rows(.dailyBriefing, ["简报模板", "导出时间"])
        rows(.workflow, ["播放来源", "歌词与歌曲信息", "收起态音乐样式", "音乐动效"])
        entry(.workflow, "快进快退步长", anchor: .row("快进快退步长"), keywords: MediaSeekStep.allCases.map(\.title))
        rows(.notifications, ["活动展示"])
        let multiDisplayIDs = displayCount > 1 ? displayIDs : nil
        let supportsIdleIslandVisibility = multiDisplayIDs?.contains(where: settings.supportsHidingIdleIsland(on:))
            ?? settings.supportsHidingIdleIsland
        if supportsIdleIslandVisibility { rows(.notifications, ["空闲时显示灵动岛"]) }
        rows(.notifications, ["专注模式展示"])
        if settings.userCareEnabled {
            entry(.notifications, "关怀提醒间隔", anchor: .row("关怀提醒间隔"), keywords: ["用户关怀", "小时", "分钟", "秒"])
        }
        if supportsCustomIsland {
            rows(.info, ["显示应用标识"])
            entry(.info, "展示更多信息", anchor: .row("展示更多信息"),
                  keywords: ["同时展示监控、AI、音乐与状态提示，详细音乐另起一行"])
            entry(.workflow, "机器监控状态显示位置", anchor: .row("机器监控状态显示位置"), keywords: ["状态栏", "灵动岛"])
        }
        if settings.systemMonitorEnabled {
            entry(.workflow, "常驻监控图标", anchor: .row("常驻监控图标"), keywords: ["独立", "菜单栏常驻"])
            if settings.systemMonitorMenuBarLayout.individualEnabled {
                rows(.workflow, ["监控样式"] + SystemMonitorMenuBarMetric.allCases.map(\.menuTitle))
            }
            entry(.workflow, "合并", anchor: .group("settings-search-monitor-layout"), keywords: ["显示数量", "上行", "下行"])
            entry(.workflow, "合并状态图标", anchor: .group("settings-search-monitor-layout"), keywords: [
                "底部指标", "显示电池百分比", "显示充电标记", "接通电源时显示百分比", "电量状态颜色",
                "底部指示样式", "电量环粗细", "图标大小", "Wi-Fi 大小", "电量文字大小",
                "蓝牙音量颜色",
            ] + (settings.supportsHeadphoneConnectionAnimation
                ? ["连接时短暂显示耳机图标", "优先显示网络错误", "耳机图标大小"] : []))
        }
        if settings.lockScreenInfoEnabled {
            rows(.notifications, ["锁屏文字", "显示农历", "锁屏番茄钟卡片", "锁屏 AI 任务状态", "锁屏蓝牙设备电量"])
        }
        entry(.info, "收起态展示优先级", anchor: .group("收起态展示优先级"), keywords: ["恢复默认顺序"])
        if displayCount > 1 {
            entry(.notifications, "通知显示器", anchor: .group("通知显示器"), keywords: ["播放与 AI 活动通知显示在此屏幕"])
        }

        rows(.clipboardAssistant, [
            "关闭弹窗快捷键", "鼠标侧键", "轻量提醒模式",
            "存在时长", "每次保存文件时选择位置", "应用黑名单", "下载与 AirDrop 完成提示", "摇动鼠标记便签",
        ])
        entry(.clipboardAssistant, "快速触发快捷键", anchor: .row("快速触发快捷键"), keywords: ["输入监控"])
        entry(.clipboardAssistant, "鼠标手势快速复制", anchor: .row("鼠标手势快速复制"), keywords: ["辅助功能"])
        entry(.clipboardAssistant, "搜索引擎", anchor: .row("搜索引擎"), keywords: ["自定义搜索网址", "文本搜索使用的搜索引擎"])
        if settings.clipboardAssistantSearchEngine == .custom {
            rows(.clipboardAssistant, ["自定义搜索网址"])
        }
        if settings.contextNotesEnabled {
            rows(.clipboardAssistant, ["便签快捷键"])
        }
        entry(.clipboardAssistant, "识别类型", anchor: .row("识别类型"), keywords: [
            "链接", "IP 地址", "文件路径", "邮箱", "电话号码", "颜色值", "算式", "汇率换算", "换算", "日期时间",
            "地址", "航班", "火车车次", "快递单号", "会议日程", "Emoji 名称", "代码", "Shell 命令",
            "应用程序", "随记与剪贴板匹配", "非 Zisla 全局语言文本", "文本", "图片", "文件", "主动作", "恢复默认顺序",
            "单位换算", "金额换算", "日期加减", "日期间隔", "跨时区时间",
            "应用无法打开", "解决并打开", "使用方法", ".app", "dmg", "隔离标记",
            "系统打不开应用时提醒", "辅助功能", "监听",
            "匹配优先级", "随记优先", "剪贴板优先",
        ])
        entry(.clipboardAssistant, "匹配优先级", anchor: .row("匹配优先级"), keywords: [
            "随记与剪贴板匹配", "随记优先", "剪贴板优先", "同时命中随记和剪贴板历史时优先使用哪一项",
        ])

        entry(.screenshot, "截图快捷键", anchor: .row("截图快捷键"), keywords: ["输入监控"])
        rows(.screenshot, ["钉图快捷键", "长截图", "智能框选", "显示钉图控制条", "鼠标操作", "触控板手势", "允许继续编辑暂存截图"])
        rows(.screenshot, ScreenshotTool.allCases.map(\.title))
        entry(.recording, "录制 Zisla 灵动岛", anchor: .row("录制 Zisla 灵动岛"), keywords: ["灵动岛"])
        rows(.recording, RecordingShortcutAction.allCases.map(\.title))
        rows(.recording, ["恢复默认快捷键"])

        if settings.aiProgressEnabled {
            rows(.ai, ["低额度提醒", "收起态额度样式", "AI 任务结果扫光", "AI 岛内审批与快捷回复"])
            entry(.ai, "活动与用量监控", anchor: .group("活动与用量监控"))
            if supportsPersistentAIAccountBalance {
                entry(.ai, "常驻额度信息", anchor: .row("常驻额度信息"), keywords: ["其他位置常驻额度"])
            }
            entry(.ai, "各供应商额度", anchor: .group("各供应商额度"),
                  keywords: ["监控额度", "展示额度", "Qoder 监控地区"] + AIAccountBalanceQoderRegion.allCases.map(\.title)
                      + AIProvider.allCases.map(AIAccountBalanceCatalog.providerName)
                      + AIAccountBalanceAntigravityGroup.allCases.map(\.title) + AIAccountBalanceGeminiSource.allCases.map(\.title))
            let websites = AIAccountBalanceWebsite.selected(for: availableProviders,
                                                            qoderRegions: Set(AIAccountBalanceQoderRegion.allCases))
            if !websites.isEmpty {
                entry(.ai, "网站额度凭据", anchor: .group("网站额度凭据"),
                      keywords: ["粘贴网站 Cookie", "从默认浏览器导入"] + websites.map(\.title))
            }
            entry(.ai, "用量历史", anchor: .group("用量历史"), keywords: ["AI 用量历史", "Token 消耗趋势", "每日模型用量", "查看历史记录", "导出", "清空"])
        }
        entry(.ai, "CLI 与 Skills", anchor: .group("CLI 与 Skills"), keywords: ["自动更新 CLI", "下载命令", "更新命令"])
        rows(.voice, ["识别语言", "录音模式", "使用模型", "格式化整理", "保留原始录音", "记录目录", "自定义热词"])
        entry(.voice, "语音直译", anchor: .group("语音直译"), keywords: ["翻译", "直译"])
        rows(.voice, ["启用语音直译", "目标语言", "直译快捷键"])
        if settings.voiceModelConfiguration != nil {
            entry(.voice, "按应用切换风格", anchor: .row("按应用切换风格"),
                  keywords: ["应用风格", "添加应用", "从运行中应用添加"] + VoiceAppStylePreset.allCases.map(\.titleKey))
        }
        entry(.voice, "快捷键", anchor: .row("快捷键"), keywords: ["输入监控"])
        entry(.ai, "本地模型", anchor: .group("本地模型"), keywords: ["添加本地模型", "URL / IP:端口", "模型名"])
        entry(.ai, "远端模型与凭据", anchor: .group("远端模型与凭据"), keywords: ["添加远端模型", "协议", "模型名"])
        for lexicon in VoiceLexicon.allCases {
            entry(.voice, lexicon.title, anchor: .row(lexicon.title), keywords: [lexicon.detail])
        }

        rows(.mail, ["新邮件展示"])
        entry(.mail, "邮件账户", anchor: .group("邮件"))
        rows(.keyboardSound, ["键盘音色", "键盘音量", "播放键盘回弹音", "自然音高变化", "记录本地输入统计"])
        for tool in [ManagedTool.ytDLP, .libreOffice, .libvips, .libavif] {
            entry(.download, tool.displayName, anchor: .row(tool.displayName), keywords: ["下载", "Downloads"])
        }
        for location in SaveLocation.allCases {
            entry(.saveLocations, location.title, anchor: .row(location.title),
                  keywords: ["默认保存位置", "更改保存位置"]
                      + (location == .download ? ["默认下载目录", "下载目录"] : []))
        }
        rows(.saveLocations, ["恢复默认位置"])
        entry(.weather, "地点", anchor: .group("地点"), keywords: ["城市、区县或地区", "搜索地区"])
        rows(.weather, ["天气数据"])
        rows(.networkProxy, ["代理链接", "启用本地代理", "代理状态"])
        entry(.pet, "宠物模式", anchor: .row("宠物模式"), keywords: ["固定宠物", "随机轮换", "每天随机"])
        entry(.pet, "当前宠物", anchor: .row("当前宠物"), keywords: ["预览"])
        if settings.petSelectionMode == .randomRotation {
            entry(.pet, "切换间隔", anchor: .row("切换间隔"), keywords: ["每天随机", "自定义"])
            entry(.pet, "随机范围", anchor: .row("随机范围"), keywords: ["选择宠物"])
        }
        rows(.pet, ["导入宠物", "在岛的哪一侧"])
        for permission in OnboardingPermissionID.allCases {
            entry(.permissions, permission.titleKey, anchor: .row(permission.titleKey), keywords: [permission.bodyKey])
        }
        entry(.recommendations, "一键管理", anchor: .group("一键管理"), keywords: ["一键下载所有未安装的推荐工具", "一键更新所有已安装的推荐工具"])
        for tool in ManagedTool.allCases {
            entry(.recommendations, tool.displayName, anchor: .row(tool.displayName), keywords: [tool.purpose])
        }
        rows(.updates, ["更新通道"])
        entry(.updates, "版本", anchor: .group("版本"), keywords: ["检查更新"])
        entry(.updates, "反馈问题", anchor: .row("settings-search-feedback"))

        return items.filter { $0.section.isVisible(settings: settings, enabledPlugins: enabledPlugins) }
    }
}
