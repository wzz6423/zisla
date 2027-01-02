# `zislactl` 연동 참조

**한국어** | [English](../../../../../mac/Docs/cli-reference.md) | [简体中文](../../../../../mac/Docs/cli-reference.zh-CN.md) | [다른 언어](../../../README.md)

`zislactl`은 AI 도구, 스크립트와 CI 작업이 zisla와 연결하는 공통 로컬 상태 프로토콜입니다. 작업 상태, 사용량과 알림을 구조화 데이터로 쓰고 SQLite 트랜잭션에 저장해 부분적으로 기록된 상태를 방지합니다. 이 문서는 안정된 제공자, 명령과 필드 제약을 정의합니다.

## 설계 원칙

- 상태는 로컬에 기록하며 프롬프트, 답변 본문과 인증 정보를 업로드하지 않습니다.
- 같은 작업 ID의 업데이트는 멱등합니다. 읽는 쪽에는 완전히 커밋된 데이터베이스 상태가 보입니다.
- 제공자 이름은 호환 별칭을 허용하지만 정식 값으로 저장합니다.

## 저장과 JSON 경계

작업, 사용량과 알림은 `~/Library/Application Support/zisla/ai-state.sqlite`에 저장합니다. 쓰기는 SQLite 트랜잭션을 사용하며 현재 프로토콜은 `ai-state.json`을 쓰지 않습니다. 작업을 지워도 사용량 기록은 남습니다.

`zislactl`은 문서화된 명령행 옵션을 받으며 `list`는 한 줄씩 텍스트를 출력합니다. 외부 도구의 JSON/JSONL 세션과 설정의 JSON 인코딩·디코딩 등 연동과 구성에는 실제 구조화 JSON을 계속 사용하며 각 파싱 규칙을 따릅니다. CLI 자체는 명령행 인수, 텍스트 출력과 SQLite 저장을 사용합니다.

## 제공자

| 값 | 별칭 |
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

WorkBuddy와 WorkBuddy AI는 국내·해외 시장을 위한 별도 제품이며 같은 앱의 구버전·신버전이 아닙니다. 정식 제공자, 저장소, 아이콘과 딥 링크를 분리해야 합니다. `harness`를 사용한 이전 WorkBuddy 기록은 계속 읽을 수 있지만 해당 제공자를 전체적으로 이름 변경하거나 이전하지 않습니다. 활동 알림 ID는 `ai-active-workbuddy:<id>` 또는 `ai-active-workbuddy-ai:<id>`처럼 제공자와 작업을 명시적으로 나눕니다. 따라서 ID가 `ai-`로 시작하는 수동 WorkBuddy 작업을 WorkBuddy AI로 오인하지 않습니다.

AI 모니터는 실행 중인 Rakazo Desktop 봇을 표시합니다. 데스크톱 앱을 닫아도 `~/Library/Application Support/Rakazo/stack`의 네이티브 PostgreSQL 데이터베이스에 저장된 토큰 메타데이터를 읽습니다. 사용량은 `pi`에 포함되며 캐시 읽기와 쓰기를 합산하고 실측 토큰 집계는 비용 추정 상태의 영향을 받지 않습니다. Grok Build: `~/.grok/sessions/**/updates.jsonl`의 `turn_completed`를 턴별 사용량으로 읽으며 기존 누적 보고도 지원합니다. 원래 날짜와 모델을 유지하고 반복 스캔이나 재시작으로 중복 집계하지 않습니다.

### Delta, Orca, WorkBuddy와 WorkBuddy AI 자동 감지

