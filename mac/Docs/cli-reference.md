# `zislactl` integration reference

**English** | [简体中文](cli-reference.zh-CN.md) | [Other languages](../../docs/locales/README.md)

`zislactl` is the shared local status protocol for AI tools, scripts, and CI tasks that integrate with zisla. It writes task state, usage, and notifications as structured data and persists it in SQLite transactions to avoid partially written state. This document defines stable providers, commands, and field constraints.

## Design principles

- State is written locally and never uploads prompts, answer bodies, or credentials.
- Updates for the same task ID are idempotent; readers see complete committed database state.
- Provider names accept compatibility aliases but are persisted using their canonical value.

## Local persistence and JSON boundaries

Tasks, usage, and notices live in `~/Library/Application Support/zisla/ai-state.sqlite`. Writes use SQLite transactions; the current protocol does not write `ai-state.json`. Clearing tasks retains usage history.

`zislactl` accepts the documented command-line options, and `list` prints line-oriented text. Integrations and configuration still use structured JSON, including external tools' JSON/JSONL session inputs and settings JSON encoding/decoding, under their own parsing rules. The CLI itself uses command-line arguments, text output, and SQLite persistence.

## Providers

| Value | Aliases |
| --- | --- |
| `claude` | `claude-code`, `claude-cli`, `claude-desktop` |
| `codex` | `openai-codex`, `codex-cli`, `codex-desktop` |
| `gemini` | `google-gemini`, `gemini-cli`, `gemini-code-assist` |
| `grok` | `grok-cli`, `xai` |
| `gpt` | `openai`, `chatgpt`, `openai-gpt` |
| `copilot` | `github-copilot`, `copilot-cli`, `copilot-chat` |
| `kimi` | `kimi-code`, `kimi-code-cli`, `kimi-vscode` |
| `qwen` | `tongyi`, `qwen-code`, `qwen-code-cli`, `qwen-vscode` |
| `coder` | `qoder`, `qoder-cli`, `qoderwork`, `qoderwork-cn`, `qoderwake`, `qwen-coder` |
| `zcode` | `z-code`, `zcode-cli`, `zcode-desktop`, `glm`, `glm-coding`, `z-ai`, `z.ai` |
| `trae` | `trae-work`, `traework`, `trae-solo`, `trae-cn` |
| `opencode` | `open-code`, `open_code` |
| `pi` | `pi-coding`, `pi-coding-agent`, `pi-cli`, `pi-agent` |
| `harness` | `harnext`, `harnext-cli`, `harness-cli` |
| `doubao` | `豆包` |
| `delta` | `delta-app`, `delta-desktop`, `zed-delta` |
| `orca` | `orca-desktop`, `orca-ide` |
| `workbuddy` | `workbuddy-desktop` |
| `workbuddy-ai` | `workbuddyai`, `workbuddy ai` |

WorkBuddy and WorkBuddy AI are separate products for domestic/international markets, not
older/newer versions of one client. Their canonical providers, stores, icons and deep links
must remain separate. Historical WorkBuddy records using `harness` remain readable; that
provider is not globally renamed or migrated. WorkBuddy activity-notice IDs use an explicit
provider/task boundary (`ai-active-workbuddy:<id>` or `ai-active-workbuddy-ai:<id>`), so a manual
WorkBuddy task whose ID starts with `ai-` cannot be mistaken for WorkBuddy AI.

AI monitoring shows running Rakazo Desktop bots. Zisla reads saved token metadata from the native PostgreSQL stack at `~/Library/Application Support/Rakazo/stack` even when the desktop app is closed. Usage is attributed to `pi`, includes cache reads and writes, and ignores cost estimates when reading measured token counts. Grok Build: reads `turn_completed` usage from `~/.grok/sessions/**/updates.jsonl` as per-turn counts, while older cumulative reports remain supported. Both preserve original dates and models and deduplicate repeated scans and restarts.

### Delta, Orca, WorkBuddy and WorkBuddy AI automatic detection

- Delta: reads indexed streaming-thread metadata from `Library/Application Support/Delta/user_*/data.sqlite`
  (and the legacy root database). Archived, idle and stale threads are excluded. Numeric usage comes
  from Delta's `app_model_usage_daily` ledger, including cache reads and writes. A release without
  this ledger reports no automatic usage; it does not guess counts from conversation content.
- Orca: reads local `agent-hooks/last-status.json` snapshots and current structured-chat turn state
  from `agent-session-journal.db`, including profile directories and v1/v2/v3 turn records.
  Highest revisions and original turn ordering are respected. Completed, expired, remote and
  identity-only sessions are excluded. Authoritative transcript paths and pinned Claude/Codex
  account homes also contribute token usage. Those samples retain the underlying CLI provider and
  event identity, so the regular CLI detector cannot count them again. Orca's machine-wide usage
  caches are deliberately not imported as additional usage.
