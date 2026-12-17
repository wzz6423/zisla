# macOS 运行时与交互

下文记录历史故障和系统边界；未标为已修复的条目不代表当前版本仍有问题。

## macos-system-alarm-and-dnd-blocked

**2026-07 实测。** `MTAlarmManager` 需要第三方应用拿不到的私有 entitlement；底层存储也受系统权限保护。全局勿扰的读取和修改均被系统拒绝，换 Apple Development 签名不解决。不要把私有接口当成可用接入方案。

**替代方案：** 由应用本地持久化闹钟并调度提醒，必要时打开系统时钟。应用内静音只管 zisla 自己的通知，闹钟不受这层静音影响。

## zisla-activespace-wrong-notification-center

**根因：** 在 `NotificationCenter.default` 注册 `NSWorkspace.activeSpaceDidChangeNotification` 不会收到 workspace 中心发出的事件。全屏 Space 中宠物不刷新。另一个独立故障是面板已可见、尺寸未变时直接返回，导致切换 Space 后没有前置。

**已修复：** `OverlayCoordinator` 与 [`SideNoticePresenter`](../mac/Sources/Zisla/SideNoticePresenter.swift) 使用 workspace 的通知中心；[`IslandPanel`](../mac/Sources/ZislaKit/IslandPanel.swift) 的 `PresentationPlan.refront` 区分尺寸不变但需要重新前置的情形。排查时分别验证事件送达和窗口是否前置，不要先改 `collectionBehavior`。

## zisla-headphone-connection-notice-deduplication

**根因：** 每个耳机连接事件生成新 UUID；旧提醒在队列中的有效期为 3 秒。开启双胶囊浮岛时，两条连接提醒会按左右侧分别显示。

**已修复：** [`SystemMonitorHeadphoneTransient`](../mac/Sources/Zisla/SystemMonitorHeadphoneTransient.swift) 在加入新提醒前清除 `headphone-connection-` 项，再保留最新连接提醒。清理只匹配此类 ID，因此不会移除媒体等无关提醒。离线回归覆盖重复事件和无关项保留。

## zisla-nonactivating-panel-focus-glass

**2026-09 实测。** 在应用自有 `NSPanel` 子类用 `_hasActiveAppearance` 可使非 key 窗口保留完整 Liquid Glass 外观，而不必激活应用。该 selector 不是稳定公开 API，换 SDK 或系统版本后需复核。

**焦点约束：** 自动刷新在禁用隐式动画的零时长上下文里原地 `setFrame`；`makeKeyAndOrderFront` 会抢键盘焦点，`orderOut` 后再显示会丢 key。回归测试可用 `isVisible` 变化区分原地更新与隐藏再显示，不依赖 CI 一定能取得 key 窗口。

## zisla-authorization-prompt-host-activates-app

**根因：** `authorizationPromptHost()` 会激活应用、改变 key 窗口。音频频谱原先无条件创建 host，即使授权已就绪也会打断用户在其他应用里的键盘输入。窗口调用栈取证把问题定位到音频 tap，而非岛体重排。

**已修复：** [`AudioSpectrumService`](../mac/Sources/ZislaKit/AudioSpectrumService.swift) 先直接尝试创建 tap；仅在失败且符合重试条件时创建授权 host，再重试。tap 失败本身并不能证明系统一定会弹权限提示。

## zisla-lyrics-unknown-duration

**根因**　合成的 MediaRemote 字典及适配器 JSON 证实，旧版会将异常时长或进度直接发布给时间显示逻辑。`NaN` 与自身不相等，还会让歌词查询结果无法匹配当前曲目。即使秒数能转为 `Int`，酷狗查询换算毫秒、适配器跳转换算微秒时仍可能越界。

**已修复**　[`NowPlayingService`](../mac/Sources/ZislaKit/NowPlayingService.swift) 在发布前用 `MediaDuration` 校验时长和进度。毫秒取整越界或非正的时长按 `nil` 处理，进度允许零。跳转拒绝非有限输入和超出 `Int64` 的微秒数。控制身份也按规范化时长比较，避免收藏和播放模式覆盖在刷新时被清除。[歌词服务](../mac/Sources/ZislaKit/LyricsService.swift) 复用相同规则，未知时长不参与排序，共用原有的 `nil` 缓存键，酷狗查询省略时长。既有按零或负时长生成的歌词缓存键不再命中；成功取到歌词后，服务按新键写入。

**离线回归**　[快照测试](../mac/Tests/ZislaKitTests/NowPlayingMetadataStalenessTests.swift)断言实际发布的时间、歌词、完整歌手名和无效时长下的收藏覆盖。[播放时钟和跳转测试](../mac/Tests/ZislaKitTests/NowPlayingServiceTests.swift)覆盖时间推算、微秒舍入和越界。[歌词测试](../mac/Tests/ZislaKitTests/LyricsServiceTests.swift)用 `URLProtocol` 对每个异常值单独冷查，再验证跨实例缓存复用与酷狗参数。

## zisla-cursor-hide-exonerated-paths

**2026-09 实测排除。** 退出 zisla 后，QQ 音乐切歌仍会隐藏鼠标指针。合成切歌触发 337 次岛体刷新，隐藏指针断点零命中；在满足空闲条件的 `favoriteState` AX 读取试验中，指针始终可见。结论只排除该案例中的 zisla 路径，没有确定是播放器还是 WindowServer 隐藏了指针，也没有为此修改产品代码。

## zisla-debug-app-ax-trust-needs-open

**2026-09 实测。** TCC 也会考虑责任进程。同一份已有 AX 授权的测试包经 LaunchServices `open` 启动时 `AXIsProcessTrusted()` 为真，直接执行或由 LLDB 启动时却为假，AX 读取会静默返回空。`open` 不会自动授予新权限；先检查 trust，再解释空结果。优先使用仓库受控调试入口启动，只对自己的进程附加调试器。

## zisla-cursor-visibility-oracle

**验证方法：** 当时 `CGCursorIsVisible` 恒真，`NSCursor.currentSystem` 在隐藏时也非空。对获准录屏的隔离场景，比对同一小区域两张截图，一张带 `screencapture -C`、一张不带；先用已知可见和隐藏状态验证检测方法。

**避免误报：** 历史探针只在指针至少静止 1.2 秒、键盘至少空闲 2.5 秒时采样，以免打字隐藏指针或背景变化污染比较。阈值与区域是探针参数，不是系统保证。

## zisla-debug-service-single-slot

**约束：** Git worktree 隔离文件，不隔离运行实例。`make update` 从任一 worktree 重启的是同一调试 LaunchAgent，服务和日志共用。截图或读日志前，先核对 LaunchAgent 的 `program` 指向哪个构建。清理见 [worktree 清单](agents-git-and-worktrees.md#zisla-worktree-cleanup-checklist)。

## zisla-mail-applescript-probe-constraints

**历史排查：** `before`、`after` 是 AppleScript 保留字，`-2741` 先排除语法问题。`inbox` 属于 application；按账户寻址用 `mailbox "INBOX"`。当时的账户收件箱寻址已修并加测试。

**验证边界：** 终端没有完全磁盘访问时，不能把 Envelope Index 路径说成已实测。AppleScript 的账户显示名也不等同于索引里的账户标识；已有非空选择可能因此匹配不到，存在兼容辅助函数不代表调用方已接入。写回测试优先用专用夹具或测试账户，仅对原本已读的测试邮件写回原状态，验证引用能定位且能写入。
