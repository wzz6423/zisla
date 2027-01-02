# คู่มืออ้างอิงการเชื่อม `zislactl`

[English](../../../../../mac/Docs/cli-reference.md) | [简体中文](../../../../../mac/Docs/cli-reference.zh-CN.md) | **ไทย** | [ภาษาอื่น](../../../README.md)

`zislactl` เป็นโปรโตคอลสถานะในเครื่องร่วมกันสำหรับเครื่องมือ AI สคริปต์ และงาน CI ที่เชื่อมกับ zisla เขียนสถานะงาน การใช้ และแจ้งเตือนเป็นข้อมูลมีโครงสร้าง ใช้ธุรกรรม SQLite ป้องกันข้อมูลเขียนไม่ครบ เอกสารกำหนดผู้ให้บริการ คำสั่ง และข้อจำกัดฟิลด์ที่คงที่

## หลักการ

- เขียนในเครื่อง ไม่อัปโหลดพรอมป์ต์ คำตอบ หรือข้อมูลเข้าบัญชี
- อัปเดต ID เดียวซ้ำได้ผลเดิม ผู้อ่านเห็นฐานที่ยืนยันครบแล้ว
- รับชื่อผู้ให้บริการแบบเก่าแต่เก็บชื่อมาตรฐาน

## การเก็บในเครื่องและขอบเขต JSON

งาน การใช้ และแจ้งเตือนอยู่ `~/Library/Application Support/zisla/ai-state.sqlite` เขียนด้วยธุรกรรม SQLite ไม่เขียน `ai-state.json` ในโปรโตคอลปัจจุบัน ล้างงานยังเก็บประวัติการใช้

`zislactl` รับตัวเลือกบรรทัดคำสั่งที่ระบุ `list` แสดงข้อความรายบรรทัด การเชื่อมและตั้งค่ายังใช้ JSON มีโครงสร้าง รวมอินพุต session JSON/JSONL ภายนอกและเข้ารหัส/ถอดตั้งค่าตามกฎของตน CLI ใช้อาร์กิวเมนต์ ข้อความออก และ SQLite

## ผู้ให้บริการ

| ค่า | ชื่อเรียกอื่น |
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

WorkBuddy และ WorkBuddy AI เป็นผลิตภัณฑ์คนละตัวสำหรับในประเทศ/ต่างประเทศ ไม่ใช่รุ่นเก่าใหม่ ต้องแยก provider ฐานข้อมูล ไอคอน และลิงก์ลึก ประวัติ WorkBuddy ที่ใช้ `harness` ยังอ่านได้ ไม่เปลี่ยนชื่อ/ย้าย provider ทั้งระบบ ID แจ้งแยก provider/task ชัด (`ai-active-workbuddy:<id>` หรือ `ai-active-workbuddy-ai:<id>`) งาน manual ที่ ID ขึ้น `ai-` จึงไม่สับสนกับ WorkBuddy AI

การติดตาม AI แสดงบอตของ Rakazo Desktop ที่กำลังทำงาน Zisla อ่านข้อมูลเมตาของโทเคนที่บันทึกในฐานข้อมูล PostgreSQL ภายในเครื่องที่ `~/Library/Application Support/Rakazo/stack` ได้แม้ปิดแอปเดสก์ท็อป โดยจัดยอดไว้ใน `pi` รวมการอ่านและเขียนแคช และรวมโทเคนที่วัดได้แม้ว่าค่าใช้จ่ายจะเป็นค่าประมาณ Grok Build: อ่าน `turn_completed` จาก `~/.grok/sessions/**/updates.jsonl` เป็นยอดของแต่ละรอบ และยังรองรับรายงานยอดสะสมแบบเดิม คงวันที่และโมเดลเดิมไว้โดยไม่รวมยอดซ้ำเมื่อสแกนหรือเริ่มใหม่

### ตรวจ Delta, Orca, WorkBuddy และ WorkBuddy AI อัตโนมัติ

