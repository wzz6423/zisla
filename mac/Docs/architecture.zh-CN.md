# 架构与性能设计

[English](architecture.md) | **简体中文** | [其他语言](../../docs/locales/README.md)

## 顶部触发

隐藏态没有透明窗口。`PointerEdgeMonitor` 安装一组全局和本地 `NSEvent` monitor，只处理 `mouseMoved` 与拖拽事件；`ScreenLayoutEngine` 用纯几何判断指针是否进入每块屏幕顶部中央 6 px 区域。

每块屏幕通过 `NSScreenNumber` 对应的 `CGDirectDisplayID` 建立稳定身份。布局始终以 `screen.frame.maxY` 为顶部锚点，支持负坐标、上下排列和无刘海外接屏。

连接多显示器时，在「设置 → 通用 → 显示器模式」分别选择灵动岛模式（摄像头或自定义位置）、刘海模式，或在该屏幕不显示。单屏时隐藏此设置，使用原有全局样式；重新连接后恢复各屏幕的配置。在一块屏幕上展开灵动岛、打开快捷操作、录音或显示临时提示时，其他屏幕的岛保持可见。通知显示器决定在哪些屏幕展示活动通知。

在「设置 → 通知与关怀」打开「空闲时显示灵动岛」。刘海模式或摄像头位置在无活动时显示纯黑灵动岛。关闭开关可隐藏空闲的灵动岛。自定义位置的灵动岛常驻。多屏布局混用时，开关下方列出适用的屏幕。

## 窗口

主岛只保留一个 `.borderless + .nonactivatingPanel`：

- `.statusBar` 层级，不覆盖系统锁屏和系统菜单。
- `.canJoinAllSpaces + .fullScreenAuxiliary` 支持 Space 与普通全屏。
- hover 展开不调用 `NSApp.activate`，不会抢走当前应用焦点。
- 隐藏使用 `orderOut`，菜单栏区域不被透明窗口吞掉。

左右通知面板按需创建，队列为空立即隐藏。

桌面卡片使用非激活面板，默认位于桌面图标上方和普通窗口下方。固定记录保存在 Zisla 的应用支持目录下的 desktop-pins 中。中转站、随记和日程保留原条目引用。剪贴板保留条目的本机副本。

命令面板使用独立的非激活面板，只在用户主动打开时获取键盘焦点。开启 Apple 快捷指令集成后，面板在用户选中快捷指令时调用 `/usr/bin/shortcuts`，并以独立参数传入所选 UUID。 Zisla 将面板收入显示器的冻结画面，再关闭实时面板并显示截图选区。

## 状态与并发

- AppKit、SwiftUI 状态和窗口控制限制在 `MainActor`。
- 下载、天气和 GitHub 请求使用 actor。
- hook 写入的 AI 状态使用目录文件系统事件监听；各 AI 会话源定期比较最近本地会话或活动文件的 mtime/size，未变化时复用解析缓存。
- 自动检测只读取判断任务状态所需的结构化事件、固定状态 marker 或活动元数据，不读取 prompt/answer 正文；任一 Provider 解析失败不会阻断其他 Provider。
- AI 账户额度来自供应商独立采样。Antigravity 的 Gemini 与 Claude/GPT 额度保留各自的重置窗口和低额度提醒。Gemini App 普通对话额度使用同一 Google 账号保存的网站 Cookie 查询；Gemini CLI 保留本地 OAuth 来源。缺失额度不得估算。
- 折叠延迟使用可取消 `Task` 和 generation token，旧任务不能隐藏重新展开的岛。
- 隐藏态没有 `TimelineView`、60 Hz Timer 或持续动画提交。
- 快捷操作的随记与剪贴板匹配（`ClipboardAssistantSavedContentMatcher`）仅在没有更高优先级识别类型命中时延迟执行，按设定优先级检索随记与 SQLite 剪贴板历史并排除完全相同的自匹配条目；后台静默访问系统「备忘录」前先校验已有自动化权限，避免后台复制触发授权弹窗或拉起备忘录，复制匹配结果时通过剪贴板 `changeCount` 抑制循环触发。

[插件系统设计](plugin-system-design.zh-CN.md) 记录本机插件包格式，以及展开页、收起态和设置的后续扩展接口。

## 媒体检测

MediaRemote 提供曲名、封面、进度和控制；Core Audio 14.4+ 的进程对象属性负责确认应用是否存在活动输出流，并在元数据缺失时提供来源应用兜底。进程列表和输出状态使用属性监听器并配合定期复核，不采集音频内容，也不请求屏幕录制或辅助功能权限。暂停、停止和静音来源不会保留在媒体区域。

## 录屏与应用混音

录屏和应用混音与媒体元数据检测是独立路径。录屏请求屏幕录制以及启用的麦克风/摄像头权限，在本机保存所选媒体，并在录屏目录管理工程。应用混音在 macOS 14.4+ 使用 Core Audio tap，需要系统音频录制权限。

替换系统音量和亮度 HUD 需要输入监控和辅助功能权限。键盘反馈需要输入监控。按应用混音使用系统音频录制权限。 在「设置 → 权限」查看权限状态并打开系统设置。 摄像头和麦克风占用提醒显示在收起态灵动岛。 占用提醒只读取使用状态。红色斜杠麦克风表示已确认默认输入设备处于静音。 打开混音页并启用麦克风静音控制后，已有麦克风授权时显示横向音量表，随说话音量填亮刻度，未达到的刻度保持灰色。关闭页面、停用控制、静音、锁屏或撤销权限时停止采集，不保存音频。 音量表铺满该行的可用宽度。点击麦克风图标切换静音。

## 材质

macOS 26 使用单层 SwiftUI `glassEffect`；macOS 14/15 使用单层 `NSVisualEffectView`。系统开启“降低透明度”后改用实体背景。岛面不会叠加多层 blur/material。

## 下载安全边界

Swift 使用 `Process.executableURL` 和参数数组启动 `yt-dlp`，URL 永远位于 `--` 后的独立 argv。运行时禁用配置、插件和 exec，并发排空输出管道，通过 JSON sentinel 解析进度。

只有退出码为 0、完成路径存在、解析符号链接后仍位于授权目录内时任务才成功。每个任务只清理自己的 UUID 临时目录。

## 检查和下载更新

当前选择的更新通道会在本次运行中解析一次公网出口国家码，再由 Sparkle 读取该安装包对应的已签名 appcast，经 HTTPS 下载其中引用的 ZIP，并在解压前验证 EdDSA 归档与 feed 签名，随后替换并重启应用。`CN` 先读取 Gitee（Release 为 `update-release`，Preview 为 `preview`），再回退一次对应 GitHub feed；其他国家码先读取 GitHub，再回退一次 Gitee。无法获取国家码时保留 Gitee 优先；两份 appcast 分别只引用本站已签名的 ZIP。每次发布在共享的 `appcast.xml` 旁再发布每个架构各自的 appcast，单架构安装只请求自己 slice 对应的那份（Rosetta 下的 x86_64 slice 按 `arm64` 请求），因此不会被 Universal 包替换；Universal 安装按自身可执行文件里的 slice 数判定，继续请求 `appcast.xml`，这一份同时服务于按架构更新之前发布的版本。切换设置同时影响自动和手动检查，并重置 Sparkle 的下一次检查周期。内置公钥不含账户信息；私钥仅保存在维护者的 macOS 钥匙串或受保护的私钥文件中。
