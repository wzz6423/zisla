# 近期已修复的回归

本页记录主线已有修复和当前分支新增修复。这里聚焦根因、应保留的行为和验证重点；完整变更记录以各 PR 和 Git 历史为准。

## macOS 数据与文件

| 问题 | 根因与修复 | 回归重点 |
| --- | --- | --- |
| [每日简报漏算嵌套的屏幕使用时间](../mac/Sources/ZislaKit/DailyBriefingScreenTime.swift) | 同一设备上，短记录截断了较长记录的尾段。后启动的应用只占重叠部分，结束后恢复最近仍有效的记录。 | [合成 SQLite/WAL 回归](../mac/Tests/ZislaKitTests/DailyBriefingScreenTimeTests.swift) 中，编辑器的 60 秒覆盖范围内有 20 秒属于浏览器，合计仍为 60 秒。 |
| [中转文件夹在重启后重复](https://github.com/wzz6423/zisla/pull/471) | 书签解析可能给目录文件 URL 加尾斜杠。用标准化路径比较，保留首次加入的条目。 | 同一目录在单批多次加入、重新加载书签后再次加入，均保持原条目。 |
| [合并下载音视频可能覆盖其他输出](https://github.com/wzz6423/zisla/pull/466) | 合并先写任务目录，完成后才移到最终位置；重试选文件名时也把悬空符号链接当作占用。 | 并发出现同名文件、失败或取消时不覆盖或删除已有文件；重试可另选名字。 |
| [日志截断后漏读或误报会话](../mac/Sources/ZislaKit/IncrementalJSONLReader.swift) | 枚举后文件缩短，提前 EOF 被当作成功。读取器现在会报错，Qwen、Gemini 和 Qoder 只缓存完整读取的结果。 | [Qwen](../mac/Tests/ZislaKitTests/QwenSessionActivityDetectorTests.swift) 和 [Gemini](../mac/Tests/ZislaKitTests/GeminiSessionActivityDetectorTests.swift) 首次读取失败后按当前尾窗重试。[Qoder](../mac/Tests/ZislaKitTests/QoderSessionActivityDetectorTests.swift) 跳过受影响的会话，其他日志仍能正常解析。 |
| [规范等价的 Unicode 复制可能混用历史记录](https://github.com/wzz6423/zisla/pull/465) | Swift 字符串相等不等于 UTF-8 字节相等。用相同长度的 UTF-8 缓冲区比较，使界面与 SQLite 去重口径一致。 | 组合字符、内嵌 NUL、长公共前缀及数据库重开后，保留原字节和置顶状态。 |
| [剪贴板「临时」标签与分区标题](https://github.com/wzz6423/zisla/pull/461) | 将原「非常用」改为「临时」，筛选器与全量视图中的分区标题用同一翻译。 | 17 种语言查表一致；筛选、常用项、持久化和清理行为不变。 |
| [打字统计写入失败后过早重试](../mac/Sources/KeyboardKit/TypingStatsModel.swift) | 写入期间的新按键会预先安排 750 毫秒定时任务，挤掉失败后的退避任务。现在由正在执行的写入循环处理增量和重试。 | [暂停首批写入再追加按键](../mac/Tests/ZislaTests/TypingStatsModelTests.swift)，成功时两批均落盘，首次失败时等待 2 秒，主动保存恢复后每键各计一次。 |
| [无限布局宽度导致中转站闪退](../mac/Sources/Zisla/ShelfModuleView.swift) | SwiftUI 可向自定义网格传入无限宽度；直接把该值转成列数会触发 Double 到 Int 的转换崩溃。布局现在用最小宽度处理非有限提案。 | [网格回归](../mac/Tests/ZislaTests/ShelfContextNoteTests.swift)覆盖无穷、NaN、缺省、零宽和正常宽度。 |
| [最小书签不能跟踪移动后的中转站文件](../mac/Sources/ZislaKit/FileShelfStore.swift) | `FileShelfStore` 在不能创建安全范围书签时使用最小书签；解析时一直带安全范围选项。解析回退会移除该选项，保留安全范围解析优先级。 | [书签回归](../mac/Tests/ZislaKitTests/FileShelfGeneratedFileTests.swift)覆盖安全范围和最小书签跨目录条目重命名。 |

## macOS 交互与生命周期

| 问题 | 根因与修复 | 回归重点 |
| --- | --- | --- |
| [额度开关误绑凭据状态](../mac/Sources/Zisla/SettingsView.swift) | 设置曾按凭据状态启停开关，还会自动移除已保存选择。现在开关独立保存；Pi、Harness、Orca 保留选择并显示连接账户计费状态，不发起独立额度查询；Qwen、Doubao 隐藏不受支持的开关。凭据恢复后立即重试所选额度。 | [开关回归](../mac/Tests/ZislaTests/AIAccountBalanceRegionSettingsTests.swift)验证无凭据和连接计费状态下的选择；[恢复回归](../mac/Tests/ZislaKitTests/AIAccountBalanceMonitorTests.swift)验证一次重试、来源隔离及关闭后不再查询。 |
| [GPT 登录和 Grok Build 额度兼容](../mac/Sources/ZislaKit/AIAccountBalanceService.swift) | 设置页曾忽略已检测凭据；GPT/Codex 请求缺少本机代理和账号字段；空 Grok 登录文件被误判为损坏。Grok Build 保留 Cursor Provider ID。 | [凭据与额度回归](../mac/Tests/ZislaKitTests/AIAccountBalanceCredentialsTests.swift)、[代理与恢复回归](../mac/Tests/ZislaKitTests/AIAccountBalanceServiceTests.swift)验证登录身份、安全头、查询恢复及 17 种语言文档。 |
| [番茄钟批量倒计时重复发布状态](testing-and-debugging.md#zisla-pomodoro-batched-countdown-updates) | 逐项修改已发布数组会为一次 tick 发出多个中间状态。先在局部数组应用到期移除和组操作，再发布一个完整快照。 | [批量更新回归](../mac/Tests/ZislaKitTests/PomodoroEngineTests.swift)核对一次一致快照；[四分之一秒进度回归](../mac/Tests/ZislaKitTests/PomodoroUserCareTests.swift)核对整秒间的进度仍刷新，未变化的 engine 不重复发布。 |
| [异常时长导致歌词丢失、控制覆盖失效或崩溃](macos-runtime.md#zisla-lyrics-unknown-duration) | `NaN` 使同曲身份比较失败，时长取整还可能越界。[歌词服务](../mac/Sources/ZislaKit/LyricsService.swift) 将无效时长统一按未知处理；播放控制身份也使用规范化时长。 | [同曲刷新](../mac/Tests/ZislaKitTests/NowPlayingMetadataStalenessTests.swift)保留歌词和完整歌手名，且无效时长下的收藏覆盖能在同一解析流程中保留；[缓存与查询](../mac/Tests/ZislaKitTests/LyricsServiceTests.swift)复用未知时长的缓存，恢复有效时长后能区分版本。 |
| [快速重启监控时磁盘容量为零](https://github.com/wzz6423/zisla/pull/470) | 首次采样取消时可能未发布结果却写了节流时间。在通过取消检查后才记录采样时间。 | 取消后立即重启可重新采样；正常完成的采样仍受原有节流约束。 |
| [耳机连接提醒占用两侧胶囊] | 连接事件用新 UUID 标识；连续事件的旧队列项仍存活 3 秒，双胶囊布局会把它们放在两侧。入队新连接提醒前先清除同前缀项，保留无关提醒和最新连接。 | [`SystemMonitorHeadphoneTransientTests`](../mac/Tests/ZislaTests/SystemMonitorHeadphoneTransientTests.swift) 验证重复事件只剩最新耳机提醒、无关活动保留，且仅占一个胶囊。 |
| [音频工具列表末项被裁切](https://github.com/wzz6423/zisla/pull/467) | 末项缩放后超出滚动底部。给操作列表留出底部空间，不改变设置列布局。 | 滚到底、搜索定位和窗口缩放后，末项均能完整显示。 |
| [随记滚动条右侧留白](../mac/Sources/Zisla/QuickNoteModuleView.swift) | 固定宽度的列表列额外添加了 8 点右内距，使滚动视图和覆盖式滚动条远离分隔线。移除列级内距，保留行内容内距。 | [`QuickNoteNavigationShortcutTests`](../mac/Tests/ZislaTests/QuickNoteNavigationShortcutTests.swift) 用溢出列表验证滚动视图占满列宽；旧布局会留下 8 点空隙。 |
| [午夜收到系统通知时崩溃](https://github.com/wzz6423/zisla/pull/460) | `NSCalendarDayChanged` 可在后台队列投递，而订阅处理隔离在 `MainActor`。日报及打字统计的相关订阅先切回主队列。 | 从后台队列投递日历日变化，日报正确重排导出时间，不触发隔离断言。 |
| [Swift 本地化、动画和布局套件回归](https://github.com/wzz6423/zisla/pull/459) | 录屏时间线在窄屏堆叠按键，系统监控对齐指标列；更新本地化和布局断言，并在确定的动画中点采样。 | 同时验证窄宽布局、译文与动画中间态，不依赖任意等待时长。 |

## 官网

| 问题 | 根因与修复 | 回归重点 |
| --- | --- | --- |
| [介绍页暂停后缩放没有重绘](https://github.com/wzz6423/zisla/pull/464) | 可见视口尺寸变化时重绘当前帧，隐藏标签页等重新可见时再画。 | 覆盖暂停、播放及隐藏缩放；重绘不推进已暂停的时间线。 |
