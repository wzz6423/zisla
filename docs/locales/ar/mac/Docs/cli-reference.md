# مرجع تكامل `zislactl`

[English](../../../../../mac/Docs/cli-reference.md) | [简体中文](../../../../../mac/Docs/cli-reference.zh-CN.md) | **العربية** | [اللغات الأخرى](../../../README.md)

`zislactl` بروتوكول حالة محلي مشترك لأدوات AI والسكربتات ومهام CI المتكاملة مع zisla. يكتب حالة المهام والاستخدام والإشعارات كبيانات منظمة ويحفظها بمعاملات SQLite لمنع الكتابة الجزئية. يحدد هذا المرجع المزودين والأوامر وقيود الحقول المستقرة.

## مبادئ التصميم

- الحالة محلية ولا تُرفع الطلبات أو الإجابات أو بيانات الدخول.
- تحديثات معرّف المهمة نفسه متماثلة الأثر؛ يرى القارئ حالة قاعدة كاملة مثبتة.
- تقبل أسماء المزودين أسماء توافق بديلة لكنها تُحفظ بقيمها القياسية.

## الحفظ المحلي وحدود JSON

المهام والاستخدام والإشعارات في `~/Library/Application Support/zisla/ai-state.sqlite`. تستخدم الكتابة معاملات SQLite؛ لا يكتب البروتوكول الحالي `ai-state.json`. مسح المهام يبقي تاريخ الاستخدام.

يقبل `zislactl` خيارات الأوامر الموثقة ويطبع `list` نصًا سطريًا. ما تزال التكاملات والإعدادات تستخدم JSON منظمًا، ومنها مدخلات جلسات JSON/JSONL الخارجية وترميز الإعدادات وفق قواعد تحليلها الخاصة. يستخدم CLI ذاته معاملات أوامر وخرجًا نصيًا وحفظ SQLite.

## المزودون

| القيمة | الأسماء البديلة |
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

WorkBuddy وWorkBuddy AI منتجان منفصلان للسوق المحلي والدولي، لا نسختان قديمة وجديدة لعميل واحد. تبقى المزودات والمخازن والأيقونات والروابط العميقة منفصلة. تظل سجلات WorkBuddy القديمة ذات `harness` قابلة للقراءة ولا يعاد تسمية المزود أو ترحيله عالميًا. تفصل معرّفات إشعارات WorkBuddy المزود عن المهمة صراحة بـ`ai-active-workbuddy:<id>` أو `ai-active-workbuddy-ai:<id>` فلا تُخلط مهمة WorkBuddy اليدوية التي تبدأ `ai-` مع WorkBuddy AI.

تعرض مراقبة الذكاء الاصطناعي روبوتات Rakazo Desktop التي تنفذ مهامًا. يقرأ Zisla بيانات الرموز المحفوظة من قاعدة بيانات PostgreSQL المحلية في `~/Library/Application Support/Rakazo/stack` حتى عند إغلاق تطبيق سطح المكتب. يُنسب الاستخدام إلى `pi` ويشمل قراءة ذاكرة التخزين المؤقت وكتابتها ويحتسب الرموز المقاسة حتى عندما تكون التكلفة تقديرية. Grok Build: يقرأ `turn_completed` من `~/.grok/sessions/**/updates.jsonl` بوصفه استخدامًا لكل جولة مع دعم التقارير التراكمية القديمة. تُحفظ التواريخ والنماذج الأصلية دون تكرار الاحتساب بعد إعادة الفحص أو التشغيل.

### الاكتشاف التلقائي لـDelta وOrca وWorkBuddy وWorkBuddy AI