- Delta: อ่านเมทาดาทาเธรดสตรีมที่ทำดัชนีใน `Library/Application Support/Delta/user_*/data.sqlite` และฐานรากเดิม ตัดเก็บถาวร ว่าง และเก่า ตัวเลขจาก `app_model_usage_daily` รวมแคชอ่าน/เขียน รุ่นไม่มีบัญชีนี้ไม่รายงานการใช้ ไม่เดาจากบทสนทนา
- Orca: อ่าน `agent-hooks/last-status.json` และเทิร์นแชตมีโครงสร้างใน `agent-session-journal.db` รวมโฟลเดอร์โปรไฟล์และ v1/v2/v3 ยึด revision สูงสุดและลำดับเดิม ตัดเสร็จ หมดอายุ ระยะไกล และมีแต่ identity เส้นทางข้อความอ้างอิงจริงและบ้านบัญชี Claude/Codex ที่ปักยังให้โทเคน ตัวอย่างรักษา CLI provider และ event ID ไม่ให้ตรวจ CLI นับซ้ำ ไม่เพิ่มแคชการใช้ทั้งเครื่องของ Orca
- WorkBuddy: อ่าน `~/.workbuddy/workbuddy.db` ของตนด้วย `workbuddy` ไอคอน WorkBuddy และ `workbuddy://chat/<id>` ไม่อ่านฐาน WorkBuddy AI
- WorkBuddy AI: อ่านสถานะ ชื่อ โมเดล เวลา `~/.workbuddy-ai/workbuddy.db` แยกจาก `~/.workbuddy/workbuddy.db` ตัดเสร็จ ลบ เก่า ใช้เวลาสดกว่า `updated_at`/`last_activity_at` รักษางานนาน ใช้ `workbuddy-ai` ไอคอนและ `workbuddy-ai://chat/<id>` ตรวจ session เท่านั้น `session_usage.used` คือบริบทที่เต็ม เครดิตไม่ใช่ USD/โทเคน จึงไม่ลงโทเคนคิดเงิน รายงานตัวเลขเองผ่าน `zislactl usage`
- ทุกการเชื่อมอ่านอย่างเดียวเท่าที่ทำได้ ฐานไม่มี/ไม่เข้ากันคืนไม่มีข้อมูล ไม่อ่านเนื้อหาเธรด Delta ที่ทำสำเนาหรือข้อความ journal Orca ใช้ `zislactl usage` หากไม่มีตัวเลขบันทึก

## รูปแบบตัวเลือก

- `--key value` หรือ `--key=value` ตัวเลือกเกิดครั้งเดียวต่อคำสั่ง ซ้ำคือผิดใช้ รหัส 64
- ค่าเริ่ม `--` ได้ เช่น `--detail --verbose` ยกเว้น flag คำสั่งเดียว `--failed` ของ `finish` และ `--queued` ของ `update` ไม่ถือเป็นค่า ตัวแปรว่างไม่ใส่ quote ใน `--detail $DETAIL --failed` จึงยังทำเครื่องหมายล้มเหลว ค่า literal ใช้ `--detail=--failed`
- `--failed`/`--queued` เป็น flag เดี่ยว true รูป `--failed=false` หรือ `--failed false` และ queued แบบเดียวปิด ค่าอื่นผิดใช้

## `update`

สร้างหรือแทนงาน `id` เดียวกัน

```text
zislactl update --id <id> --provider <provider> --title <title>
  [--progress <0-100>] [--detail <text>] [--pid <process PID>]
  [--status <running|queued|blocked|error>] [--queued]
```

- ไม่ `--progress` แสดงความคืบหน้าไม่กำหนด
- `--pid` เลือกใช้เฉพาะระบุ process งานได้
- `--status` แจ้งกำลังทำ เข้าคิว รอผู้ใช้ หรือผิดขณะทำชัด
- `--queued` ชื่อแทน `--status queued` ไม่มีสถานะชัดถือกำลังทำ `--status` สำคัญกว่า `--queued`

## `finish`

```text
zislactl finish --id <id> [--failed] [--detail <text>]
```

สำเร็จเป็น 100% ล้มเหลวคง progress ล่าสุด

## `remove`

```text
zislactl remove --id <id>
```

ไม่มีงานออก 65

## `clear`

```text
zislactl clear
```

ล้างงาน รักษาประวัติและแจ้งเตือน

## `list`

```text
zislactl list
```

พิมพ์สถานะ provider ชื่อ เปอร์เซ็นต์ทีละบรรทัด

## `usage`

```text
zislactl usage --provider <provider>
  --input-tokens <n> --output-tokens <n>
  [--cost <USD>] [--model <model>] [--timestamp <Unix seconds>]
```

เติมกราฟ 12 ชั่วโมงและฮีตแมป 7x24

## `notify`

```text
zislactl notify --title <title>
  [--detail <text>]
  [--kind <info|success|warning|error>]
  [--side <left|right>]
```

แจ้งจากด้านเลือก พักปิดอัตโนมัติเมื่อตัวชี้ทับ

## `message`

แจ้งข้อความสองด้าน ซ้าย logo/ผู้ส่ง ขวาเลื่อนเนื้อหา

```text
zislactl message --app <app> --sender <sender> --content <content>
  [--app-bundle-id <bundle id>]
```

