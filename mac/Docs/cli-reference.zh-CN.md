# `zislactl` 接入设计与协议

[English](cli-reference.md) | **简体中文** | [其他语言](../../docs/locales/README.md)

`zislactl` 是本地 AI 工具、脚本和 CI 任务接入 zisla 的统一状态协议。设计目标是让任务状态、用量和通知都通过结构化数据写入，并以 SQLite 事务避免半写入状态；本文件定义稳定的 Provider、命令和字段约束。

## 设计原则

- 状态写入只发生在本机，不上传提示词、回答正文或凭据。
- 同一任务 ID 的更新保持幂等，读取方看到完整提交的数据库状态。
- Provider 名称允许兼容别名，但持久化时使用规范值。

## 本地持久化与 JSON 边界

任务、用量与通知保存在 `~/Library/Application Support/zisla/ai-state.sqlite`。写入使用 SQLite 事务，当前协议不写入 `ai-state.json`。清空任务不删除用量历史。

`zislactl` 接受上述命令行参数，`list` 输出逐行文本。集成和配置仍使用真实的结构化 JSON，例如外部工具的 JSON/JSONL 会话输入与设置的 JSON 编解码；这些数据按各自的解析规则处理。CLI 本身使用命令行参数输入和文本输出，持久化使用 SQLite。

## Provider

| 值 | 别名 |
| --- | --- |
| `claude` | `claude-code`、`claude-cli`、`claude-desktop` |
| `codex` | `openai-codex`、`codex-cli`、`codex-desktop` |
| `gemini` | `google-gemini`、`gemini-cli`、`gemini-code-assist` |
| `grok` | `grok-cli`、`xai` |
| `gpt` | `openai`、`chatgpt`、`openai-gpt` |
| `copilot` | `github-copilot`、`copilot-cli`、`copilot-chat` |
| `kimi` | `kimi-code`、`kimi-code-cli`、`kimi-vscode` |
| `qwen` | `tongyi`、`qwen-code`、`qwen-code-cli`、`qwen-vscode` |
| `coder` | `qoder`、`qoder-cli`、`qoderwork`、`qoderwork-cn`、`qoderwake`、`qwen-coder` |
| `zcode` | `z-code`、`zcode-cli`、`zcode-desktop`、`glm`、`glm-coding`、`z-ai`、`z.ai` |
| `trae` | `trae-work`、`traework`、`trae-solo`、`trae-cn` |
| `opencode` | `open-code`、`open_code` |
| `pi` | `pi-coding`、`pi-coding-agent`、`pi-cli`、`pi-agent` |
| `harness` | `harnext`、`harnext-cli`、`harness-cli` |
| `doubao` | `豆包` |
| `delta` | `delta-app`、`delta-desktop`、`zed-delta` |
| `orca` | `orca-desktop`、`orca-ide` |
| `workbuddy` | `workbuddy-desktop` |
| `workbuddy-ai` | `workbuddyai`、`workbuddy ai` |

WorkBuddy 与 WorkBuddy AI 是面向国内/国外市场的两个独立产品，不是旧版与新版关系。
两者的规范 provider、存储目录、图标和深链接必须独立。历史 WorkBuddy 记录中使用的
`harness` 仍可读取，不整体重命名或迁移该 provider。两者活动通知使用明确的 provider/任务边界
（`ai-active-workbuddy:<id>` 与 `ai-active-workbuddy-ai:<id>`），避免 ID 以 `ai-` 开头的
手动 WorkBuddy 任务被误判为 WorkBuddy AI。

AI 监控显示运行中的 Rakazo 桌面版机器人。即使桌面应用已关闭，Zisla 也会从 `~/Library/Application Support/Rakazo/stack` 下的原生 PostgreSQL 数据库读取已保存的 token 元数据。用量归入 `pi`，包含缓存读写，实测 token 计数不受费用估算状态影响。Grok Build：从 `~/.grok/sessions/**/updates.jsonl` 读取 `turn_completed` 的逐轮计数，并保留旧累计报告支持。两者保留原日期和模型，重复扫描与重启不重复计数。

### Delta、Orca、WorkBuddy 与 WorkBuddy AI 自动检测

- Delta：只读 `Library/Application Support/Delta/user_*/data.sqlite` 及旧版根数据库中的
  streaming 会话索引；忽略归档、空闲及过期会话。用量读取 `app_model_usage_daily` 数字账本，
  包含缓存读写 token。没有该账本的版本不会自动生成用量，也不会从会话正文猜测计数。
- Orca：读取本地 `agent-hooks/last-status.json` 和 `agent-session-journal.db` 的当前结构化
  会话状态，支持 profile 目录及 v1/v2/v3 turn 记录，按最高 revision 和 turn 的创建顺序还原。
  忽略结束、租约过期、远程及纯身份记录。由工具确认的 transcript
  路径以及绑定的 Claude/Codex 账号目录提供用量，保留底层 CLI provider 和事件 ID，避免与
  普通 CLI 检测器重复计数。不把 Orca 的全机器用量缓存再次作为额外用量导入。
