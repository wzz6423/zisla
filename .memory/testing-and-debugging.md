# 测试与故障诊断

## zisla-mac-swift-test-full-graph

`swift test --filter` 只筛执行项，仍编译整个包（包含 `Zisla` 可执行目标）。并行会话应使用独立 `--scratch-path`；只要确定某个 target 能否编译时，可用 `swift build --target` 隔离。遇到末尾 `error: fatalError`，往前查实际编译诊断，不要把摘要当根因。

过滤跨 target 做正则匹配；相近 suite 名可能误中。要核对输出中的 suite 和用例数，不能只看退出码。

核对[每日简报的屏幕使用时间](../mac/Sources/ZislaKit/DailyBriefingScreenTime.swift)时，用[合成整秒区间](../mac/Tests/ZislaKitTests/DailyBriefingScreenTimeTests.swift)逐设备、逐秒对照。对报告范围内的每一秒，从满足 `start <= t < end` 的原始记录中按 `(start, end, bundleID)` 取最大者，检查输出恰好归属该应用，空档无人占用。先裁日再比较会抹掉跨午夜记录的起点差异，只核对总秒数也会漏掉应用归属错误。

## zisla-jsonl-truncation-retry

文件枚举和打开之间可能发生截断。读取器按枚举时的文件大小读取；未读到该大小就遇到 EOF 时必须报错。回调可能已处理完整行，因此 Gemini 和 Qwen 只在整次读取成功后提交工作副本；Qoder 只缓存成功解析的会话。合成测试在枚举后同步截断文件、保留时间戳，并在重试前恢复日志，覆盖失败缓存、当前尾窗重试、Qoder 跳过受影响任务及保留其他任务。

首次读取失败时，即使偏移为零，也不能缓存初始化状态；[Gemini](../mac/Tests/ZislaKitTests/GeminiSessionActivityDetectorTests.swift) 和 [Qwen](../mac/Tests/ZislaKitTests/QwenSessionActivityDetectorTests.swift) 重试必须按当前文件大小重建尾窗。读取前置边界字节失败时，保留待检查状态，恢复后仍能识别完整的首行。

[Qoder 文本任务 ID](../mac/Sources/ZislaKit/QoderSessionActivityDetector.swift) 使用枚举路径的原始字符串。macOS 可能把临时目录 URL 的 `/var/...` 展开为 `/private/var/...`；文本 ID fixture 应从目录枚举结果计算，避免路径拼写差异造成误失败。

在 `mac/` 目录运行四个对应套件：

```zsh
(
  JSONL_SCRATCH="$(mktemp -d /tmp/zisla-jsonl-check.XXXXXX)"
  trap 'find "$JSONL_SCRATCH" -depth -delete' EXIT
  zsh Scripts/swift-test.sh --scratch-path "$JSONL_SCRATCH" \
    --filter '(IncrementalJSONLReaderTests|GeminiSessionActivityDetectorTests|QoderSessionActivityDetectorTests|QwenSessionActivityDetectorTests)'
)
```

其中 [reader 故障注入测试](../mac/Tests/ZislaKitTests/IncrementalJSONLReaderTests.swift) 验证截断追加会先回调已完成行，再因提前 EOF 失败。调用方保留的缓存仍可供完整重试，随后追加也不会混入旧的待完成行。

消融验证了两个 EOF 检查的必要性：把读取循环的提前 EOF 错误改回成功结束后，4 个套件中的 5 个回归函数报出 10 条断言问题；移除前置边界字节检查后，文件截断为零字节的尾窗重试漏掉首行。恢复实现后，这 5 个函数在 4 个套件中通过。

## zisla-swiftui-layout-probe

**测量：** 应用视图不便导入测试 target 时，可用独立 `swiftc` 探针，借 `NSHostingView`、`PreferenceKey` 和 run loop 实测 frame。默认居中的 `.frame` 可能将超高内容推到视区顶部之外；逐行宽度相同也不能证明控件没被挤压，应对比子控件自然宽、实测宽高和实际裁切范围。

