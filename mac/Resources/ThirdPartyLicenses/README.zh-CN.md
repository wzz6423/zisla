# 第三方声明
[English](README.md) | **简体中文**

Glider 包含来自[上游计算机操作项目](https://github.com/PycKamil/skyfall/tree/6b0f18736158554b985393be26b8305365fb3d2c)的
Swift 推理、决策和模型下载源码。源码固定在 v0.4.1（commit `6b0f18736158554b985393be26b8305365fb3d2c`），
并存放在 `mac/Vendor/GliderCore`。推理程序使用 Zisla 提供的窗口快照，并跳过上游个人语音词典。
Copyright (c) 2026 Kamil Pyć。MIT 许可证见 `GliderCore-LICENSE.txt`。

LipSense 插件引入了 [LipflowKit](https://github.com/amywork777/lipflow/tree/748ff059067b7f9c4bc3d851d09f4aabaa49d11b)
的裁剪 Swift 子集（位于 `mac/Vendor/LipflowKit`，MIT 许可证见 `LipflowKit-LICENSE.txt`），以及
[ONNX Runtime 1.23.2](https://github.com/microsoft/onnxruntime/releases/tag/v1.23.2)
的 C API 头文件（位于 `mac/Sources/CLipReadingORT`，MIT 许可证见 `ONNXRuntime-LICENSE.txt`）。
可选的英文唇读模型权重和词表来自 [eschmechel/auto-avsr-lrs3-vsr-int8-onnx](https://huggingface.co/eschmechel/auto-avsr-lrs3-vsr-int8-onnx)，
仅限非商业研究使用（见上游模型卡）。[魔搭](https://modelscope.cn/models/wzz6423/zisla-lip-reading/files)（`553c48d28dde5980c9dc16f18d8561296fded12c`）
和 [Hugging Face](https://huggingface.co/wzz6423/zisla-lip-reading/tree/0b232a7d002c95214bd40d1b684176e6edb425da) 两个固定版本使用相同的 SHA-256 校验值。
运行库来自 ONNX Runtime 官方发布页或对应的 GitHub 发布资源 API（Apple 芯片下载与 `ORT_API_VERSION` 23 头文件 ABI 兼容的 `1.32.0`，Intel 芯片下载 `1.23.2`）。
可选的普通话唇读图 cnvsrc2025.onnx 由 mac/Scripts/generate-lipsense-graph.py 根据 CNVSRC 2025 VSR 基准模型生成。图文件不含模型权重。LipSense 会按需从 Hugging Face revision b16f238d0df860da7e3b9834f959780b1d388f44 或魔搭 revision 89d927c6453bde23e1ec5f56b90b05adbd95d2f2 下载权重。权重 SHA-256 为 577cd9558eea111683a406bc25d69c7161cdb79534c2273fc0d0f044c356231c。中文词表来自 commit e5c4454016ba4eef9e586e77dd58e8981bb5c3e1 的 CNVSRC 2025 VSR 源码。SHA-256 为 635e12ebb5f7dcd60637a4f3c329cd543f1e0e34aa4a6d62ba87185c3666aae0。
上游 VSR 许可证把源码用途限制为非商业研究和基准比较。普通话模型也仅供非商业研究使用。Zisla 不包含或再分发模型权重。

Google 的 [LiteRT-LM](https://github.com/google-ai-edge/LiteRT-LM) 和
[LiteRT](https://github.com/google-ai-edge/LiteRT) Apple Core AI 调度库沿用该版本的 `config/runtime.lock`。
可选的 [Zisla Gemma 4 E2B 模型](https://modelscope.cn/models/wzz6423/zisla-glider)优先从魔搭下载，
并以固定版本的 [Hugging Face 镜像](https://huggingface.co/wzz6423/zisla-glider)作为备用。
两个来源都使用相同的 SHA-256 校验。模型源自
[KamilPyc 的上游模型](https://huggingface.co/KamilPyc/gemma-4-E2B-skyfall-coreai)。
启用 Zisla 代理设置时，模型下载会复用该代理。
这些组件采用 Apache License 2.0，许可证全文见 `MacTools-LICENSE.txt`。

Qwen3-VL 2B Metal 推理还链接了固定版本的
[llama.cpp b13801](https://github.com/ggml-org/llama.cpp/releases/tag/b13801)
预编译动态库（`llama-b13801-bin-macos-arm64.tar.gz`，SHA-256
`b528a0c51f007101cc419bc9141da0a6e1149ad2e063e29138359c977c344183`），校验值固定在
`mac/Vendor/GliderCore/config/runtime.lock`，C API 头文件位于
`mac/Helpers/Glider/CGliderLlama/include/`。采用 MIT 许可证，详见本目录的
`LlamaCpp-LICENSE.txt`。可选模型包从[魔搭](https://modelscope.cn/models/wzz6423/zisla-glider)
或 [Hugging Face](https://huggingface.co/wzz6423/zisla-glider)（`resolve/main`）按需下载。

Zed token 用量解码使用 zstd.swift v1.0.2 和 Zstandard：

https://github.com/awxkee/zstd.swift
https://github.com/facebook/zstd

zstd.swift 封装采用 CC0 许可证；Zstandard 采用 BSD 3-Clause 许可证。详见本目录的 `Zstandard-LICENSE.txt`。

Apple 移动设备电量读取器改编自 MacTools，使用以下 commit：

`cfac26ade8e88ee967cf8ed300211d0498079336`

https://github.com/ggbond268/MacTools

Copyright 2026 MacTools contributors. 采用 Apache License 2.0，详见本目录的 `MacTools-LICENSE.txt`。

组合菜单栏图标的几何定义、绘制路径、状态映射、外观选项及蓝牙音频绘制改编自：

https://github.com/lingyired/status-trio

固定 revision：`2b0571a51c70fab0f1176db1eb0c32a8d7f2b4ad`。
原始文件位于 `Sources/StatusTrioCore`，包括
`UI/Icon/StatusIconGeometry.swift`、`UI/Icon/StatusIconRenderer.swift`、
`UI/StatusBarController.swift`、`Models/StatusMappings.swift`、
`Models/RingStrokeStyle.swift`、`Models/BatteryIconOptions.swift`、
`Models/VolumeIconOptions.swift`、`Models/ConnectionIconOptions.swift`、
`Models/StatusSnapshot.swift`、`Models/MenuBarStatus.swift` 和
`Models/BluetoothAudioIconOptions.swift`。

几何定义直接保留上游路径和坐标；新增的绘制计算用于设置电池顶部开口的尺寸。渲染器复用上游电池和音量描边及 SF Symbol 绘制代码。

本地快照重命名了类型，接入 zisla 的电池和系统遥测快照，优先显示低电量模式颜色，将缺失读数视为不可用，并保留电池、Wi-Fi、蓝牙音频替换和底部菜单栏绘制路径。蓝牙设备身份和电量数据来自 zisla 现有的音频输出服务。电池环显示电脑电量；连接时短暂显示白色耳机图标。菜单栏沿用上游的正方形画布、统一绘制变换及 AppKit 可变宽度状态项。顶部区域保留 zisla 的闪电与百分比组合布局，增加环形间距，并将放大的百分比和闪电图形一起居中。
配件电量仍只显示在现有连接通知中。不包含 Dock 渲染、充电动画、网络管理、任意蓝牙设备固定及上游应用界面。构建和绘制这些图标不需要远端依赖。

Copyright 2026 lingyired. 采用 Apache License 2.0，详见本目录的 `MenuBarIcon-LICENSE.txt` 和 `MenuBarIcon-NOTICE.txt`。

屏幕开合角度读取器和合盖纵深效果改编自 Mac Duo，使用以下 commit：

`88cb939b6f286487887b32e7c8f529604d340c6c`

https://github.com/sumimakito/Mac-Duo

Copyright 2026 Makito. 采用 Apache License 2.0，详见本目录的 `MacDuo-LICENSE.txt`。

内置 Emoji 别名目录由 Unicode CLDR 48.2 和 Unicode Emoji 17.0 数据生成：

https://github.com/unicode-org/cldr
https://github.com/unicode-org/cldr-json

Copyright 1991-2026 Unicode, Inc. 采用 Unicode License V3，详见本目录的 `Unicode-CLDR-LICENSE.txt`。

原生录屏工作室参考了 DogSC 中的采集时钟、暂停处理、非破坏性编辑和渲染技术：

https://github.com/laogou717/dogsc

固定 revision：`567fd6ed3bf113227dcf3e815f87ce60f0b69497`。
Copyright (c) 2026 神烦老狗. 采用 MIT 许可证，详见本目录的 `DogSC-LICENSE.txt`。

缩放插值、字幕分组、源时间编辑计划和 AI 编辑工作流也参考了 OpenScreen：

https://github.com/getopenscreen/openscreen

固定 revision：`d8bf2d8138cc2ce2c6542549853260f716cb8fb6`。
相关源文件包括 `src/lib/captioning/annotationsFromCaptions.ts`、
`src/lib/ai-edition/captions/cues.ts` 和 `electron/ai-edition/agent-tools.ts`。
Copyright (c) 2025 Siddharth Vaddem and (c) 2025-2026 OpenScreen contributors.
采用 MIT 许可证，详见本目录的 `OpenScreen-LICENSE.txt`。

zisla 使用自身的项目模型和现有 AI 设置，在 Swift 中实现这些工作流。未内置上游应用、Electron 运行时或远端构建依赖。

Cursor 账户用量、Muse Code 用量和凭据，以及 Chromium Safe Storage 解码改编自 CodexBar：

https://github.com/steipete/CodexBar

固定 revision：`d253dd1137242889804326a89972dfa21cda4722`。
相关源文件为 `CursorAppAuth.swift`、`CursorUsageEventsFetcher.swift`、
`CursorStatusProbe+UsageSummary.swift`、`MuseLocalUsageReader.swift`、
`MuseCredentials.swift`、`muse.ts` provider 插件、`ChromiumSafeStorage.swift` 和
`KeychainAccessPreflight.swift`。
Copyright (c) 2026 Peter Steinberger. 采用 MIT 许可证，详见本目录的 `CodexBar-LICENSE.txt`。

Cursor SQLite 元数据选择遵循 chat-stasher 的 Cursor 数据源实现：

https://github.com/dimpurr/chat-stasher

固定 revision：`9586c5518398d43b34cc73af70b237324d953d39`。
相关源文件为 `docs/sources/cursor.md` 和 `crates/chat-stasher/src/activity.rs`。
采用 Apache License 2.0，详见本目录的 `ChatStasher-LICENSE.txt`。

这些改编保留了原生 macOS 元数据和账户额度读取，并使用 zisla 现有的只读 SQLite、增量 JSONL 读取器、用量仓库和监控器。未内置上游界面、浏览器 cookie 扫描、账单变更、对话导出和运行时。读取 Keychain 前必须通过非交互式访问检查。未引入远端构建依赖。

原生 AI 账户余额凭据和额度解析还使用了 CodexBar 的 revision
`7447bc77c2497323d9c41e40164ce705533493c8`，包括 Claude、Codex、Copilot、Gemini、Kimi、Cursor、Zed 和 Muse 的额度数据源。同样适用 `CodexBar-LICENSE.txt` 中的 MIT 许可证。

额外的账户额度数据结构和端点映射改编自：

https://github.com/Javis603/token-monitor

固定 revision：`59154147a7ba9acd4eddeea5f166444bf12090a0`。
相关源文件为 `src/shared/providers/{antigravity,claude,codex,copilot,grok,kimi,cursor,qoder,trae,zai,zed,workbuddy,opencode,muse}`。
采用 MIT 许可证，详见本目录的 `TokenMonitor-LICENSE.txt`。
zisla 原生实现这些映射，不包含浏览器凭据扫描、上游界面、自动登录或远端构建依赖。
