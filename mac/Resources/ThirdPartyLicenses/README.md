# Third-Party Notices

**English** | [简体中文](README.zh-CN.md)

Glider includes Swift inference, planning and model-download source from the [upstream computer-use project](https://github.com/PycKamil/skyfall/tree/6b0f18736158554b985393be26b8305365fb3d2c)
at v0.4.1 (commit 6b0f18736158554b985393be26b8305365fb3d2c) under `mac/Vendor/GliderCore`.
The helper uses Zisla window snapshots and omits the upstream personal speech dictionary.
Copyright (c) 2026 Kamil Pyć. See `GliderCore-LICENSE.txt` (MIT).

LipSense vendors a trimmed Swift subset of
[LipflowKit](https://github.com/amywork777/lipflow/tree/748ff059067b7f9c4bc3d851d09f4aabaa49d11b)
under `mac/Vendor/LipflowKit` (MIT, see `LipflowKit-LICENSE.txt`) and the C API
headers from [ONNX Runtime 1.23.2](https://github.com/microsoft/onnxruntime/releases/tag/v1.23.2)
under `mac/Sources/CLipReadingORT` (MIT, see `ONNXRuntime-LICENSE.txt`).
The optional English lip-reading weights and vocabulary are mirrored from
[eschmechel/auto-avsr-lrs3-vsr-int8-onnx](https://huggingface.co/eschmechel/auto-avsr-lrs3-vsr-int8-onnx)
for non-commercial research only (see the upstream model card). Both pinned sources,
[ModelScope](https://modelscope.cn/models/wzz6423/zisla-lip-reading/files) (`553c48d28dde5980c9dc16f18d8561296fded12c`)
and [Hugging Face](https://huggingface.co/wzz6423/zisla-lip-reading/tree/0b232a7d002c95214bd40d1b684176e6edb425da),
use the same SHA-256 checks. The runtime comes from the official ONNX Runtime release or its GitHub asset API (`1.32.0` on Apple silicon, ABI-compatible with the vendored `ORT_API_VERSION` 23 headers; `1.23.2` on Intel).
The optional Mandarin model graph, cnvsrc2025.onnx, was generated from the CNVSRC 2025 VSR baseline using mac/Scripts/generate-lipsense-graph.py. The graph contains no model weights. LipSense downloads weights from Hugging Face revision b16f238d0df860da7e3b9834f959780b1d388f44 or ModelScope revision 89d927c6453bde23e1ec5f56b90b05adbd95d2f2. The weight SHA-256 is 577cd9558eea111683a406bc25d69c7161cdb79534c2273fc0d0f044c356231c. The Chinese vocabulary comes from the CNVSRC 2025 baseline at commit e5c4454016ba4eef9e586e77dd58e8981bb5c3e1 and uses SHA-256 635e12ebb5f7dcd60637a4f3c329cd543f1e0e34aa4a6d62ba87185c3666aae0.
Sources: [Hugging Face](https://huggingface.co/ReflectionL/CNVSRC2025Baseline/tree/b16f238d0df860da7e3b9834f959780b1d388f44), [ModelScope](https://modelscope.cn/models/PaintedVeil/CNVSRC2025Baseline), [CNVSRC 2025 VSR baseline](https://github.com/liu12366262626/CNVSRC2025/tree/e5c4454016ba4eef9e586e77dd58e8981bb5c3e1/VSR).
The upstream VSR license restricts the code to non-commercial research and benchmarking. The Mandarin model is for non-commercial research only. Zisla does not include or redistribute its weights.

Google's [LiteRT-LM](https://github.com/google-ai-edge/LiteRT-LM) and
[LiteRT](https://github.com/google-ai-edge/LiteRT) Apple Core AI dispatch library
use the versions in that revision's `config/runtime.lock`. The optional
[Gemma 4 E2B model](https://modelscope.cn/models/wzz6423/zisla-glider) is downloaded from ModelScope first,
with the pinned [Hugging Face mirror](https://huggingface.co/wzz6423/zisla-glider) as a fallback.
Both sources are checked against the same SHA-256. The model originates from
[KamilPyc's upstream Gemma 4 E2B model](https://huggingface.co/KamilPyc/gemma-4-E2B-skyfall-coreai).
The download uses the proxy configured in Zisla when that option is enabled.
These components use Apache License 2.0. See `MacTools-LICENSE.txt` for the license text.

For Qwen3-VL 2B Metal inference, Glider also links against prebuilt
[llama.cpp b13801](https://github.com/ggml-org/llama.cpp/releases/tag/b13801)
libraries (`llama-b13801-bin-macos-arm64.tar.gz`, SHA-256
`b528a0c51f007101cc419bc9141da0a6e1149ad2e063e29138359c977c344183`), pinned in
`mac/Vendor/GliderCore/config/runtime.lock`. Its C API headers are vendored under
`mac/Helpers/Glider/CGliderLlama/include/`. Licensed under the MIT License; see
`LlamaCpp-LICENSE.txt` in this directory. The optional model pack is downloaded from
[ModelScope](https://modelscope.cn/models/wzz6423/zisla-glider) or
[Hugging Face](https://huggingface.co/wzz6423/zisla-glider) (`resolve/main`).

Zed token usage decoding uses zstd.swift v1.0.2 and Zstandard:

https://github.com/awxkee/zstd.swift
https://github.com/facebook/zstd

The zstd.swift wrapper is CC0; Zstandard is licensed under the BSD 3-Clause
License. See `Zstandard-LICENSE.txt` in this directory.

The Apple mobile-device battery reader is adapted from MacTools at commit
`cfac26ade8e88ee967cf8ed300211d0498079336`:

https://github.com/ggbond268/MacTools

Copyright 2026 MacTools contributors. Licensed under the Apache License 2.0.
See `MacTools-LICENSE.txt` in this directory.

The combined menu bar icon geometry, drawing paths, status mappings, and
appearance options and Bluetooth audio drawing are adapted from:

https://github.com/lingyired/status-trio

Pinned revision: `2b0571a51c70fab0f1176db1eb0c32a8d7f2b4ad`.
The original files are `UI/Icon/StatusIconGeometry.swift`,
`UI/Icon/StatusIconRenderer.swift`, `UI/StatusBarController.swift`,
`Models/StatusMappings.swift`,
`Models/RingStrokeStyle.swift`, `Models/BatteryIconOptions.swift`,
`Models/VolumeIconOptions.swift`, `Models/ConnectionIconOptions.swift`,
`Models/StatusSnapshot.swift`, `Models/MenuBarStatus.swift`, and
`Models/BluetoothAudioIconOptions.swift` under
`Sources/StatusTrioCore`.

The geometry directly retains the upstream path definitions and coordinates;
its added drawing calculation sizes the battery-header gap. The renderer
reuses the upstream battery and volume strokes and SF Symbol drawing code.

The local snapshot renames types, connects Zisla's battery and telemetry
snapshots, gives Low Power Mode color precedence, treats missing readings as
unavailable, and retains the battery, Wi-Fi, Bluetooth audio replacement,
and bottom-level menu bar paths. Bluetooth device identity and battery data
come from Zisla's existing audio-output service. The battery ring reports the
computer; the white headphone symbol appears briefly on connection. The menu
bar uses the upstream square canvas, uniform drawing transform, and
AppKit variable-length status item sizing. The local header retains Zisla's
combined lightning and percentage layout with additional ring spacing and
centers the enlarged percentage together with its lightning glyph.
Accessory battery levels remain limited to the existing connection notice. Dock rendering, charging animations, network management,
arbitrary Bluetooth-device pinning, and the upstream application's UI are
not included. No remote dependency is needed to build or render these icons.

Copyright 2026 lingyired. Licensed under the Apache License 2.0. See
`MenuBarIcon-LICENSE.txt` and `MenuBarIcon-NOTICE.txt` in this directory.

The lid angle reader and the lid-close depth effect are adapted from Mac Duo at
commit `88cb939b6f286487887b32e7c8f529604d340c6c`:

https://github.com/sumimakito/Mac-Duo

Copyright 2026 Makito. Licensed under the Apache License 2.0. See
`MacDuo-LICENSE.txt` in this directory.

The bundled Emoji alias catalog is generated from Unicode CLDR 48.2 and
Unicode Emoji 17.0 data:

https://github.com/unicode-org/cldr
https://github.com/unicode-org/cldr-json

Copyright 1991-2026 Unicode, Inc. Licensed under Unicode License V3. See
`Unicode-CLDR-LICENSE.txt` in this directory.

The native recording studio draws on the capture clock, pause handling,
non-destructive editing, and rendering techniques in DogSC:

https://github.com/laogou717/dogsc

Pinned revision: `567fd6ed3bf113227dcf3e815f87ce60f0b69497`.
Copyright (c) 2026 神烦老狗. Licensed under the MIT License. See
`DogSC-LICENSE.txt` in this directory.

The zoom interpolation, caption grouping, source-time edit plans, and AI
editing workflow also draw on OpenScreen:

https://github.com/getopenscreen/openscreen

Pinned revision: `d8bf2d8138cc2ce2c6542549853260f716cb8fb6`.
Relevant sources include `src/lib/captioning/annotationsFromCaptions.ts`,
`src/lib/ai-edition/captions/cues.ts`, and
`electron/ai-edition/agent-tools.ts`.
Copyright (c) 2025 Siddharth Vaddem and (c) 2025-2026 OpenScreen contributors.
Licensed under the MIT License. See `OpenScreen-LICENSE.txt` in this directory.

Zisla implements these workflows in Swift using its own project model and
existing AI settings. No upstream application, Electron runtime, or remote
build dependency is bundled.

Cursor account usage, Muse Code usage and credentials,
and Chromium Safe Storage decoding are adapted from CodexBar:

https://github.com/steipete/CodexBar

Pinned revision: `d253dd1137242889804326a89972dfa21cda4722`.
Relevant sources are `CursorAppAuth.swift`, `CursorUsageEventsFetcher.swift`,
`CursorStatusProbe+UsageSummary.swift`,
`MuseLocalUsageReader.swift`, `MuseCredentials.swift`, the `muse.ts` provider
plugin, `ChromiumSafeStorage.swift`, and `KeychainAccessPreflight.swift`.
Copyright (c) 2026 Peter Steinberger. Licensed under the MIT License.
See `CodexBar-LICENSE.txt` in this directory.

Cursor SQLite metadata selection follows chat-stasher's Cursor source:

https://github.com/dimpurr/chat-stasher

Pinned revision: `9586c5518398d43b34cc73af70b237324d953d39`.
Relevant sources are `docs/sources/cursor.md` and
`crates/chat-stasher/src/activity.rs`. Licensed under the Apache License 2.0.
See `ChatStasher-LICENSE.txt` in this directory.

These adaptations retain native macOS metadata and account quota reading.
They use Zisla's existing read-only SQLite, incremental JSONL reader, usage
repository, and monitor. Upstream UI, browser cookie scanning, billing
changes, conversation export, and runtimes are not bundled. Keychain reads
require a successful noninteractive access check. No remote build dependency
is introduced.

Native AI account balance credentials and quota parsing also use CodexBar at
revision `7447bc77c2497323d9c41e40164ce705533493c8`, including its Claude, Codex,
Copilot, Gemini, Kimi, Cursor, Zed, and Muse quota sources. The same MIT license
in `CodexBar-LICENSE.txt` applies.

Additional account quota schemas and endpoint mappings are adapted from:

https://github.com/Javis603/token-monitor

Pinned revision: `59154147a7ba9acd4eddeea5f166444bf12090a0`.
Relevant sources are `src/shared/providers/{antigravity,claude,codex,copilot,grok,kimi,cursor,qoder,trae,zai,zed,workbuddy,opencode,muse}`.
Licensed under the MIT License. See `TokenMonitor-LICENSE.txt` in this directory.
Zisla implements these mappings natively; browser credential scanning,
upstream UI, automatic login, and remote build dependencies are not included.