**黑闪：** 历史案例中，仍可见的不透明窗口清空内容时露出自身背景；真正要关闭窗口时，先 `orderOut` 再清空内容。这里不是 [面板自动刷新](macos-runtime.md#zisla-nonactivating-panel-focus-glass) 的做法。`CGWindowListCreateImage` 在新的 SDK 已不可用；按窗口 ID 截取可能得到透明图，应验证画面确实包含待测区域。

## zisla-token-daily-undercount-root-cause

**2026-07-29 定位。** 旧 `AIStateDatabase.trimUsage()` 按插入位置而非事件时间保留最近 20,000 行。回填更旧的历史事件会占满配额，把较新的样本裁掉。已排除 Codex 缓存字段、JSONL 只读尾部、Claude 消息去重、日聚合逻辑和零用量样本。

**已修复：** 当前 [数据库裁剪](../mac/Sources/ZislaCore/AIStateDatabase.swift) 按 `timestamp DESC, position DESC` 排序；[回归测试](../mac/Tests/ZislaCoreTests/CoreTests.swift) 覆盖旧样本重扫后保留新用量。排查类似问题时先在隔离样本上确认是否触顶，再核对按本地日分组的行数；Apple 参考日期时间戳转换为 Unix 秒需要加 `978307200`。

## zisla-pomodoro-batched-countdown-updates

`PomodoroService.tick` 在局部数组中完成到期移除、组切换和显示文本更新，再发布完整的倒计时数组。活动计时器保留 250 毫秒周期；显示文本和 engine 未变时，服务发送 `objectWillChange` 以刷新进度，不写回未变化的 engine。

[服务回归](../mac/Tests/ZislaKitTests/PomodoroEngineTests.swift)覆盖到期移除、组切换和一次一致数组发布。[用户行为回归](../mac/Tests/ZislaKitTests/PomodoroUserCareTests.swift)覆盖闲置、暂停、运行和独立计时器组合，并断言四分之一秒进度刷新和 engine 不重复发布。

## zisla-background-sound-test-flaky

**2026-09 取证。** `startsAndStopsInstalledBackgroundSoundIfAvailable()` 实际启动音频，历史上在并行全量测试中触发 `player did not see an IO cycle`、进程 signal 6，单跑则能过。精确隔离该用例能判断是音频集成路径造成的失败；跳过不是修复，也不算全量通过。全局 `--no-parallel` 当时会卡在 Codex rollout 用例中，不宜作为替代。

## zisla-typing-stats-retry-backoff

[打字统计模型](../mac/Sources/KeyboardKit/TypingStatsModel.swift) 在等待数据库写入时仍能接收新按键。检查重试间隔时，用 [可控等待和写入暂停点](../mac/Tests/ZislaTests/TypingStatsModelTests.swift) 在首批写入期间追加不同键码，再让写入失败。直接断言下次调度的延迟，能稳定区分普通保存的 750 毫秒与首次重试的 2 秒。主动保存会取消等待，恢复后用临时 SQLite 核对两次输入各计一次。

## zisla-visual-effect-candidate-grid

观感迭代连续两次不对时，用隔离探针生成有标签的候选拼图；在同一底图上并排比较格子尺寸、缩放和混合参数，由开发者选择目标。历史反例：与原图混合 50% 后文字仍可读，而固定缩放在大格上几乎无效。接近预期观感不等于满足隐私遮挡要求。

## zisla-pixel-assertion-metric-choice

全局对比度、极差和标准差无法区分折射与模糊。粗簇底图测相邻格中心的亮度跳变；细簇底图测格内最长同色段、折射后采样颜色是否改变。分别注入「先模糊再像素化」「先像素化再模糊」「关闭折射」，确认断言能拦住对应退化，而不只是正常路径通过。

## zisla-settingsview-release-silgen-crash

**根因：** `SettingsView.body` 类型树接近编译器上限，多处叠加 modifier 后 Debug 仍通过，但 Release 的 SILGen 报 `Possible non-terminating type substitution detected`。

**修复：** 把复合 modifier 封进单个 `ViewModifier`，如历史修复中的 `TextFit`，以减少调用点的嵌套。回归必须覆盖 Release 编译；只验证编译时无需启动或替换全机调试服务。

## zisla-shelf-layout-and-bookmark-fallback

`ShelfGridLayout.sizeThatFits` 接到无穷宽度提案时，不能直接将其转成列数；把有限宽度归到网格最小宽度后再算列。[`ShelfContextNoteTests`](../mac/Tests/ZislaTests/ShelfContextNoteTests.swift) 以无穷、NaN、缺省、零和常规宽度验证有限尺寸。

[`FileShelfStore.makeBookmark`](../mac/Sources/ZislaKit/FileShelfStore.swift) 无法创建安全范围书签时会写入最小书签。`beginAccessing` 必须先尝试安全范围解析，失败后用 `.withoutUI` 解析最小书签；[`FileShelfGeneratedFileTests`](../mac/Tests/ZislaKitTests/FileShelfGeneratedFileTests.swift) 验证重命名后仍可读取文件。

## zisla-quick-note-scrollbar-gutter

`QuickNoteListColumn` 占用固定 152 点宽度。列级 8 点右内距会缩短其 `NSScrollView`，在覆盖式滚动条与分隔线间留下空隙。移除列级内距，不改 `QuickNoteListView` 的行内容内距。[布局回归](../mac/Tests/ZislaTests/QuickNoteNavigationShortcutTests.swift) 用 16 条合成随记确认内容溢出，并断言滚动视图右边缘等于列边缘；旧布局实测相差 8 点。