- Delta: يقرأ بيانات الخيوط المتدفقة المفهرسة من `Library/Application Support/Delta/user_*/data.sqlite` ومن القاعدة القديمة الجذرية. يستبعد المؤرشف والخامل والقديم. تأتي الأرقام من سجل `app_model_usage_daily` بما فيه قراءة التخزين المؤقت وكتابته. الإصدار بلا سجل لا يبلغ استخدامًا تلقائيًا ولا يخمن الأعداد من المحادثة.
- Orca: يقرأ لقطات `agent-hooks/last-status.json` وحالة الدور المنظم الحالي من `agent-session-journal.db`، بما فيها أدلة الملفات الشخصية وأدوار v1/v2/v3. يحترم أعلى مراجعات وترتيب الأدوار الأصلي، ويستبعد المكتمل والمنتهي والبعيد وجلسات الهوية فقط. تساهم مسارات التفريغ الموثوقة ومجلدات حسابات Claude/Codex المثبتة في الاستخدام. تحفظ العينات مزود CLI وهوية الحدث فلا يعدها اكتشاف CLI المعتاد ثانية. لا تُستورد ذاكرات Orca على مستوى الجهاز كاستخدام إضافي.
- WorkBuddy: يقرأ `~/.workbuddy/workbuddy.db` الخاص به بمزود `workbuddy` وأيقونة WorkBuddy وروابط `workbuddy://chat/<id>`، ولا يفحص مخزن WorkBuddy AI.
- WorkBuddy AI: يقرأ الحالة والعناوين والنموذج والأوقات من `~/.workbuddy-ai/workbuddy.db` مستقلًا عن `~/.workbuddy/workbuddy.db`. يستبعد المنتهي والمحذوف والقديم؛ الأحدث من `updated_at` و`last_activity_at` يبقي الجلسات الطويلة ظاهرة. يستخدم `workbuddy-ai` وأيقونته وروابط `workbuddy-ai://chat/<id>`. يكتشف الجلسات فقط: `session_usage.used` إشغال سياق، والأرصدة ليست استخدام USD/رموز، فلا يُستورد أي منهما كرموز مفوترة. الأرقام اليدوية عبر `zislactl usage`.
- جميع التكاملات للقراءة فقط وبقدر المتاح؛ المخزن الغائب أو غير المتوافق لا يعيد بيانات. لا تُقرأ أجسام خيوط Delta المكررة أو رسائل يومية Orca. استخدم `zislactl usage` إن لم يعرض الإصدار استخدامًا رقميًا مسجلًا.

## صيغة الخيارات

- اكتب `--key value` أو `--key=value`. لا يتكرر الخيار في أمر واحد؛ التكرار خطأ استخدام برمز 64.
- قد تبدأ القيمة بـ`--` كما في `--detail --verbose`. الاستثناء علم الأمر نفسه: `--failed` لـ`finish` و`--queued` لـ`update` لا يؤخذان كقيمة؛ لذا متغير فارغ بلا اقتباس في `--detail $DETAIL --failed` يظل يعلّم الفشل. مرر القيمة الحرفية بـ`--detail=--failed`.
- `--failed` و`--queued` أعلام. وحدهما true؛ `--failed=false` أو `--failed false` ونظيراهما queued يعطلانها. غير ذلك خطأ استخدام.

## `update`

ينشئ أو يستبدل مهمة بنفس `id`.

```text
zislactl update --id <id> --provider <provider> --title <title>
  [--progress <0-100>] [--detail <text>] [--pid <process PID>]
  [--status <running|queued|blocked|error>] [--queued]
```

- غياب `--progress` يظهر تقدمًا غير محدد.
- `--pid` اختياري ويستخدم عند معرفة عملية المهمة فقط.
- `--status` يبلغ العمل أو الانتظار بالطابور أو إجراء المستخدم أو خطأ أثناء العمل صراحة.
- `--queued` بديل `--status queued`؛ دون حالة صريحة تكون المهمة قيد العمل. `--status` يتقدم على `--queued`.

## `finish`

```text
zislactl finish --id <id> [--failed] [--detail <text>]
```

الناجحة 100%؛ الفاشلة تبقي تقدمها الأخير.

## `remove`

```text
zislactl remove --id <id>
```

يخرج 65 إذا لم توجد المهمة.

## `clear`

```text
zislactl clear
```

يمسح المهام ويبقي الاستخدام والإشعارات.

## `list`

```text
zislactl list
```

يطبع الحالة والمزود والعنوان والنسبة سطرًا لكل مهمة.

## `usage`

```text
zislactl usage --provider <provider>
  --input-tokens <n> --output-tokens <n>
  [--cost <USD>] [--model <model>] [--timestamp <Unix seconds>]
```

يغذي مخطط 12 ساعة وخريطة 7x24.

## `notify`