- Delta는 `Library/Application Support/Delta/user_*/data.sqlite`와 이전 루트 DB에서 스트리밍 스레드의 색인 메타데이터를 읽습니다. 보관, 유휴 또는 오래된 스레드는 제외합니다. 숫자 사용량은 캐시 읽기·쓰기를 포함한 `app_model_usage_daily` 장부에서 가져옵니다. 이 장부가 없는 릴리스는 자동 사용량을 표시하지 않으며 대화 내용에서 수치를 추정하지 않습니다.
- Orca는 로컬 `agent-hooks/last-status.json` 스냅샷과 `agent-session-journal.db`의 현재 구조화 대화 턴 상태를 읽습니다. 프로필 디렉터리와 v1/v2/v3 기록을 지원하며 가장 높은 리비전과 원래 턴 순서를 지킵니다. 완료, 만료, 원격 또는 식별 정보만 있는 세션은 제외합니다. 신뢰할 수 있는 전사 경로와 고정된 Claude/Codex 계정 홈도 토큰 사용량에 기여합니다. 이 표본은 원래 CLI 제공자와 이벤트 ID를 유지하므로 일반 CLI 감지가 중복 계산하지 않습니다. Orca의 기기 전체 사용량 캐시는 추가 사용량으로 가져오지 않습니다.
- WorkBuddy는 `~/.workbuddy/workbuddy.db`만 읽고 `workbuddy` 제공자, WorkBuddy 아이콘과 `workbuddy://chat/<id>` 링크를 사용합니다. WorkBuddy AI 저장소를 검사하지 않습니다.
- WorkBuddy AI는 `~/.workbuddy-ai/workbuddy.db`에서 세션 상태, 제목, 모델과 시각을 읽으며 WorkBuddy 저장소와 독립적입니다. 완료, 삭제 또는 오래된 세션은 제외합니다. `updated_at`과 `last_activity_at` 중 최근 값으로 장기 실행 세션을 유지합니다. 작업은 `workbuddy-ai`, WorkBuddy AI 아이콘과 `workbuddy-ai://chat/<id>`를 사용합니다. 이 연동은 세션만 감지합니다. `session_usage.used`는 컨텍스트 점유율이며 크레딧은 USD·토큰 사용량이 아니므로 청구 토큰으로 가져오지 않습니다. 수동 숫자 사용량은 `zislactl usage`로 보고합니다.
- 모든 연동은 읽기 전용이며 가능한 범위에서 감지합니다. 없거나 호환되지 않는 저장소는 데이터 없음으로 처리합니다. 복제된 Delta 스레드 본문과 Orca 저널의 메시지 본문은 조회하지 않습니다. 기록된 숫자 사용량이 없는 도구·버전은 `zislactl usage`를 사용하세요.

## 인수 표기

- 옵션은 `--key value` 또는 `--key=value`로 씁니다. 명령마다 각 옵션은 한 번만 허용하며 중복은 사용 오류, 종료 코드 64입니다.
- 값은 `--detail --verbose`처럼 `--`로 시작할 수 있습니다. 같은 명령의 플래그인 `finish`의 `--failed`와 `update`의 `--queued`는 예외로 값으로 소비하지 않습니다. 따라서 따옴표 없는 빈 변수 `--detail $DETAIL --failed`도 작업을 실패로 표시합니다. 그 문자열 자체가 값이면 `--detail=--failed`로 전달하세요.
- `--failed`와 `--queued`는 플래그입니다. 단독 사용은 참이며 `--failed=false` 또는 `--failed false`는 끕니다. `--queued`도 같습니다. 다른 값은 사용 오류입니다.

## `update`

같은 `id`의 작업을 생성하거나 교체합니다.

```text
zislactl update --id <id> --provider <provider> --title <title>
  [--progress <0-100>] [--detail <text>] [--pid <process PID>]
  [--status <running|queued|blocked|error>] [--queued]
```

- `--progress`가 없으면 진행은 불확정으로 표시합니다.
- `--pid`는 선택 사항이며 호출자가 작업 프로세스를 식별할 때만 지정합니다.
- `--status`는 실행 중, 대기열, 사용자 작업 대기 또는 실행 중 오류를 명시합니다.
- `--queued`는 `--status queued`의 별칭입니다. 명시적 상태가 없으면 실행 중이며 명시한 `--status`가 `--queued`보다 우선합니다.

## `finish`

```text
zislactl finish --id <id> [--failed] [--detail <text>]
```

성공한 작업은 100%로 설정하고 실패한 작업은 마지막 진행 값을 유지합니다.

## `remove`

```text
zislactl remove --id <id>
```

작업이 없으면 종료 코드 65를 반환합니다.

## `clear`

```text
zislactl clear
```

작업을 지우고 사용량 기록과 알림은 유지합니다.

## `list`

```text
zislactl list
```

현재 작업 상태, 제공자, 제목과 퍼센트를 한 줄씩 출력합니다.