ตัวอย่าง:

```bash
zislactl message \
  --app "Messages" \
  --sender "Alice" \
  --content "Meet in the conference room at 7 PM" \
  --app-bundle-id com.apple.MobileSMS
```

- `--app` `--sender` `--content` ต้องมี `--app-bundle-id` เลือกเพื่อหาไอคอนติดตั้ง
- รวมบรรทัด/ช่องว่างเกิน ตัดราว 48 ตัวอักษรและจุดไข่ปลา
- ธุรกรรม SQLite เดียวเก็บ `IslandNotice` ทั้งคู่ไม่เปลี่ยน `notify`

## `card-update` / `card-list` / `card-remove`

การ์ดสถานะที่ส่งผ่าน zislactl จะปรากฏบนหน้าหลักของไอแลนด์โดยตรง พร้อมปุ่มการทำงานด่วนที่เลือกใส่ได้

```text
zislactl card-update --id <id> --title <title> --value <value>
  [--status <text>] [--ttl <1-604800 seconds>]
  [--open-https <URL> | --copy-ssh-target <[user@]host> |
   --copy-ssh-command <[user@]host> | --stop-tcp-port <1-65535>]
zislactl card-list
zislactl card-remove --id <id>
```

การอัปเดตจะแทนที่ทุกฟิลด์ของ ID เดิม ID ต้องขึ้นต้นด้วยตัวอักษรหรือตัวเลข ASCII และใส่ `.`, `_` หรือ `-` ได้ รวมไม่เกิน 64 ไบต์ ชื่อและค่าต้องเป็นข้อความบรรทัดเดียว แต่ละฟิลด์ยาวไม่เกิน 256 ไบต์ สถานะเป็นตัวเลือกและยาวไม่เกิน 128 ไบต์ ใช้การ์ดพร้อมกันได้สูงสุด 32 ใบ `--ttl` กำหนดอายุจากการอัปเดตเป็นจำนวนเต็มหน่วยวินาที หากไม่ระบุ การ์ดจะแสดงจนกว่าจะถูกลบ `card-list` พิมพ์วัตถุ JSON หนึ่งบรรทัดต่อการ์ดที่ยังใช้งาน โดย `expiresAt` ใช้วินาที Unix เมื่อมีฟิลด์นี้ หากไม่พบ ID `card-remove` จะคืนค่า 65

การ์ดแต่ละใบกำหนดการทำงานได้หนึ่งอย่าง เมื่อกดปุ่ม จะเปิดลิงก์ HTTPS ในเบราว์เซอร์เริ่มต้นหรือคัดลอก `[user@]host` หรือ `ssh [user@]host` ไปยังคลิปบอร์ด การทำงาน TCP แสดงโปรเซสและขอการยืนยัน Zisla จะส่ง `SIGTERM` เฉพาะเมื่อมีโปรเซสรอรับการเชื่อมต่อเพียงรายการเดียว โปรเซสเป็นของบัญชีคุณ และข้อมูลระบุตัวโปรเซสยังตรงกัน เรียก `zislactl` บน Mac ที่กำลังใช้งาน Zisla

ตัวอย่างนี้แสดงการตรวจสอบ PR ของ GitHub ที่รอผล แทนที่ OWNER และ REPO ด้วยเจ้าของและชื่อที่เก็บ

```bash
zislactl card-update --id github-pr-53 --title "GitHub PR #53" \
  --value "2/3" --status "Checks pending" --ttl 600 \
  --open-https https://github.com/OWNER/REPO/pull/53/checks
```

## `live-activity` (SDK กิจกรรมสดในเครื่อง)

กิจกรรมสดใช้สคีมา JSON แบบมีเวอร์ชัน `schemaVersion: 1` (สูงสุด 16 KiB ต่อคำขอ และสูงสุด 32 รายการที่ใช้งานอยู่) โดยแสดงในแท็บหน้าหลักของเกาะ และเลือกแสดงบนเกาะที่พับเก็บได้ด้วย `--show-in-collapsed`

```text
zislactl live-activity push|update --id <id> --source <source> --title <title> --value <value>
  [--subtitle <text>] [--symbol <SF Symbol>] [--progress <0-1>]
  [--tone <neutral|info|success|warning|error>] [--ttl <1-604800>]
  [--priority <-1000..1000>] [--show-in-collapsed] [--action-url <URL>]
zislactl live-activity remove --id <id>
zislactl live-activity list
```

