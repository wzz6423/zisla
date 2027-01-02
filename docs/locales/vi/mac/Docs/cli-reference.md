# Tham chiếu tích hợp `zislactl`

[English](../../../../../mac/Docs/cli-reference.md) | [简体中文](../../../../../mac/Docs/cli-reference.zh-CN.md) | **Tiếng Việt** | [Ngôn ngữ khác](../../../README.md)

`zislactl` là giao thức trạng thái cục bộ dùng chung cho công cụ AI, tập lệnh và tác vụ CI tích hợp với zisla. Giao thức ghi trạng thái tác vụ, mức sử dụng và thông báo dưới dạng dữ liệu có cấu trúc, lưu trong giao dịch SQLite để tránh trạng thái ghi dở. Tài liệu này quy định nhà cung cấp, lệnh và giới hạn trường ổn định.

## Nguyên tắc thiết kế

- Trạng thái được ghi cục bộ; không tải lên lời nhắc, nội dung câu trả lời hoặc thông tin đăng nhập.
- Cập nhật cùng ID tác vụ có tính lũy đẳng; trình đọc thấy trạng thái cơ sở dữ liệu đã commit đầy đủ.
- Tên nhà cung cấp chấp nhận bí danh tương thích nhưng được lưu bằng giá trị chuẩn.

## Lưu trữ cục bộ và phạm vi JSON

Tác vụ, mức sử dụng và thông báo nằm trong `~/Library/Application Support/zisla/ai-state.sqlite`. Việc ghi dùng giao dịch SQLite; giao thức hiện tại không ghi `ai-state.json`. Xóa tác vụ vẫn giữ lịch sử sử dụng.

`zislactl` nhận tùy chọn dòng lệnh được mô tả, còn `list` in văn bản theo dòng. Tích hợp và cấu hình vẫn dùng JSON có cấu trúc, gồm đầu vào phiên JSON/JSONL của công cụ bên ngoài và mã hóa/giải mã cài đặt theo quy tắc phân tích riêng. Bản thân CLI dùng tham số dòng lệnh, đầu ra văn bản và lưu trữ SQLite.

## Nhà cung cấp

| Giá trị | Bí danh |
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

WorkBuddy và WorkBuddy AI là hai sản phẩm cho thị trường nội địa/quốc tế, không phải bản cũ/mới của một ứng dụng. Nhà cung cấp chuẩn, kho dữ liệu, biểu tượng và liên kết sâu phải riêng biệt. Bản ghi WorkBuddy cũ dùng `harness` vẫn đọc được; nhà cung cấp này không được đổi tên hay chuyển toàn cục. ID thông báo WorkBuddy có ranh giới nhà cung cấp/tác vụ rõ ràng (`ai-active-workbuddy:<id>` hoặc `ai-active-workbuddy-ai:<id>`), nên tác vụ WorkBuddy thủ công có ID bắt đầu `ai-` không bị nhầm thành WorkBuddy AI.

Mục theo dõi AI hiển thị các bot Rakazo Desktop đang chạy. Zisla đọc siêu dữ liệu token đã lưu từ cơ sở dữ liệu PostgreSQL của bản cài đặt gốc tại `~/Library/Application Support/Rakazo/stack` kể cả khi đóng ứng dụng. Mức sử dụng được tính vào `pi`, bao gồm đọc và ghi bộ nhớ đệm, và tính số token đã đo được ngay cả khi chi phí là ước tính. Grok Build: đọc `turn_completed` từ `~/.grok/sessions/**/updates.jsonl` theo từng lượt và vẫn hỗ trợ báo cáo tích lũy cũ. Ngày và mô hình gốc được giữ nguyên, không tính trùng khi quét lại hoặc khởi động lại.

### Phát hiện tự động Delta, Orca, WorkBuddy và WorkBuddy AI