```text
zislactl notify --title <title>
  [--detail <text>]
  [--kind <info|success|warning|error>]
  [--side <left|right>]
```

يظهر الإشعار من الجانب المختار ويتوقف الإخفاء الآلي عند المرور عليه.

## `message`

يرسل رسالة إلى جانبي الجزيرة: الشعار والمرسل يسارًا والنص المتحرك يمينًا.

```text
zislactl message --app <app> --sender <sender> --content <content>
  [--app-bundle-id <bundle id>]
```

مثال:

```bash
zislactl message \
  --app "Messages" \
  --sender "Alice" \
  --content "Meet in the conference room at 7 PM" \
  --app-bundle-id com.apple.MobileSMS
```

- `--app` و`--sender` و`--content` مطلوبة؛ `--app-bundle-id` اختياري لحل أيقونة التطبيق المثبت.
- تُدمج الأسطر والفراغات الزائدة ويُختصر النص لنحو 48 حرفًا مع علامة حذف.
- تحفظ معاملة SQLite واحدة سجلي `IslandNotice` دون تغيير `notify`.

## `card-update` / `card-list` / `card-remove`

تظهر بطاقات الحالة المرسلة عبر zislactl مباشرة في تبويب الرئيسية للجزيرة، مع إجراء سريع اختياري.

```text
zislactl card-update --id <id> --title <title> --value <value>
  [--status <text>] [--ttl <1-604800 seconds>]
  [--open-https <URL> | --copy-ssh-target <[user@]host> |
   --copy-ssh-command <[user@]host> | --stop-tcp-port <1-65535>]
zislactl card-list
zislactl card-remove --id <id>
```

يستبدل التحديث جميع حقول المعرّف نفسه. يبدأ المعرّف بحرف أو رقم ASCII، ويمكن أن يتضمن `.` أو `_` أو `-`، ويبلغ حده 64 بايت. العنوان والقيمة نصان من سطر واحد بحد أقصى 256 بايت لكل منهما. الحالة اختيارية وحدها 128 بايت. يمكن حفظ 32 بطاقة نشطة. يحدد `--ttl` مدة الصلاحية بعد التحديث بعدد صحيح من الثواني. عند حذفه تبقى البطاقة حتى إزالتها. يطبع `card-list` كائن JSON لكل بطاقة نشطة في سطر مستقل. عند وجود `expiresAt` يُعبّر عنه بثواني Unix. يُرجع `card-remove` الرمز 65 للمعرّف المجهول.

يمكن لكل بطاقة تحديد إجراء اختياري واحد. يفتح الضغط على الزر رابط HTTPS في المتصفح الافتراضي أو ينسخ `[user@]host` أو `ssh [user@]host` إلى الحافظة. يعرض إجراء TCP العملية ويطلب تأكيدها. يرسل Zisla الإشارة `SIGTERM` فقط بعد التحقق من أن عملية واحدة تستمع حاليًا، وأنها تتبع حسابك وأن هويتها مطابقة. شغّل `zislactl` على جهاز Mac الذي يشغّل Zisla.

يوضح المثال فحصًا معلقًا لطلب سحب على GitHub. استبدل OWNER وREPO بمالك المستودع واسمه.

```bash
zislactl card-update --id github-pr-53 --title "GitHub PR #53" \
  --value "2/3" --status "Checks pending" --ttl 600 \
  --open-https https://github.com/OWNER/REPO/pull/53/checks
```

## `live-activity` (حزمة SDK المحلية للأنشطة المباشرة)

تستخدم الأنشطة المباشرة مخطط JSON ذا الإصدار `schemaVersion: 1` (بحد أقصى 16 KiB لكل طلب، وبحد أقصى 32 سجلًا نشطًا)، وتظهر في تبويب الرئيسية داخل الجزيرة مع إمكانية العرض الاختياري على الجزيرة المطوية (`--show-in-collapsed`).

```text
zislactl live-activity push|update --id <id> --source <source> --title <title> --value <value>
  [--subtitle <text>] [--symbol <SF Symbol>] [--progress <0-1>]
  [--tone <neutral|info|success|warning|error>] [--ttl <1-604800>]
  [--priority <-1000..1000>] [--show-in-collapsed] [--action-url <URL>]
zislactl live-activity remove --id <id>
zislactl live-activity list
```