- `zislactl` เชื่อมต่อกับ `~/Library/Application Support/zisla/live-activity.sock` (สิทธิ์ `0600` ป้องกัน symlink) ก่อน และสลับไปใช้ SQLite โดยอัตโนมัติเมื่อ Zisla ไม่ได้ทำงาน `zislactl` มาพร้อมแอปที่ `Contents/Helpers/zislactl`: การเรียกจาก `zisla-debug.app` จะชี้ไปยัง `~/Library/Application Support/zisla-debug/` โดยอัตโนมัติ และตั้งค่า `ZISLA_DEBUG=1` เมื่อใช้ไบนารีแยกต่างหาก
- `push` สร้างหรือแทนที่กิจกรรม; `update` อัปเดต ID ที่มีอยู่ (รหัสออก `65` หากไม่พบ); `remove` ลบ ID ที่มีอยู่ (รหัสออก `65` หากไม่พบ); `list` พิมพ์ JSON Lines เรียงตามลำดับความสำคัญและความใหม่
- `actionURL` อนุญาตเฉพาะ `https`, `http` หรือเส้นทาง `zisla://` ที่กำหนดไว้ (`home`, `dashboard`, `settings`, `plugins`, `module`, `open`) โดยไม่มีข้อมูลรับรอง, backslash, ช่องว่าง, path traversal หรืออักขระควบคุม
- ปลั๊กอินอย่างเป็นทางการ **กิจกรรมสด** (`dev.zisla.live-activity` หมวดนักพัฒนา) **ปิดเป็นค่าเริ่มต้น** และต้องเปิดใช้ใน การตั้งค่า → ปลั๊กอิน ก่อนที่ซ็อกเก็ตหรือเซิร์ฟเวอร์ HTTP จะเริ่มทำงาน ส่วน HTTP JSON API แบบ loopback (`127.0.0.1`) ก็ **ปิดเป็นค่าเริ่มต้น** เช่นกัน และเปิดได้ใน การตั้งค่า → ปลั๊กอิน → กิจกรรมสด ทุกเส้นทาง (`GET /v1/live-activities`, `POST /v1/live-activities`, `PUT /v1/live-activities/<id>`, `DELETE /v1/live-activities/<id>`) ต้องใช้ `Authorization: Bearer <token>` เทียบแบบ constant-time กับโทเคนสิทธิ์ `0600` ที่หมุนเวียนได้ใน `~/Library/Application Support/zisla/live-activity.token` ตรวจสอบส่วนหัว `Host` จำกัดขนาดข้อมูล 16 KiB (`413` สำหรับ chunked/เกินขนาด) และจำกัดจำนวนการเชื่อมต่อพร้อมกันและอัตราคำขอ

## `response-poll` / `response-wait` / `response-clear`

ตัวเลือก “อนุมัติและตอบกลับด่วน AI ในไอแลนด์” (การตั้งค่า → AI) ปิดเป็นค่าเริ่มต้น เมื่อเปิดใช้ แถวงาน AI ที่รออยู่ (`blocked`) จะแสดงปุ่มอนุญาต ปฏิเสธ และตอบกลับด่วนเพื่อจัดคิวคำตอบแบบมีโครงสร้างในเครื่องสำหรับ `zislactl` hook โดยไม่อ่านพรอมต์หรือเนื้อหาคำตอบ

```text
zislactl response-poll [--id <id>] [--provider <provider>] [--since <Unix seconds>] [--consume]
zislactl response-wait (--id <id> | --provider <provider>) [--timeout <1-3600>] [--since <Unix seconds>]
zislactl response-clear [--id <id>] [--provider <provider>]
```

คำตอบถูกเก็บใน SQLite (`task_responses` สูงสุด 256 รายการล่าสุด) และพิมพ์เป็น JSON Lines โดยมี `createdAt` เป็นวินาที Unix, `decision` เป็น `allow|deny|reply` และ `message` ทางเลือกไม่เกิน 4096 ไบต์ `--consume` จะลบรายการที่อ่านแบบอะตอมิก ส่วน `response-wait` จะคืนรหัสออก `75` เมื่อหมดเวลา

```bash
zislactl update --id build-42 --provider gemini --title "Deploy" --status blocked
zislactl response-wait --id build-42 --timeout 120
zislactl response-wait --provider cursor --timeout 120
```

## รหัสออก

| รหัส | ความหมาย |
| --- | --- |
| `0` | สำเร็จ |
| `64` | อาร์กิวเมนต์/คำสั่งย่อยผิด |
| `65` | ข้อมูลผิด งานไม่มี หรือฐานเสีย |
| `70` | ระบบไฟล์หรือการรันผิด |
| `75` | หมดเวลารอคำตอบของงานในไอแลนด์ |