- Delta đọc siêu dữ liệu luồng hội thoại đã lập chỉ mục từ `Library/Application Support/Delta/user_*/data.sqlite` và cơ sở gốc cũ. Luồng lưu trữ, nhàn rỗi hoặc lỗi thời bị loại. Số sử dụng đến từ sổ `app_model_usage_daily` của Delta, gồm đọc và ghi bộ đệm. Phiên bản không có sổ này không báo sử dụng tự động, không đoán số từ hội thoại.
- Orca đọc ảnh chụp trạng thái `agent-hooks/last-status.json` và trạng thái lượt hội thoại có cấu trúc hiện tại từ `agent-session-journal.db`, gồm thư mục hồ sơ và bản ghi lượt v1/v2/v3. Dùng phiên bản sửa cao nhất và thứ tự lượt ban đầu. Loại phiên hoàn thành, hết hạn, từ xa và chỉ có định danh. Đường dẫn bản chép đáng tin cậy và thư mục tài khoản Claude/Codex được ghim cũng đóng góp token. Mẫu giữ nhà cung cấp CLI gốc và ID sự kiện, nên trình phát hiện CLI thông thường không đếm lại. Bộ đệm sử dụng toàn máy của Orca chủ động không được nhập thêm.
- WorkBuddy đọc `~/.workbuddy/workbuddy.db` của riêng nó, dùng nhà cung cấp `workbuddy`, biểu tượng WorkBuddy và `workbuddy://chat/<id>`. Không kiểm tra kho WorkBuddy AI.
- WorkBuddy AI đọc trạng thái, tiêu đề, mô hình và thời gian phiên từ `~/.workbuddy-ai/workbuddy.db`, độc lập với `~/.workbuddy/workbuddy.db`. Loại phiên xong, xóa và cũ; giá trị mới hơn giữa `updated_at` và `last_activity_at` giữ phiên chạy lâu hiển thị. Tác vụ dùng `workbuddy-ai`, biểu tượng WorkBuddy AI và `workbuddy-ai://chat/<id>`. Tích hợp chỉ phát hiện phiên: `session_usage.used` là mức chiếm ngữ cảnh, tín dụng không phải USD/token, nên không nhập hai loại này như token tính phí. Có thể báo số thủ công bằng `zislactl usage`.
- Mọi tích hợp chỉ đọc và thực hiện trong khả năng dữ liệu cho phép; kho thiếu/không tương thích trả về không có dữ liệu. Không truy vấn nội dung luồng Delta được sao chép hoặc nội dung thông điệp trong nhật ký Orca. Dùng `zislactl usage` cho công cụ/phiên bản không công bố số sử dụng đã ghi.

## Cú pháp tùy chọn

- Viết `--key value` hoặc `--key=value`. Mỗi tùy chọn chỉ xuất hiện một lần trong lệnh; lặp là lỗi sử dụng với mã thoát 64.
- Giá trị có thể bắt đầu `--`, như `--detail --verbose`. Ngoại lệ là cờ của cùng lệnh: `--failed` với `finish`, `--queued` với `update` không bị nhận làm giá trị. Vì vậy biến trống không có dấu nháy trong `--detail $DETAIL --failed` vẫn đánh dấu thất bại. Truyền giá trị ký tự đó bằng `--detail=--failed`.
- `--failed` và `--queued` là cờ. Đứng riêng nghĩa là true; `--failed=false` hoặc `--failed false` và dạng tương ứng queued tắt cờ. Giá trị khác gây lỗi sử dụng.

## `update`

Tạo hoặc thay tác vụ có cùng `id`.

```text
zislactl update --id <id> --provider <provider> --title <title>
  [--progress <0-100>] [--detail <text>] [--pid <process PID>]
  [--status <running|queued|blocked|error>] [--queued]
```

- Bỏ `--progress` thì giao diện hiện tiến độ không xác định.
- `--pid` tùy chọn, chỉ truyền khi biết tiến trình của tác vụ.
- `--status` báo rõ đang chạy, xếp hàng, chờ hành động người dùng hoặc lỗi khi chạy.
- `--queued` là bí danh `--status queued`; không chỉ định trạng thái thì tác vụ đang chạy. `--status` rõ ràng ưu tiên hơn `--queued`.

## `finish`

```text
zislactl finish --id <id> [--failed] [--detail <text>]
```

Tác vụ thành công được đặt 100%; thất bại giữ tiến độ cuối.

## `remove`

```text
zislactl remove --id <id>
```

Thoát với mã 65 khi không có tác vụ.

## `clear`

```text
zislactl clear
```

Xóa tác vụ nhưng giữ lịch sử sử dụng và thông báo.

## `list`

```text
zislactl list
```

In trạng thái, nhà cung cấp, tiêu đề và phần trăm hiện tại, mỗi tác vụ một dòng.