- WorkBuddy：只读自己的 `~/.workbuddy/workbuddy.db`，使用 `workbuddy` provider、
  WorkBuddy 图标和 `workbuddy://chat/<id>` 跳转，不读取 WorkBuddy AI 的数据目录。
- WorkBuddy AI：读取 `~/.workbuddy-ai/workbuddy.db` 中的会话状态、标题、模型与时间戳，
  与 WorkBuddy 的 `~/.workbuddy/workbuddy.db` 独立。忽略结束、删除和过期会话，取 `updated_at` 与
  `last_activity_at` 中较新时间以保留长任务。使用 `workbuddy-ai` provider、WorkBuddy AI 图标
  和 `workbuddy-ai://chat/<id>` 跳转。本集成仅检测会话；`session_usage.used` 是上下文占用，
  credits 也不是美元或 token，因此不作为计费用量导入。数字用量可用 `zislactl usage` 上报。
- 这些集成都只读、尽力兼容，缺失或不兼容的数据源不产生记录。不查询 Delta 复制树正文或
  Orca journal 的消息正文。没有数字用量接口的工具版本可通过 `zislactl usage` 上报。

## 参数写法

- 参数可写成 `--key value` 或 `--key=value`。同一命令里每个参数只能出现一次，重复会按用法错误处理（退出码 64）。
- 值可以以 `--` 开头，例如 `--detail --verbose`。例外是同一命令的开关（`finish` 的 `--failed`、`update` 的 `--queued`）：它们不会被当作值，所以 `--detail $DETAIL --failed` 里的变量为空且没加引号时，任务仍记为失败。确实要传这类字面值时写成 `--detail=--failed`。
- `--failed` 和 `--queued` 是开关。单独出现表示开启；`--failed=false` 或 `--failed false`（`--queued` 同理）表示关闭；其他值按用法错误处理。

## `update`

新增或覆盖同一 `id` 的任务。

```text
zislactl update --id <id> --provider <provider> --title <标题>
  [--progress <0-100>] [--detail <文本>] [--pid <进程 PID>]
  [--status <running|queued|blocked|error>] [--queued]
```

- `--progress` 缺省时显示不确定进度。
- `--pid` 可选；仅在调用方能确认任务所属进程时传入。
- `--status` 可显式上报运行、排队、等待用户操作或运行中错误。
- `--queued` 是 `--status queued` 的兼容写法；未指定状态时为运行中。同时传了 `--status` 时以 `--status` 为准。

## `finish`

```text
zislactl finish --id <id> [--failed] [--detail <文本>]
```

成功任务自动设为 100%；失败任务保留最后进度。

## `remove`

```text
zislactl remove --id <id>
```

任务不存在时退出码为 65。

## `clear`

```text
zislactl clear
```

仅清空任务，保留用量历史和通知。

## `list`

```text
zislactl list
```

按行输出当前任务状态、provider、标题和百分比。

## `usage`

```text
zislactl usage --provider <provider>
  --input-tokens <n> --output-tokens <n>
  [--cost <美元>] [--model <模型>] [--timestamp <Unix 秒>]
```

用量用于 12 小时曲线和 7x24 热力图。

## `notify`

```text
zislactl notify --title <标题>
  [--detail <文本>]
  [--kind <info|success|warning|error>]
  [--side <left|right>]
```

新通知会从指定一侧弹出，悬停时暂停自动关闭。

## `message`

向灵动岛两侧同时推送一条消息通知：左侧显示应用 Logo 与发件人，右侧滚动展示正文。

```text
zislactl message --app <应用名> --sender <发件人> --content <正文>
  [--app-bundle-id <bundle id>]
```

示例：

```text
zislactl message \
  --app "Messages" \
  --sender "Alice" \
  --content "今晚 7 点会议室见" \
  --app-bundle-id com.apple.MobileSMS
```

- `--app`、`--sender`、`--content` 必填；`--app-bundle-id` 可选，用于解析已安装 App 图标。
- 正文会折叠换行与多余空白，并截断到约 48 个字符后加省略号。
- 一次 SQLite 事务会同时提交左右两条 `IslandNotice`，不影响既有 `notify` 行为。

## `card-update` / `card-list` / `card-remove`

通过 zislactl 推送的状态卡片会直接显示在灵动岛的「首页」，并可附带快捷操作。

```text
zislactl card-update --id <id> --title <title> --value <value>
  [--status <text>] [--ttl <1-604800 seconds>]
  [--open-https <URL> | --copy-ssh-target <[user@]host> |
   --copy-ssh-command <[user@]host> | --stop-tcp-port <1-65535>]
zislactl card-list
zislactl card-remove --id <id>
```

同一 ID 的更新会替换所有字段。ID 以 ASCII 字母或数字开头，可以包含 `.`、`_`、`-`，最多 64 字节。标题和值是单行文本，各最多 256 字节。可选状态最多 128 字节。最多保存 32 张有效卡片。`--ttl` 用整数秒指定从本次更新起的有效期。省略时，卡片持续显示至移除。`card-list` 为每张有效卡片输出一行 JSON，有到期时间时，`expiresAt` 使用 Unix 秒。找不到 ID 时，`card-remove` 返回 65。

