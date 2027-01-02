# Справочник интеграции `zislactl`

[English](../../../../../mac/Docs/cli-reference.md) | [简体中文](../../../../../mac/Docs/cli-reference.zh-CN.md) | **Русский** | [Другие языки](../../../README.md)

`zislactl` — общий локальный протокол состояния инструментов AI, скриптов и задач CI, интегрируемых с zisla. Он записывает состояние задач, использование и уведомления как структурированные данные в транзакциях SQLite, предотвращая частично записанное состояние. Документ определяет стабильные провайдеры, команды и ограничения полей.

## Принципы

- Состояние записывается локально; запросы, ответы и учётные данные не отправляются.
- Обновления одного ID задачи идемпотентны; читатели видят полностью зафиксированное состояние базы.
- Имена провайдеров принимают совместимые псевдонимы, но сохраняются в канонической форме.

## Локальное хранение и границы JSON

Задачи, использование и уведомления находятся в `~/Library/Application Support/zisla/ai-state.sqlite`. Запись использует транзакции SQLite; текущий протокол не записывает `ai-state.json`. Очистка задач сохраняет историю использования.

`zislactl` принимает описанные аргументы командной строки, а `list` печатает построчный текст. Интеграции и настройки продолжают использовать структурированный JSON: входные JSON/JSONL-сеансы внешних инструментов и кодирование/декодирование настроек по собственным правилам. Сам CLI использует аргументы, текстовый вывод и SQLite.

## Провайдеры

| Значение | Псевдонимы |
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

WorkBuddy и WorkBuddy AI — отдельные продукты для внутреннего и международного рынков, а не старая и новая версии одного клиента. Канонические провайдеры, хранилища, значки и глубокие ссылки остаются раздельными. Старые записи WorkBuddy с `harness` доступны; провайдер глобально не переименовывается и не переносится. ID уведомлений используют явную границу провайдера/задачи (`ai-active-workbuddy:<id>` или `ai-active-workbuddy-ai:<id>`), поэтому ручная задача WorkBuddy с ID, начинающимся `ai-`, не считается WorkBuddy AI.

Мониторинг ИИ показывает работающих ботов Rakazo Desktop. Zisla читает сохранённые метаданные токенов из встроенной базы PostgreSQL в `~/Library/Application Support/Rakazo/stack` даже при закрытом приложении. Расход относится к `pi`, включает чтение и запись кеша и учитывает измеренные токены независимо от оценки стоимости. Grok Build: читает `turn_completed` из `~/.grok/sessions/**/updates.jsonl` как расход за отдельный ход и сохраняет поддержку старых накопительных отчётов. Исходные даты и модели сохраняются, повторное сканирование и перезапуск не учитывают расход дважды.

### Автоматическое обнаружение Delta, Orca, WorkBuddy и WorkBuddy AI

- Delta: читает индексированные метаданные потоковых диалогов из `Library/Application Support/Delta/user_*/data.sqlite` и старой корневой базы. Архивные, бездействующие и устаревшие диалоги исключаются. Числовое использование берётся из `app_model_usage_daily`, включая чтение/запись кэша. Версия без этого журнала не сообщает автоматическое использование и не угадывает его по содержимому разговора.
- Orca: читает локальные снимки `agent-hooks/last-status.json` и состояние текущего структурированного хода чата из `agent-session-journal.db`, включая каталоги профилей и записи v1/v2/v3. Учитываются максимальные ревизии и исходный порядок ходов. Завершённые, истёкшие, удалённые и содержащие только идентичность сеансы исключаются. Достоверные пути транскриптов и закреплённые домашние каталоги учётных записей Claude/Codex также дают токены. Выборки сохраняют исходного провайдера CLI и идентичность события, поэтому обычный детектор CLI не учитывает их повторно. Общемашинные кэши Orca намеренно не импортируются как дополнительное использование.
- WorkBuddy: читает собственную `~/.workbuddy/workbuddy.db` с провайдером `workbuddy`, значком WorkBuddy и ссылками `workbuddy://chat/<id>`. Хранилище WorkBuddy AI не проверяется.
- WorkBuddy AI: независимо от WorkBuddy читает состояние, названия, модель и время сеансов из `~/.workbuddy-ai/workbuddy.db`. Завершённые, удалённые и устаревшие сеансы исключаются; более свежие `updated_at`/`last_activity_at` сохраняют видимость долгих сеансов. Используются провайдер `workbuddy-ai`, его значок и `workbuddy-ai://chat/<id>`. Интеграция обнаруживает только сеансы: `session_usage.used` — заполнение контекста, кредиты не являются USD/токенами, поэтому ни то ни другое не импортируется как оплаченные токены. Ручные числовые данные передаются через `zislactl usage`.
- Все интеграции работают только для чтения по возможности; отсутствующие/несовместимые хранилища возвращают пустые данные. Не читаются реплицированные тела диалогов Delta и тела сообщений журнала Orca. Для инструментов/версий без числового журнала используйте `zislactl usage`.