- WorkBuddy: reads its own `~/.workbuddy/workbuddy.db` with provider `workbuddy`, the
  WorkBuddy icon and `workbuddy://chat/<id>` links. It does not inspect WorkBuddy AI's store.
- WorkBuddy AI: reads session status, titles, model and timestamps from
  `~/.workbuddy-ai/workbuddy.db`, independently of WorkBuddy's `~/.workbuddy/workbuddy.db`.
  Finished, deleted and stale sessions are excluded; the fresher of `updated_at` and
  `last_activity_at` keeps long-running sessions visible. Tasks use the `workbuddy-ai` provider,
  the WorkBuddy AI icon and `workbuddy-ai://chat/<id>` links. This integration detects sessions
  only: `session_usage.used` is context occupancy and credits are not USD/token usage, so neither
  is imported as billed tokens. Manual numeric usage can be reported with `zislactl usage`.
- All integrations are read-only and best effort; missing or incompatible stores return no data.
  Neither queries replicated Delta thread bodies or Orca journal message bodies. Use `zislactl usage`
  for tools or versions that do not expose recorded numeric usage.

## Option syntax

- Write an option as `--key value` or `--key=value`. Each option may appear only once per command; a repeated option is a usage error (exit code 64).
- A value may start with `--`, as in `--detail --verbose`. The exception is a flag of the same command (`--failed` for `finish`, `--queued` for `update`): it is never taken as a value, so an empty unquoted variable in `--detail $DETAIL --failed` still marks the task failed. Pass such a literal value as `--detail=--failed`.
- `--failed` and `--queued` are flags. Alone they mean true; `--failed=false` or `--failed false` (and the same for `--queued`) turn them off. Any other value is a usage error.

## `update`

Creates or replaces a task with the same `id`.

```text
zislactl update --id <id> --provider <provider> --title <title>
  [--progress <0-100>] [--detail <text>] [--pid <process PID>]
  [--status <running|queued|blocked|error>] [--queued]
```

- If `--progress` is omitted, the UI shows indeterminate progress.
- `--pid` is optional and should be supplied only when the caller can identify the task's process.
- `--status` explicitly reports running, queued, waiting for user action, or an error while running.
- `--queued` is an alias for `--status queued`; without an explicit status, the task is running. An explicit `--status` takes precedence over `--queued`.

## `finish`

```text
zislactl finish --id <id> [--failed] [--detail <text>]
```

Successful tasks are set to 100%; failed tasks keep their last progress.

## `remove`

```text
zislactl remove --id <id>
```

Exits with code 65 when the task does not exist.

## `clear`

```text
zislactl clear
```

Clears tasks while preserving usage history and notifications.

## `list`

```text
zislactl list
```

Prints the current task state, provider, title, and percentage one line at a time.

## `usage`

```text
zislactl usage --provider <provider>
  --input-tokens <n> --output-tokens <n>
  [--cost <USD>] [--model <model>] [--timestamp <Unix seconds>]
```

Usage feeds the 12-hour chart and 7x24 heatmap.

## `notify`

```text
zislactl notify --title <title>
  [--detail <text>]
  [--kind <info|success|warning|error>]
  [--side <left|right>]
```

The new notification appears from the selected side and pauses auto-dismiss while hovered.

## `message`

Sends one message notification to both sides of the island: the left side shows the app logo and sender, while the right side scrolls the body.

```text
zislactl message --app <app> --sender <sender> --content <content>
  [--app-bundle-id <bundle id>]
```

Example:

```bash
zislactl message \
  --app "Messages" \
  --sender "Alice" \
  --content "Meet in the conference room at 7 PM" \
  --app-bundle-id com.apple.MobileSMS
```

- `--app`, `--sender`, and `--content` are required; `--app-bundle-id` is optional and helps resolve the installed app icon.
- Line breaks and excess whitespace are collapsed, and the body is truncated to about 48 characters with an ellipsis.
- One SQLite transaction persists both `IslandNotice` entries without changing existing `notify` behavior.

## `card-update` / `card-list` / `card-remove`

Status cards pushed via zislactl appear directly on the island’s Home tab, with an optional quick action.

```text
zislactl card-update --id <id> --title <title> --value <value>
  [--status <text>] [--ttl <1-604800 seconds>]
  [--open-https <URL> | --copy-ssh-target <[user@]host> |
   --copy-ssh-command <[user@]host> | --stop-tcp-port <1-65535>]
zislactl card-list
zislactl card-remove --id <id>
```