## `usage`

```text
zislactl usage --provider <provider>
  --input-tokens <n> --output-tokens <n>
  [--cost <USD>] [--model <model>] [--timestamp <Unix seconds>]
```

Mức sử dụng cung cấp dữ liệu biểu đồ 12 giờ và bản đồ nhiệt 7x24.

## `notify`

```text
zislactl notify --title <title>
  [--detail <text>]
  [--kind <info|success|warning|error>]
  [--side <left|right>]
```

Thông báo xuất hiện từ bên được chọn và tạm ngừng tự đóng khi con trỏ ở trên.

## `message`

Gửi một thông báo đến hai bên đảo: trái hiện biểu tượng ứng dụng và người gửi, phải cuộn nội dung.

```text
zislactl message --app <app> --sender <sender> --content <content>
  [--app-bundle-id <bundle id>]
```

Ví dụ:

```bash
zislactl message \
  --app "Messages" \
  --sender "Alice" \
  --content "Meet in the conference room at 7 PM" \
  --app-bundle-id com.apple.MobileSMS
```

- `--app`, `--sender`, `--content` bắt buộc; `--app-bundle-id` tùy chọn để xác định biểu tượng ứng dụng cài.
- Xuống dòng và khoảng trắng thừa được gộp; nội dung cắt khoảng 48 ký tự rồi thêm dấu ba chấm.
- Một giao dịch SQLite lưu cả hai `IslandNotice`, không thay hành vi `notify`.

## `card-update` / `card-list` / `card-remove`

Thẻ trạng thái gửi qua zislactl hiển thị trực tiếp trên Trang chủ của đảo, kèm thao tác nhanh tùy chọn.

```text
zislactl card-update --id <id> --title <title> --value <value>
  [--status <text>] [--ttl <1-604800 seconds>]
  [--open-https <URL> | --copy-ssh-target <[user@]host> |
   --copy-ssh-command <[user@]host> | --stop-tcp-port <1-65535>]
zislactl card-list
zislactl card-remove --id <id>
```

Mỗi lần cập nhật thay thế toàn bộ trường của cùng ID. ID bắt đầu bằng chữ cái hoặc chữ số ASCII, có thể chứa `.`, `_` hoặc `-` và dài tối đa 64 byte. Tiêu đề và giá trị là văn bản một dòng, mỗi mục dài tối đa 256 byte. Trạng thái tùy chọn dài tối đa 128 byte. Có thể dùng tối đa 32 thẻ còn hiệu lực. `--ttl` đặt thời hạn từ lúc cập nhật bằng số giây nguyên. Nếu bỏ qua, thẻ vẫn hiển thị đến khi bị xóa. `card-list` in một đối tượng JSON cho mỗi thẻ còn hiệu lực. Nếu có, `expiresAt` dùng giây Unix. `card-remove` trả về 65 khi không tìm thấy ID.

Mỗi thẻ hỗ trợ một thao tác tùy chọn. Nhấn nút để mở liên kết HTTPS trong trình duyệt mặc định hoặc sao chép `[user@]host` hay `ssh [user@]host` vào bảng nhớ tạm. Thao tác TCP hiển thị tiến trình và yêu cầu xác nhận. Zisla chỉ gửi `SIGTERM` khi xác minh có đúng một tiến trình đang lắng nghe, thuộc tài khoản của bạn và vẫn có cùng thông tin định danh. Chạy `zislactl` trên máy Mac đang chạy Zisla.

Ví dụ hiển thị lượt kiểm tra PR GitHub còn chờ. Thay OWNER và REPO bằng chủ sở hữu và tên kho lưu trữ.

```bash
zislactl card-update --id github-pr-53 --title "GitHub PR #53" \
  --value "2/3" --status "Checks pending" --ttl 600 \
  --open-https https://github.com/OWNER/REPO/pull/53/checks
```

## `live-activity` (SDK Hoạt động trực tiếp cục bộ)

Hoạt động trực tiếp sử dụng lược đồ JSON có phiên bản `schemaVersion: 1` (tối đa 16 KiB mỗi yêu cầu, tối đa 32 bản ghi đang hoạt động) và hiển thị trên thẻ Trang chủ của đảo, với tùy chọn hiển thị trên đảo thu gọn (`--show-in-collapsed`).