- يتصل `zislactl` أولًا بالمقبس `~/Library/Application Support/zisla/live-activity.sock` (بصلاحية `0600` ومحمِي من الروابط الرمزية)، ويعود تلقائيًا إلى SQLite عندما لا يكون Zisla قيد التشغيل. أصبح `zislactl` مدمجًا في `Contents/Helpers/zislactl` داخل التطبيق: استدعاؤه من `zisla-debug.app` يستهدف `~/Library/Application Support/zisla-debug/` تلقائيًا، وعيّن `ZISLA_DEBUG=1` عند استخدام ملف ثنائي مستقل.
- يقوم `push` بإنشاء النشاط أو استبداله؛ ويحدّث `update` معرّفًا موجودًا فقط (رمز الخروج `65` عند عدم وجوده)؛ ويحذف `remove` معرّفًا موجودًا (رمز الخروج `65` عند عدم وجوده)؛ ويطبع `list` أسطر JSON Lines مرتبة حسب الأولوية والحداثة.
- يقبل `actionURL` فقط `https` و`http` أو مسارات `zisla://` المسموح بها (`home`، `dashboard`، `settings`، `plugins`، `module`، `open`) دون بيانات اعتماد أو شرطة مائلة عكسية أو مسافات أو اجتياز مسار أو أحرف تحكم.
- الإضافة الرسمية **النشاط المباشر** (`dev.zisla.live-activity`، فئة التطوير) **مُعطّلة افتراضيًا** ويجب تفعيلها من الإعدادات → الإضافات قبل بدء المقبس أو خادم HTTP. كما أن واجهة HTTP JSON الاختيارية على `127.0.0.1` فقط **مُعطّلة افتراضيًا** ويمكن تفعيلها من الإعدادات → الإضافات → النشاط المباشر. تتطلب جميع المسارات (`GET /v1/live-activities`، `POST /v1/live-activities`، `PUT /v1/live-activities/<id>`، `DELETE /v1/live-activities/<id>`) الترويسة `Authorization: Bearer <token>` بمطابقة ثابتة الزمن للرمز القابل للتدوير ذي الصلاحية `0600` في `~/Library/Application Support/zisla/live-activity.token`، مع التحقق من ترويسة `Host`، وحد 16 KiB للطلب (رفض الطلبات المجزأة أو الزائدة بالرمز `413`)، وحدود للتزامن ومعدل الطلبات.

## `response-poll` / `response-wait` / `response-clear`

خيار «الموافقة والرد السريع للذكاء الاصطناعي داخل الجزيرة» (الإعدادات ← الذكاء الاصطناعي) معطّل افتراضيًا. عند تفعيله، تعرض صفوف المهام المنتظرة (`blocked`) أزرار سماح ورفض وردّ سريع لوضع ردود منظّمة محليًا لخطافات `zislactl` دون قراءة الأوامر أو نص الإجابات.

```text
zislactl response-poll [--id <id>] [--provider <provider>] [--since <Unix seconds>] [--consume]
zislactl response-wait (--id <id> | --provider <provider>) [--timeout <1-3600>] [--since <Unix seconds>]
zislactl response-clear [--id <id>] [--provider <provider>]
```

تُحفظ الردود في SQLite (`task_responses`، بحد أقصى أحدث 256 سجلًا) وتُطبع بصيغة JSON Lines مع `createdAt` بثواني Unix و`decision` بالقيمة `allow|deny|reply` و`message` اختيارية حتى 4096 بايت. يحذف `--consume` السجلات المقروءة ذريًا؛ ويعود `response-wait` بالرمز `75` عند انتهاء المهلة.

```bash
zislactl update --id build-42 --provider gemini --title "Deploy" --status blocked
zislactl response-wait --id build-42 --timeout 120
zislactl response-wait --provider cursor --timeout 120
```

## رموز الخروج

| الرمز | المعنى |
| --- | --- |
| `0` | نجاح |
| `64` | معامل أو أمر فرعي غير صالح |
| `65` | خطأ بيانات أو مهمة غائبة أو قاعدة تالفة |
| `70` | خطأ ملفات أو خطأ تشغيل آخر |
| `75` | انتهت مهلة انتظار رد المهمة داخل الجزيرة |
