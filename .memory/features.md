# 功能索引

按功能定位现行文档和相关开发记忆。入口、默认值、权限和支持版本以链接中的正式说明为准；已安装版本以对应发行说明为准。

| 功能范围 | 现行说明 | 相关开发记忆 |
| --- | --- | --- |
| 灵动岛、锁屏、桌面宠物与多显示器 | [功能总览](../README.zh-CN.md#能做什么)、[顶部触发与窗口架构](../mac/Docs/architecture.zh-CN.md#顶部触发) | [Space 切换](macos-runtime.md#zisla-activespace-wrong-notification-center)、[耳机连接提醒去重](macos-runtime.md#zisla-headphone-connection-notice-deduplication)、[面板焦点与材质](macos-runtime.md#zisla-nonactivating-panel-focus-glass) |
| 12 个岛内模块： 首页、键盘声音与统计、中转、剪贴板、AI 监控、下载、日程、邮件、随记、应用混音、小工具和系统 | [模块列表](../mac/README.zh-CN.md#12-个岛内模块) | [近期回归](recent-regressions.md)、[打字统计写入重试](testing-and-debugging.md#zisla-typing-stats-retry-backoff)、[Mail 账户与寻址](macos-runtime.md#zisla-mail-applescript-probe-constraints)、[闹钟与勿扰边界](macos-runtime.md#macos-system-alarm-and-dnd-blocked) |
| 番茄钟与独立倒计时 | [番茄钟界面](../mac/Sources/Zisla/CompactPomodoroControls.swift) | [批量倒计时快照与进度刷新](testing-and-debugging.md#zisla-pomodoro-batched-countdown-updates) |
| 媒体播放与歌词、音频输出、应用混音、系统音量与亮度 HUD | [macOS 功能说明](../mac/README.zh-CN.md#功能)、[媒体检测](../mac/Docs/architecture.zh-CN.md#媒体检测) | [音频授权与焦点](macos-runtime.md#zisla-authorization-prompt-host-activates-app)、[异常时长和控制身份](macos-runtime.md#zisla-lyrics-unknown-duration)、[切歌指针排查](macos-runtime.md#zisla-cursor-hide-exonerated-paths) |
| AI 活动、用量与额度、状态卡片、CLI 和 Skills 管理 | [AI 功能](../README.zh-CN.md#让-ai-工作状态可见)、[本机工具自动检测](../mac/README.zh-CN.md#自动检测)、[`zislactl` 与接入协议](../mac/Docs/cli-reference.zh-CN.md) | [额度登录、查询代理与 Grok Build 回归](recent-regressions.md#macos-交互与生命周期)、[本机 JSONL 截断与重试](testing-and-debugging.md#zisla-jsonl-truncation-retry)、[用量裁剪](testing-and-debugging.md#zisla-token-daily-undercount-root-cause)、[缓存 Token 口径](agents-git-and-worktrees.md#zisla-codex-cached-input-tokens-subset) |
| 文件中转、投放预设、局域网快传、剪贴板历史、顺序粘贴和快捷操作 | [模块及跨模块能力](../mac/README.zh-CN.md#功能)、[局域网快传](../mac/README.zh-CN.md#局域网快传)、[顺序粘贴](../mac/README.zh-CN.md#剪贴板顺序粘贴) | [中转书签与布局回归](recent-regressions.md#macos-数据与文件)、[剪贴板字节身份与文案](recent-regressions.md#macos-数据与文件)、[网格宽度诊断](testing-and-debugging.md#zisla-shelf-layout-and-bookmark-fallback) |
| 截图、长截图、标注、取色、识图、暂存和钉图 | [截图与暂存](../mac/README.zh-CN.md#截图快捷键与暂存) | [布局取证](testing-and-debugging.md#zisla-swiftui-layout-probe)、[像素断言](testing-and-debugging.md#zisla-pixel-assertion-metric-choice) |
| 录屏工作室、图片、音频和 PDF 工具、每日简报 | [独立工具与工作流](../mac/README.zh-CN.md#独立工具与工作流)、[录屏与混音设计](../mac/Docs/architecture.zh-CN.md#录屏与应用混音) | [布局与主线程回归](recent-regressions.md#macos-交互与生命周期) |
| 桌面固定、语音输入、窗口预览、位置便签、会议、命令面板 | [跨模块能力](../mac/README.zh-CN.md#跨模块能力)、[独立工具与工作流](../mac/README.zh-CN.md#独立工具与工作流) | [面板焦点](macos-runtime.md#zisla-nonactivating-panel-focus-glass)、[辅助功能取证](macos-runtime.md#zisla-debug-app-ax-trust-needs-open) |
| 浏览器进度与原生下载、随记和本机插件 | [浏览器下载进度](../mac/README.zh-CN.md#浏览器下载进度)、[下载器](../mac/README.zh-CN.md#下载器)、[随记](../mac/README.zh-CN.md#随记)、[插件接口](../mac/Docs/plugin-system-design.zh-CN.md) | [下载合并](recent-regressions.md#macos-数据与文件) |
| 权限、隐私与系统限制 | [权限和隐私](../mac/README.zh-CN.md#权限和隐私)、[系统限制](../mac/README.zh-CN.md#系统限制) | [macOS 运行时与交互](macos-runtime.md) |
| 安装、更新、发行与多语言帮助 | [安装与更新](../README.zh-CN.md#快速开始)、[发布指南](../mac/Docs/releasing.zh-CN.md)、[各语言说明](../docs/locales/README.md)、[官网帮助入口](../web/README.zh-CN.md#用户帮助) | [发布与更新](release-and-distribution.md)、[官网与 i18n](web-and-i18n.md) |