每张卡片可以附带一个操作。点击按钮可以在默认浏览器打开 HTTPS 链接，或将 `[user@]host` 或 `ssh [user@]host` 复制到剪贴板。TCP 操作会显示进程并要求确认。Zisla 只有在确认当前只有一个监听进程、它属于当前用户且进程身份一致时，才发送 `SIGTERM`。请在运行 Zisla 的 Mac 上使用 `zislactl`。

以下示例展示等待检查的 GitHub PR。请将 OWNER 和 REPO 替换为仓库的所有者和名称。

```bash
zislactl card-update --id github-pr-53 --title "GitHub PR #53" \
  --value "2/3" --status "Checks pending" --ttl 600 \
  --open-https https://github.com/OWNER/REPO/pull/53/checks
```

## `live-activity`（本机实时活动 SDK）

实时活动使用版本化 JSON 协议 `schemaVersion: 1`（单次请求上限 16 KiB，最多保存 32 条有效活动），会显示在灵动岛「首页」，并可通过 `--show-in-collapsed` 可选投影到收起态浮岛。

```text
zislactl live-activity push|update --id <id> --source <source> --title <title> --value <value>
  [--subtitle <text>] [--symbol <SF Symbol>] [--progress <0-1>]
  [--tone <neutral|info|success|warning|error>] [--ttl <1-604800>]
  [--priority <-1000..1000>] [--show-in-collapsed] [--action-url <URL>]
zislactl live-activity remove --id <id>
zislactl live-activity list
```

- `zislactl` 已随应用内置于 `Contents/Helpers/zislactl`。它优先通过 `~/Library/Application Support/zisla/live-activity.sock`（`0600` 权限、拒绝符号链接）投递，应用未运行时自动回退到本地 SQLite 数据库。调用调试版 `zisla-debug.app/Contents/Helpers/zislactl` 会自动指向 `~/Library/Application Support/zisla-debug/`；使用独立二进制连接调试版时请设置 `ZISLA_DEBUG=1`。
- `push` 创建或替换活动；`update` 仅更新已有 ID（不存在时返回退出码 `65`）；`remove` 删除已有 ID（不存在时返回 `65`）；`list` 按优先级和时间倒序输出 JSON Lines。
- `actionURL` 仅允许 `https`、`http` 或白名单 `zisla://` 路由（`home`、`dashboard`、`settings`、`plugins`、`module`、`open`），拒绝凭据、反斜杠、空白、路径穿越及控制字符。
- 官方内置插件「实时活动」（`dev.zisla.live-activity`，`开发` 分类）**默认关闭**，需在「设置 → 插件」启用后才会启动本地套接字与 HTTP 服务。可选的本机回环（`127.0.0.1`）HTTP JSON API 同样**默认关闭**，可在「设置 → 插件 → 实时活动」按需开启。全部接口（`GET /v1/live-activities`、`POST /v1/live-activities`、`PUT /v1/live-activities/<id>`、`DELETE /v1/live-activities/<id>`）均要求 `Authorization: Bearer <token>` 并使用常量时间比对 `0600` 权限的可轮换令牌（`~/Library/Application Support/zisla/live-activity.token`），校验回环 `Host` 头，限制请求体不超过 16 KiB（分块/超限返回 `413`），并施加并发与频率限制。

## `response-poll` / `response-wait` / `response-clear`

可选的「AI 岛内审批与快捷回复」（设置 → AI）默认关闭。开启后，等待中（`blocked`）的 AI 任务行会显示允许、拒绝与快捷回复控件，通过本机 `zislactl` hook 队列回传结构化响应，不读取提示词或回答正文。

```text
zislactl response-poll [--id <id>] [--provider <provider>] [--since <Unix seconds>] [--consume]
zislactl response-wait (--id <id> | --provider <provider>) [--timeout <1-3600>] [--since <Unix seconds>]
zislactl response-clear [--id <id>] [--provider <provider>]
```

响应写入 SQLite 的 `task_responses` 表（最多保留最新 256 条），并以 JSON Lines 输出：`createdAt` 使用 Unix 秒，`decision` 为 `allow|deny|reply`，可选 `message` 最多 4096 字节。`--consume` 会在事务内原子读取并删除；`response-wait` 可按 `--id`、`--provider` 或两者组合持续等待匹配响应，超时返回退出码 `75`。

```bash
zislactl update --id build-42 --provider gemini --title "Deploy" --status blocked
zislactl response-wait --id build-42 --timeout 120
zislactl response-wait --provider cursor --timeout 120
```

## 退出码

| 退出码 | 含义 |
| --- | --- |
| `0` | 成功 |
| `64` | 参数或子命令错误 |
| `65` | 数据错误、任务不存在或数据库损坏 |
| `70` | 文件系统等运行时错误 |
| `75` | 等待岛内任务响应超时 |