## Синтаксис аргументов

- Записывайте аргумент как `--key value` или `--key=value`. Он может встретиться лишь один раз за команду; повтор — ошибка использования, код 64.
- Значение может начинаться с `--`, как `--detail --verbose`. Исключение — флаг той же команды (`--failed` у `finish`, `--queued` у `update`): он не принимается за значение, поэтому пустая переменная без кавычек в `--detail $DETAIL --failed` всё равно отмечает ошибку задачи. Такое буквальное значение передаётся как `--detail=--failed`.
- `--failed` и `--queued` — флаги. Отдельно означают true; `--failed=false` или `--failed false` и аналогичные формы `--queued` отключают их. Остальные значения ошибочны.

## `update`

Создаёт или заменяет задачу с тем же `id`.

```text
zislactl update --id <id> --provider <provider> --title <title>
  [--progress <0-100>] [--detail <text>] [--pid <process PID>]
  [--status <running|queued|blocked|error>] [--queued]
```

- Без `--progress` интерфейс показывает неопределённый прогресс.
- `--pid` необязателен и передаётся лишь при известном процессе задачи.
- `--status` явно сообщает выполнение, очередь, ожидание пользователя или ошибку во время выполнения.
- `--queued` — псевдоним `--status queued`; без явного состояния задача выполняется. Явный `--status` важнее `--queued`.

## `finish`

```text
zislactl finish --id <id> [--failed] [--detail <text>]
```

Успешные задачи получают 100%; неуспешные сохраняют последний прогресс.

## `remove`

```text
zislactl remove --id <id>
```

Если задача отсутствует, завершает работу кодом 65.

## `clear`

```text
zislactl clear
```

Удаляет задачи, сохраняя историю использования и уведомления.

## `list`

```text
zislactl list
```

Построчно выводит состояние, провайдера, название и процент текущих задач.

## `usage`

```text
zislactl usage --provider <provider>
  --input-tokens <n> --output-tokens <n>
  [--cost <USD>] [--model <model>] [--timestamp <Unix seconds>]
```

Использование наполняет 12-часовой график и тепловую карту 7x24.

## `notify`

```text
zislactl notify --title <title>
  [--detail <text>]
  [--kind <info|success|warning|error>]
  [--side <left|right>]
```

Уведомление появляется с выбранной стороны; наведение приостанавливает автоматическое закрытие.

## `message`

Отправляет одно уведомление на обе стороны острова: слева — значок приложения и отправитель, справа — прокручиваемый текст.

```text
zislactl message --app <app> --sender <sender> --content <content>
  [--app-bundle-id <bundle id>]
```

Пример:

```bash
zislactl message \
  --app "Messages" \
  --sender "Alice" \
  --content "Meet in the conference room at 7 PM" \
  --app-bundle-id com.apple.MobileSMS
```

- `--app`, `--sender` и `--content` обязательны; `--app-bundle-id` необязателен и помогает найти значок установленного приложения.
- Переносы строк и лишние пробелы схлопываются; текст обрезается примерно до 48 символов с многоточием.
- Одна транзакция SQLite сохраняет обе записи `IslandNotice`, не меняя существующее поведение `notify`.

## `card-update` / `card-list` / `card-remove`

Карточки состояния, отправленные через zislactl, сразу появляются на вкладке «Главная» острова и могут содержать быстрое действие.

```text
zislactl card-update --id <id> --title <title> --value <value>
  [--status <text>] [--ttl <1-604800 seconds>]
  [--open-https <URL> | --copy-ssh-target <[user@]host> |
   --copy-ssh-command <[user@]host> | --stop-tcp-port <1-65535>]
zislactl card-list
zislactl card-remove --id <id>
```

При обновлении заменяются все поля с тем же ID. ID начинается с буквы или цифры ASCII, может содержать `.`, `_` и `-` и занимает до 64 байт. Заголовок и значение состоят из одной строки длиной не более 256 байт каждый. Необязательное состояние занимает до 128 байт. Допускается до 32 активных карточек. `--ttl` задаёт целое число секунд действия после обновления. Без этого параметра карточка остаётся до её удаления. `card-list` выводит по одному объекту JSON на активную карточку. При наличии срока поле `expiresAt` содержит секунды Unix. Если ID неизвестен, `card-remove` возвращает 65.