## `usage`

```text
zislactl usage --provider <provider>
  --input-tokens <n> --output-tokens <n>
  [--cost <USD>] [--model <model>] [--timestamp <Unix seconds>]
```

사용량은 12시간 차트와 7x24 히트맵에 반영됩니다.

## `notify`

```text
zislactl notify --title <title>
  [--detail <text>]
  [--kind <info|success|warning|error>]
  [--side <left|right>]
```

알림은 선택한 쪽에서 나타나며 포인터를 올리면 자동 닫기를 일시 중지합니다.

## `message`

하나의 메시지 알림을 양쪽에 보냅니다. 왼쪽은 앱 로고와 발신자, 오른쪽은 스크롤되는 본문을 표시합니다.

```text
zislactl message --app <app> --sender <sender> --content <content>
  [--app-bundle-id <bundle id>]
```

예제:

```bash
zislactl message \
  --app "Messages" \
  --sender "Alice" \
  --content "Meet in the conference room at 7 PM" \
  --app-bundle-id com.apple.MobileSMS
```

- `--app`, `--sender`와 `--content`는 필수입니다. 선택적 `--app-bundle-id`는 설치된 앱의 아이콘을 찾는 데 도움이 됩니다.
- 줄바꿈과 불필요한 공백을 합치고 본문을 약 48자로 줄여 말줄임표를 붙입니다.
- 하나의 SQLite 트랜잭션으로 두 `IslandNotice`를 저장하며 기존 `notify` 동작은 유지합니다.

## `card-update` / `card-list` / `card-remove`

zislactl로 보낸 상태 카드는 아일랜드의 홈에 바로 표시되며, 선택적 빠른 동작을 함께 붙일 수 있습니다.

```text
zislactl card-update --id <id> --title <title> --value <value>
  [--status <text>] [--ttl <1-604800 seconds>]
  [--open-https <URL> | --copy-ssh-target <[user@]host> |
   --copy-ssh-command <[user@]host> | --stop-tcp-port <1-65535>]
zislactl card-list
zislactl card-remove --id <id>
```

갱신하면 동일한 ID의 모든 필드가 교체됩니다. ID는 ASCII 영문자 또는 숫자로 시작하며 `.`, `_`, `-`를 포함해 최대 64바이트입니다. 제목과 값은 각각 한 줄이며 최대 256바이트입니다. 선택 사항인 상태는 최대 128바이트입니다. 활성 카드는 최대 32개입니다. `--ttl`은 갱신 후 유효 기간을 정수 초로 지정합니다. 생략하면 제거할 때까지 표시됩니다. `card-list`는 활성 카드마다 JSON을 한 줄씩 출력합니다. 만료 시간이 있으면 `expiresAt`은 Unix 초로 표시됩니다. ID가 없으면 `card-remove`는 65를 반환합니다.

카드마다 선택 사항인 동작을 하나 지정할 수 있습니다. 버튼을 누르면 기본 브라우저에서 HTTPS 링크를 열거나 `[user@]host` 또는 `ssh [user@]host`를 클립보드에 복사할 수 있습니다. TCP 동작은 프로세스를 표시하고 확인을 요청합니다. Zisla는 수신 대기 중인 프로세스가 하나뿐이고, 현재 계정 소유이며, 프로세스 식별 정보가 일치할 때만 `SIGTERM`을 보냅니다. Zisla가 실행 중인 Mac에서 `zislactl`을 실행합니다.

GitHub PR의 검사 대기 상태를 보여 주는 예입니다. OWNER와 REPO를 저장소 소유자와 이름으로 바꿉니다.

```bash
zislactl card-update --id github-pr-53 --title "GitHub PR #53" \
  --value "2/3" --status "Checks pending" --ttl 600 \
  --open-https https://github.com/OWNER/REPO/pull/53/checks
```

## `live-activity` (로컬 실시간 활동 SDK)

실시간 활동은 버전 지정 JSON 스키마 `schemaVersion: 1`(요청당 최대 16 KiB, 활성 레코드 최대 32개)을 사용하며 아일랜드 홈 탭에 표시됩니다. `--show-in-collapsed` 옵션으로 접힌 플로팅 아일랜드에도 표시할 수 있습니다.