```text
zislactl live-activity push|update --id <id> --source <source> --title <title> --value <value>
  [--subtitle <text>] [--symbol <SF Symbol>] [--progress <0-1>]
  [--tone <neutral|info|success|warning|error>] [--ttl <1-604800>]
  [--priority <-1000..1000>] [--show-in-collapsed] [--action-url <URL>]
zislactl live-activity remove --id <id>
zislactl live-activity list
```

- `zislactl` kết nối trước tới `~/Library/Application Support/zisla/live-activity.sock` (quyền `0600`, chống liên kết tượng trưng) và chuyển về SQLite khi Zisla không chạy. `zislactl` được tích hợp tại `Contents/Helpers/zislactl`: gọi từ `zisla-debug.app` tự động trỏ tới `~/Library/Application Support/zisla-debug/`; đặt `ZISLA_DEBUG=1` khi dùng tệp thực thi độc lập.
- `push` tạo hoặc thay thế hoạt động; `update` cập nhật ID hiện có (mã thoát `65` nếu không tồn tại); `remove` xóa ID hiện có (mã thoát `65` nếu không tồn tại); `list` in JSON Lines theo mức độ ưu tiên và thời gian.
- `actionURL` chỉ cho phép `https`, `http` hoặc các tuyến `zisla://` hợp lệ (`home`, `dashboard`, `settings`, `plugins`, `module`, `open`) không chứa thông tin xác thực, dấu gạch chéo ngược, khoảng trắng, traversal hay ký tự điều khiển.
- Phần bổ trợ chính thức **Hoạt động trực tiếp** (`dev.zisla.live-activity`, danh mục Lập trình) **mặc định tắt** và cần bật trong Cài đặt → Phần bổ trợ trước khi socket hoặc máy chủ HTTP khởi chạy. API HTTP JSON loopback (`127.0.0.1`) tùy chọn cũng **mặc định tắt** và có thể bật trong Cài đặt → Phần bổ trợ → Hoạt động trực tiếp. Mọi tuyến (`GET /v1/live-activities`, `POST /v1/live-activities`, `PUT /v1/live-activities/<id>`, `DELETE /v1/live-activities/<id>`) yêu cầu `Authorization: Bearer <token>` so sánh hằng thời gian với mã `0600` có thể đổi tại `~/Library/Application Support/zisla/live-activity.token`, kiểm tra header `Host`, giới hạn tải trọng 16 KiB (`413` cho chunked/quá cỡ) và áp dụng giới hạn đồng thời cùng tần suất.

## `response-poll` / `response-wait` / `response-clear`

Tùy chọn “Phê duyệt và trả lời nhanh AI trong đảo” (Cài đặt → AI) tắt theo mặc định. Khi bật, dòng tác vụ AI đang chờ (`blocked`) hiển thị nút Cho phép, Từ chối và trả lời nhanh để xếp phản hồi có cấu trúc cục bộ cho hook `zislactl` mà không đọc prompt hay nội dung trả lời.

```text
zislactl response-poll [--id <id>] [--provider <provider>] [--since <Unix seconds>] [--consume]
zislactl response-wait (--id <id> | --provider <provider>) [--timeout <1-3600>] [--since <Unix seconds>]
zislactl response-clear [--id <id>] [--provider <provider>]
```

Phản hồi được lưu trong SQLite (`task_responses`, giữ tối đa 256 dòng mới nhất) và in ra dạng JSON Lines với `createdAt` tính bằng giây Unix, `decision` là `allow|deny|reply`, và `message` tùy chọn tối đa 4096 byte. `--consume` xóa nguyên tử các dòng đã trả về; `response-wait` thoát với mã `75` khi hết thời gian chờ.

```bash
zislactl update --id build-42 --provider gemini --title "Deploy" --status blocked
zislactl response-wait --id build-42 --timeout 120
zislactl response-wait --provider cursor --timeout 120
```

## Mã thoát

| Mã | Ý nghĩa |
| --- | --- |
| `0` | Thành công |
| `64` | Tham số hoặc lệnh con không hợp lệ |
| `65` | Lỗi dữ liệu, tác vụ thiếu hoặc cơ sở dữ liệu hỏng |
| `70` | Lỗi hệ thống tệp hoặc lỗi thực thi khác |
| `75` | Hết thời gian chờ phản hồi tác vụ trong đảo |