Для каждой карточки можно задать одно действие. Нажатие кнопки открывает ссылку HTTPS в браузере по умолчанию либо копирует `[user@]host` или `ssh [user@]host` в буфер обмена. Действие TCP показывает процесс и требует подтверждения. Zisla отправляет `SIGTERM`, только если порт слушает ровно один процесс в вашей учётной записи и идентификаторы процесса совпадают. Запускайте `zislactl` на том же Mac, на котором работает Zisla.

Пример показывает ожидающую проверку PR на GitHub. Замените OWNER и REPO владельцем и именем репозитория.

```bash
zislactl card-update --id github-pr-53 --title "GitHub PR #53" \
  --value "2/3" --status "Checks pending" --ttl 600 \
  --open-https https://github.com/OWNER/REPO/pull/53/checks
```

## `live-activity` (Локальный SDK живых активностей)

Живые активности используют версионированную схему JSON `schemaVersion: 1` (до 16 KiB на запрос, до 32 активных записей) и отображаются на вкладке «Главная» островка, с необязательным показом в свёрнутом островке (`--show-in-collapsed`).

```text
zislactl live-activity push|update --id <id> --source <source> --title <title> --value <value>
  [--subtitle <text>] [--symbol <SF Symbol>] [--progress <0-1>]
  [--tone <neutral|info|success|warning|error>] [--ttl <1-604800>]
  [--priority <-1000..1000>] [--show-in-collapsed] [--action-url <URL>]
zislactl live-activity remove --id <id>
zislactl live-activity list
```

- `zislactl` сначала подключается к `~/Library/Application Support/zisla/live-activity.sock` (`0600`, защита от символических ссылок) и переходит к SQLite, если Zisla не запущен. `zislactl` встроен в `Contents/Helpers/zislactl`: запуск из `zisla-debug.app` автоматически обращается к `~/Library/Application Support/zisla-debug/`; для отдельного бинарника задайте `ZISLA_DEBUG=1`.
- `push` создаёт или заменяет активность; `update` обновляет существующий ID (код `65`, если отсутствует); `remove` удаляет существующий ID (код `65`, если отсутствует); `list` выводит JSON Lines по приоритету и времени.
- `actionURL` допускает только `https`, `http` и разрешённые маршруты `zisla://` (`home`, `dashboard`, `settings`, `plugins`, `module`, `open`) без учётных данных, обратных слешей, пробелов, обхода путей и управляющих символов.
- Официальный плагин **Живые события** (`dev.zisla.live-activity`, категория «Разработка») **выключен по умолчанию** и должен быть включён в «Настройки → Плагины» перед запуском сокета или HTTP-сервера. Необязательный HTTP JSON API только на `127.0.0.1` также **выключен по умолчанию** и включается в «Настройки → Плагины → Живые события». Все маршруты (`GET /v1/live-activities`, `POST /v1/live-activities`, `PUT /v1/live-activities/<id>`, `DELETE /v1/live-activities/<id>`) требуют `Authorization: Bearer <token>` с постоянным по времени сравнением против сменного токена `0600` в `~/Library/Application Support/zisla/live-activity.token`, проверяют заголовок `Host`, ограничивают тело 16 KiB (`413` для chunked/превышения) и применяют лимиты параллельности и частоты.

## `response-poll` / `response-wait` / `response-clear`

Необязательная настройка «Одобрение и быстрый ответ ИИ в островке» (Настройки → ИИ) выключена по умолчанию. При включении строки ожидающих (`blocked`) задач ИИ показывают кнопки «Разрешить», «Отклонить» и быстрый ответ, ставя структурированный ответ в локальную очередь hook `zislactl` без чтения промптов и ответов.

```text
zislactl response-poll [--id <id>] [--provider <provider>] [--since <Unix seconds>] [--consume]
zislactl response-wait (--id <id> | --provider <provider>) [--timeout <1-3600>] [--since <Unix seconds>]
zislactl response-clear [--id <id>] [--provider <provider>]
```

Ответы сохраняются в SQLite (`task_responses`, хранятся последние 256 записей) и выводятся как JSON Lines с `createdAt` в секундах Unix, `decision` (`allow|deny|reply`) и необязательным `message` до 4096 байт. `--consume` атомарно удаляет выданные строки; `response-wait` завершается с кодом `75` по таймауту.

```bash
zislactl update --id build-42 --provider gemini --title "Deploy" --status blocked
zislactl response-wait --id build-42 --timeout 120
zislactl response-wait --provider cursor --timeout 120
```

## Коды завершения

| Код | Значение |
| --- | --- |
| `0` | Успех |
| `64` | Неверный аргумент или подкоманда |
| `65` | Ошибка данных, отсутствующая задача или повреждённая база |
| `70` | Ошибка файловой системы или другая ошибка выполнения |
| `75` | Истекло время ожидания ответа на задачу |