```text
zislactl live-activity push|update --id <id> --source <source> --title <title> --value <value>
  [--subtitle <text>] [--symbol <SF Symbol>] [--progress <0-1>]
  [--tone <neutral|info|success|warning|error>] [--ttl <1-604800>]
  [--priority <-1000..1000>] [--show-in-collapsed] [--action-url <URL>]
zislactl live-activity remove --id <id>
zislactl live-activity list
```

- `zislactl`은 먼저 `~/Library/Application Support/zisla/live-activity.sock`(`0600` 권한, 심볼릭 링크 차단)에 연결하며 Zisla가 실행 중이 아니면 SQLite로 안전하게 대체합니다. `zislactl`은 앱 내 `Contents/Helpers/zislactl`에 포함되어 있습니다. `zisla-debug.app`에서 호출하면 자동으로 `~/Library/Application Support/zisla-debug/`를 대상으로 하며, 독립 바이너리를 사용할 때만 `ZISLA_DEBUG=1`을 설정하세요.
- `push`는 생성 또는 교체, `update`는 기존 ID 교체(없으면 종료 코드 `65`), `remove`는 삭제(없으면 종료 코드 `65`), `list`는 우선순위 및 최신순 JSON Lines를 출력합니다.
- `actionURL`은 자격 증명, 백슬래시, 공백, 경로 탐색, 제어 문자가 없는 `https`, `http` 또는 허용된 `zisla://` 경로(`home`, `dashboard`, `settings`, `plugins`, `module`, `open`)만 허용합니다.
- 공식 플러그인 **실시간 활동**(`dev.zisla.live-activity`, `개발` 카테고리)은 **기본적으로 꺼져 있으며** 소켓 또는 HTTP 서버를 시작하기 전에 설정 → 플러그인에서 활성화해야 합니다. 선택적 루프백 전용(`127.0.0.1`) HTTP JSON API도 **기본적으로 꺼져 있으며** 설정 → 플러그인 → 실시간 활동에서 켤 수 있습니다. 모든 경로(`GET /v1/live-activities`, `POST /v1/live-activities`, `PUT /v1/live-activities/<id>`, `DELETE /v1/live-activities/<id>`)는 `~/Library/Application Support/zisla/live-activity.token`(`0600`, 교체 가능)과 상수 시간 비교하는 `Authorization: Bearer <token>` 인증, 루프백 `Host` 검증, 16 KiB 본문 제한(청크/초과 시 `413`), 동시성 및 요청 제한을 적용합니다.

## `response-poll` / `response-wait` / `response-clear`

선택 기능인 '아일랜드 내 AI 승인 및 빠른 답장'(설정 → AI)은 기본값이 꺼짐입니다. 켜면 대기 중(`blocked`)인 AI 작업 행에 허용·거부·빠른 답장 컨트롤이 표시되며, 프롬프트나 응답 본문을 읽지 않고 `zislactl` hook용 구조화 응답을 로컬에 대기시킵니다.

```text
zislactl response-poll [--id <id>] [--provider <provider>] [--since <Unix seconds>] [--consume]
zislactl response-wait (--id <id> | --provider <provider>) [--timeout <1-3600>] [--since <Unix seconds>]
zislactl response-clear [--id <id>] [--provider <provider>]
```

응답은 SQLite `task_responses` 테이블(최신 256개 유지)에 저장되고 `createdAt`(Unix 초), `decision`(`allow|deny|reply`), 최대 4096바이트의 선택적 `message`를 포함한 JSON Lines로 출력됩니다. `--consume`은 트랜잭션에서 원자적으로 읽고 삭제하며, `response-wait`는 시간 초과 시 종료 코드 `75`를 반환합니다.

```bash
zislactl update --id build-42 --provider gemini --title "Deploy" --status blocked
zislactl response-wait --id build-42 --timeout 120
zislactl response-wait --provider cursor --timeout 120
```

## 종료 코드

| 코드 | 의미 |
| --- | --- |
| `0` | 성공 |
| `64` | 잘못된 인수 또는 하위 명령 |
| `65` | 데이터 오류, 없는 작업 또는 손상된 DB |
| `70` | 파일 시스템 또는 다른 런타임 오류 |
| `75` | 아일랜드 작업 응답 대기 시간 초과 |