Updates replace all fields for the same ID. The ID starts with an ASCII letter or digit and can also contain `.`, `_`, or `-`, up to 64 bytes. Titles and values are single-line text up to 256 bytes each. The optional status is up to 128 bytes. Up to 32 active cards are supported. `--ttl` sets the lifetime from the update in whole seconds. Omit it to keep the card until removal. `card-list` prints one JSON object per active card with `expiresAt` in Unix seconds when present. `card-remove` returns 65 for an unknown ID.

Each card supports one optional action. Clicking its button can open an HTTPS link in the default browser or copy `[user@]host` or `ssh [user@]host` to the clipboard. A TCP action shows the process and asks for confirmation. Zisla sends `SIGTERM` only if it can verify a single current listener owned by your account and the process identity still matches. Run `zislactl` on the Mac running Zisla.

Example for a pending GitHub PR check. Replace OWNER and REPO with the repository owner and name.

```bash
zislactl card-update --id github-pr-53 --title "GitHub PR #53" \
  --value "2/3" --status "Checks pending" --ttl 600 \
  --open-https https://github.com/OWNER/REPO/pull/53/checks
```

## `live-activity` (Local Live Activity SDK)

Live activities use versioned JSON schema `schemaVersion: 1` (max 16 KiB per request, max 32 active records) and render on the island's Home tab, with optional collapsed floating-island display (`--show-in-collapsed`).

```text
zislactl live-activity push|update --id <id> --source <source> --title <title> --value <value>
  [--subtitle <text>] [--symbol <SF Symbol>] [--progress <0-1>]
  [--tone <neutral|info|success|warning|error>] [--ttl <1-604800>]
  [--priority <-1000..1000>] [--show-in-collapsed] [--action-url <URL>]
zislactl live-activity remove --id <id>
zislactl live-activity list
```

- `zislactl` is bundled at `Contents/Helpers/zislactl` inside the app bundle. It connects first to `~/Library/Application Support/zisla/live-activity.sock` (`0600`, symlink-protected) and falls back cleanly to SQLite when Zisla is not running. Calling `zisla-debug.app/Contents/Helpers/zislactl` targets `~/Library/Application Support/zisla-debug/` automatically; set `ZISLA_DEBUG=1` when using a standalone binary against the debug build.
- `push` creates or replaces the activity; `update` replaces an existing ID (exit code `65` when missing); `remove` deletes an existing ID (exit code `65` when missing); `list` prints JSON Lines ordered by priority and recency.
- `actionURL` allows only `https`, `http`, or allowlisted `zisla://` routes (`home`, `dashboard`, `settings`, `plugins`, `module`, `open`) without userinfo, backslashes, whitespace, traversal, or control characters.
- The **Live Activity** official built-in plugin (`dev.zisla.live-activity`, `Developer` category) is **off by default** and must be enabled in Settings → Plugins before the socket or HTTP server starts. An optional loopback-only (`127.0.0.1`) HTTP JSON API is also **off by default** and can be toggled in Settings → Plugins → Live Activity. All routes (`GET /v1/live-activities`, `POST /v1/live-activities`, `PUT /v1/live-activities/<id>`, `DELETE /v1/live-activities/<id>`) require `Authorization: Bearer <token>` matching the rotatable `0600` token at `~/Library/Application Support/zisla/live-activity.token` using constant-time comparison, enforce loopback `Host` headers, cap payloads at 16 KiB (rejecting chunked/oversized requests with `413`), and apply concurrency/rate limits.

## `response-poll` / `response-wait` / `response-clear`

Optional “Inline AI Approval and Quick Reply” (Settings → AI) is off by default. When enabled, waiting (`blocked`) AI task rows show Allow, Deny, and quick-reply controls that queue structured responses locally for `zislactl` hooks without reading prompts or answer bodies.

```text
zislactl response-poll [--id <id>] [--provider <provider>] [--since <Unix seconds>] [--consume]
zislactl response-wait (--id <id> | --provider <provider>) [--timeout <1-3600>] [--since <Unix seconds>]
zislactl response-clear [--id <id>] [--provider <provider>]
```

Responses are stored in SQLite (`task_responses`, capped at the newest 256 rows) and printed as JSON Lines with `createdAt` in Unix seconds, `decision` in `allow|deny|reply`, and optional `message` up to 4096 bytes. `--consume` removes returned rows atomically; `response-wait` polls until a response matches by `--id`, `--provider`, or both and exits with `75` on timeout.

```bash
zislactl update --id build-42 --provider gemini --title "Deploy" --status blocked
zislactl response-wait --id build-42 --timeout 120
zislactl response-wait --provider cursor --timeout 120
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Success |
| `64` | Invalid argument or subcommand |
| `65` | Data error, missing task, or corrupted database |
| `70` | Filesystem or other runtime error |
| `75` | Timeout waiting for an inline task response |
