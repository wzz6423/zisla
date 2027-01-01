# Thiết kế kiến trúc và hiệu năng

[English](../../../../../mac/Docs/architecture.md) | [简体中文](../../../../../mac/Docs/architecture.zh-CN.md) | **Tiếng Việt** | [Ngôn ngữ khác](../../../README.md)

## Kích hoạt ở mép trên

Trạng thái ẩn không có cửa sổ trong suốt. `PointerEdgeMonitor` cài bộ theo dõi `NSEvent` toàn cục/cục bộ cho chuột di chuyển và kéo; `ScreenLayoutEngine` dùng hình học để xác định con trỏ vào vùng 6 px ở giữa trên mỗi màn hình.

Mỗi màn có định danh ổn định ghép `NSScreenNumber` với `CGDirectDisplayID`. Bố cục neo ở `screen.frame.maxY` nên hỗ trợ tọa độ âm, màn xếp dọc và màn ngoài không khuyết.

Khi kết nối nhiều màn hình, Cài đặt → Chung → Chế độ màn hình cho phép chọn chế độ Dynamic Island (vị trí camera hoặc tùy chỉnh), chế độ phần khuyết hoặc ẩn riêng từng màn hình. Với một màn hình, mục này được ẩn và dùng giao diện chung; kết nối lại sẽ khôi phục cấu hình đã lưu của từng màn hình. Việc mở rộng, thao tác nhanh, ghi âm và thông báo tạm thời chỉ thay thế đảo trên màn hình tương ứng. Bạn có thể chọn riêng màn hình hiển thị thông báo hoạt động. Chọn riêng màu đen, kính mờ hoặc Liquid Glass cho đảo thu gọn trên mỗi màn hình có hiển thị đảo. Màn hình chưa chọn vật liệu riêng sẽ dùng vật liệu chung.

Trong Cài đặt → Thông báo và chăm sóc, bật «Hiện đảo khi không có hoạt động» để hiện đảo với vật liệu thu gọn đã chọn ở chế độ phần khuyết hoặc vị trí camera khi không có hoạt động. Tắt tùy chọn để ẩn đảo ở trạng thái này. Đảo ở vị trí tùy chỉnh vẫn hiển thị. Khi các màn hình dùng chế độ khác nhau, mục cài đặt sẽ nêu tên màn hình được áp dụng.

“Đảo nổi khi thu gọn” mặc định tắt. Ở phần khuyết hoặc vị trí camera, thông báo tạm thời, hạn mức và tiến độ tải xuống xuất hiện trong các viên nang ở hai bên. Mỗi bên có tối đa một viên nang. Tắt tiếng micrô là thông báo tạm thời theo mức ưu tiên của lời nhắc tạm thời và tự động thu lại sau thời lượng phản hồi hiện có. Thiết bị đang tắt tiếng không có biểu tượng thường trực. Tất cả viên nang có cùng chiều cao với viên nang tắt tiếng. Tác vụ AI chạy lâu và nội dung đa phương tiện vẫn ở đảo chính. Cả hai kiểu hiển thị hạn mức đều đặt biểu tượng của nhà cung cấp ở tâm vòng tròn. Kiểu gọn chỉ hiện vòng tròn và biểu tượng; kiểu chi tiết hiện thêm số liệu. Chiều rộng của viên nang chi tiết thay đổi theo nội dung. Thú cưng dịch ra ngoài ở bên đang đứng. Trong hiệu ứng kiểu iPhone, viên nang kéo ra khỏi đảo chính. Phần nối giãn ra, dày ở phía đảo chính và thuôn mỏng về phía viên nang, đối xứng ở hai bên, rồi thắt lại và đứt. Khi đứng yên, viên nang tách hẳn khỏi đảo chính. Khi viên nang biến mất, chuyển động diễn ra theo chiều ngược lại để nhập vào đảo chính. Các viên nang vẫn hiển thị trong ảnh chụp màn hình. Tất cả đảo nổi và phần nối tạm thời dùng chất liệu thu gọn đã chọn — đen, kính mờ hoặc Liquid Glass — bao gồm lựa chọn riêng cho từng màn hình.

Trong bản dựng gỡ lỗi, `ZISLA_DEBUG_COLLAPSED_BUBBLES=1 make run` chèn hoạt động AI, hạn mức và tải xuống mô phỏng. Dùng `ZISLA_DEBUG_COLLAPSED_BUBBLES=detailed make update` để xem số liệu hạn mức chi tiết. `make run` và `make update` chỉ truyền biến môi trường này cho bản dựng gỡ lỗi. Dùng `ZISLA_DEBUG_COLLAPSED_BUBBLES_LOOP=1 make update` để lặp lại cùng đường chuyển động vào và ra, có tạm dừng giữa các giai đoạn. Có thể kết hợp với `ZISLA_DEBUG_COLLAPSED_BUBBLES=detailed` để hiện số liệu hạn mức. Hiệu ứng này không thay đổi cài đặt Giảm chuyển động của macOS.

Chạy `ZISLA_DEBUG_DOWNLOAD_PROGRESS=1 make update` để xem trước quá trình tải xuống mô phỏng ở chế độ tai thỏ hoặc tại vị trí camera. Đường tiến trình bắt đầu từ bên trái và chạy một vòng theo chiều kim đồng hồ trong 4 giây. Đường viền khép kín trong 1 giây rồi chu kỳ lặp lại. Chạy `make update` để kết thúc chế độ xem trước.

Chạy `ZISLA_DEBUG_GLIDE_CURSOR=1 make update` để giữ con trỏ thực thi của Glider ở giữa màn hình chính khi nhàn rỗi trong bản dựng gỡ lỗi (khi chạy tác vụ, con trỏ sẽ hoạt động bình thường trở lại). Chạy `make update` để kết thúc chế độ xem trước.

## Cửa sổ

Kết nối tai nghe mới thay thế thông báo kết nối đang chờ. Một thông báo không chiếm cả hai viên nang hai bên.

Đảo chính giữ một `.borderless + .nonactivatingPanel`:

- Dùng mức `.statusBar` không che màn khóa hoặc menu hệ thống.
- `.canJoinAllSpaces + .fullScreenAuxiliary` hỗ trợ Spaces và ứng dụng toàn màn hình thông thường.
- Mở khi trỏ không gọi `NSApp.activate`, không lấy tiêu điểm hiện tại.
- Ẩn dùng `orderOut`, không chiếm thanh menu bởi cửa sổ trong suốt.

Bảng thông báo trái/phải tạo khi cần và ẩn ngay khi hết hàng.

Thẻ dùng bảng điều khiển không kích hoạt ứng dụng. Theo mặc định, thẻ nằm trên biểu tượng màn hình nền và dưới các cửa sổ thông thường. Zisla lưu mục ghim trong desktop-pins thuộc thư mục hỗ trợ ứng dụng. Thẻ kệ tạm, ghi chú và lịch tham chiếu mục gốc. Thẻ clipboard lưu bản sao cục bộ.

Bảng lệnh dùng một bảng riêng, không kích hoạt ứng dụng. Khi người dùng mở bảng, bảng nhận điều khiển từ bàn phím. Khi bật tích hợp, bảng truyền UUID đã chọn đến `/usr/bin/shortcuts` dưới dạng một đối số riêng. Zisla ghi lại bảng lệnh trong ảnh của các màn hình và đóng cửa sổ bảng lệnh trước khi hiện giao diện chọn vùng chụp.

`SystemNotificationMirror` (tắt theo mặc định) gắn `AXObserver` theo sự kiện đã gộp vào `com.apple.notificationcenterui` chỉ khi quyền Trợ năng đã được cấp, bỏ qua lịch sử thanh bên và cửa sổ tiện ích, làm sạch văn bản, loại trừ thông báo của Zisla và đưa biểu ngữ trực tiếp vào `SideNoticeQueue` để hiển thị qua `SideNoticePresenter` và `CompactStatusBarView` (nhấn để mở ứng dụng nguồn, `×` để đóng). Ngoài ra, `MirroredNotificationInbox` giữ thông báo trên trang Trang chủ khi mở rộng trong 30 phút (tạm dừng khi đang mở), hỗ trợ xếp chồng/mở rộng theo nguồn và nút xóa tất cả trên thanh công cụ Trang chủ.

## Chuyển qua mạng nội bộ

Kệ mở trình lắng nghe HTTP khi người dùng bắt đầu chia sẻ. Trình lắng nghe gắn với địa chỉ IPv4 Wi-Fi hoặc Ethernet và kiểm tra mạng con của bên nhận. URL ngẫu nhiên cho phép tải lại các mục đã chọn đến khi hết hạn. Mỗi lượt tải chỉ đóng kết nối của chính nó. Trình lắng nghe và bộ mô tả tệp được giải phóng khi liên kết hết hạn, khi hủy chia sẻ, khi có lỗi lắng nghe hoặc đọc tệp, hoặc khi thoát ứng dụng. Mục ZIP tạm thời bị xóa khỏi thư mục sau khi mở tệp.

## Trạng thái và đồng thời

Bạn có thể chọn riêng “Quốc tế” và “Trung Quốc” trên cùng một hàng của Qoder. Tiêu đề, ô nhập và các nút thao tác cho thông tin đăng nhập của từng trang web nằm trên một hàng. Khi cuộn, các hàng đã mở rộng thu nhỏ một chút ở cạnh trên và phóng to một chút ở cạnh dưới. Bật “Giảm chuyển động” để tắt hiệu ứng này.

- AppKit, trạng thái SwiftUI, điều khiển cửa sổ ở `MainActor`.
- Dọn dẹp loại trừ mục được bảo vệ khỏi xóa, tệp liên lạc như socket và thư mục không thể truy cập của tài khoản khác. Quyền truy cập toàn bộ ổ đĩa không gỡ các hạn chế này. Không làm rỗng đệ quy thư mục được bảo vệ; lỗi truy cập thực tế vẫn hiển thị.
- Trước khi thoát, ứng dụng lưu số liệu gõ phím và hoạt động bản tin hằng ngày mà không chờ thao tác dừng phần cứng bộ trộn bị kẹt. Tắt bộ trộn khi zisla vẫn mở vẫn khôi phục phát âm thanh trước khi kết thúc thao tác.
- Giám sát nền chỉ mở cảm biến nắp và tạo lớp hoạt ảnh khi hoạt ảnh nắp được bật; tắt tính năng hoặc tạm dừng phiên sẽ dừng thăm dò. Phát hiện phương tiện và bộ trộn ứng dụng dùng chung một bộ giám sát phát. Tiến trình âm thanh không hoạt động bỏ qua truy vấn PID micrô.
- Dọn dẹp ghi nhận mục đã xác nhận không còn mà không tăng số mục đã di chuyển hoặc số byte giải phóng. Thao tác chuyển vào Thùng rác bị ngắt chỉ thử lại một lần sau khi kiểm tra danh tính tệp gốc và điều kiện dọn dẹp. Lỗi quyền vẫn là lỗi.
- LaunchAgent debug bắt đầu bằng `make run` hoặc `make update`, khởi động lại sau khi thoát bất thường và giữ trạng thái dừng sau khi thoát thành công. `make stop` tiếp tục xóa tài nguyên chạy được quản lý.
- `CodexSessionActivityDetector` chỉ truy vấn mỗi tiến trình tổ tiên dùng chung một lần trong mỗi lượt quét. Kết quả không được giữ sang lượt tiếp theo để kiểm tra lại thay đổi của tiến trình.
- Sau lỗi truy cập tệp, quá trình dọn dẹp kiểm tra Quyền truy cập toàn bộ ổ đĩa hiện tại. Trợ lý chỉ mở khi quyền bị từ chối hoặc chưa được yêu cầu; quyền đã cấp và trạng thái không rõ giữ lại lỗi mà không yêu cầu lại.
- `AIStateMonitor` giải phóng các đối tượng Foundation tạm thời sau mỗi lượt chạy bộ phát hiện hoạt động, kể cả khi thất bại. Kết quả phát hiện và các đường dẫn theo dõi vẫn dùng được sau khi giải phóng.
- Tải, thời tiết và yêu cầu GitHub dùng actor.
- `VideoDownloadFaviconStore` chia sẻ yêu cầu đang chạy cho từng máy chủ đã chuẩn hóa. Hủy một bên đang chờ không hủy yêu cầu chung; khi hoàn tất, bản ghi yêu cầu được xóa, còn bộ nhớ đệm và thứ tự phương án dự phòng được giữ nguyên.
- `FocusModeStatusStore.Reader` dùng lại JSON đã phân tích khi định danh, kích thước, thời gian sửa nội dung và thay đổi trạng thái của tệp không đổi. Mỗi lần thăm dò vẫn kiểm tra hết hạn theo thời gian hiện tại. Trong quá trình thăm dò, trạng thái khả dụng chỉ được phát khi thay đổi, nên việc thăm dò không có thay đổi sẽ không làm mới giao diện ứng dụng.
- AI hook được theo dõi qua sự kiện hệ thống tệp thư mục. Mỗi nguồn phiên so thời gian sửa/kích thước tệp phiên hoặc hoạt động mới nhất, dùng lại bộ đệm phân tích nếu không đổi.
- Phát hiện chỉ đọc sự kiện có cấu trúc, dấu trạng thái cố định, siêu dữ liệu cần. Không đọc lời nhắc/đáp án; lỗi parser một nhà cung cấp không chặn khác.
- Khi theo dõi đồng thời Zed và Delta, ứng dụng chỉ truy vấn ngân sách chung một lần mỗi khi làm mới. Gemini và Claude/GPT của Antigravity có cửa sổ đặt lại và cảnh báo riêng. Hạn mức trò chuyện thông thường của Gemini App dùng Cookie web đã lưu của tài khoản Google đã chọn; Gemini CLI giữ nguồn OAuth cục bộ. Không ước tính hạn mức khi thiếu dữ liệu. “Cảnh báo hạn mức thấp” là thông báo tạm thời và tự động đóng. Để hạn mức luôn hiển thị, hãy bật “Thông tin hạn mức luôn hiển thị” trong Cài đặt → AI. Tùy chọn này có trên đảo ở vị trí tùy chỉnh, cũng như Chế độ phần khuyết hoặc Vị trí camera khi bật “Đảo nổi khi thu gọn”. Chế độ hiển thị liên tục vẫn bật khi tác vụ AI kết thúc. Bạn vẫn có thể bật tắt hạn mức khi thiếu thông tin xác thực. Trạng thái nhà cung cấp cho biết có cần đăng nhập hoặc dùng tài khoản liên kết để tính phí không. Cài ứng dụng hoặc CLI trước khi bật theo dõi. Lưu Cookie trang web trước khi bật hạn mức tương ứng. Theo dõi và hiển thị Gemini cùng Claude/GPT trong Antigravity vẫn tách biệt. Với Gemini App, lưu Cookie từ gemini.google.com/usage của bất kỳ tài khoản Google nào muốn theo dõi; Gemini CLI độc lập. Delta và Zed dùng chung ngân sách cho các mô hình do Zed lưu trữ. Trong mục “Zed / Delta”, hãy lưu Cookie từ dashboard.zed.dev cho tài khoản bạn dùng trong Delta. Cookie mới thay thế Cookie cũ và xác định tài khoản được theo dõi cho cả Zed và Delta. Khi tắt giám sát hạn mức, phần Cài đặt vẫn hiển thị trạng thái đăng nhập đã phát hiện. GPT và Codex dùng proxy trong Cài đặt → Mạng khi proxy được bật. Cursor hiển thị thành Grok Build và giữ nguyên cài đặt hiện có. Cài đặt hoặc cập nhật Antigravity CLI (agy) riêng với Gemini CLI. Xem hạn mức của agy trong mục Antigravity. Copilot CLI và Qoder có thể dùng phiên đăng nhập trên máy. Nhấp vào biểu tượng chìa khóa để cấp quyền truy cập cho tài khoản hoặc khu vực đã chọn. Antigravity.app được ưu tiên hơn Gemini.app khi cả hai cùng chạy và chỉ quay về Gemini.app hoặc CLI agy khi Antigravity.app không khả dụng. Hạn mức tháng bên thứ ba của Google AI Ultra đã đăng nhập hiển thị riêng là OpenCode · Gemini, Pi · Gemini, Hermes Agent · Gemini, omp · Gemini, OpenClaw · Gemini và fx · Gemini (biểu tượng chìa khóa để cấp quyền Keychain cho fx); Amp · Gemini chưa có endpoint cục bộ được xác minh. Các cuộc trò chuyện Antigravity đang chạy (conversation_summaries.db, gộp tác nhân con đang hoạt động về phiên gốc) và phiên OpenCode v2 (session_v2) được theo dõi trực tiếp từ cơ sở dữ liệu SQLite cục bộ chỉ đọc. Thiết lập tự động chuyển chế độ nguồn tại Cài đặt → Trạng thái hệ thống và dọn dẹp → Chế độ nguồn.
- Trễ thu gọn dùng `Task` hủy được và token thế hệ, không cho tác vụ cũ ẩn đảo đã mở lại.
- Ẩn không `TimelineView`, timer 60 Hz hoặc gửi hoạt ảnh liên tục.
- Tính năng khớp nội dung đã lưu của Thao tác nhanh (`ClipboardAssistantSavedContentMatcher`) chỉ chạy trễ khi không có bộ nhận dạng cụ thể hơn khớp trước, tra cứu Ghi chú nhanh và lịch sử bảng nhớ tạm SQLite theo thứ tự ưu tiên đã cấu hình đồng thời loại trừ trùng khớp tuyệt đối; quyền Tự động hóa hiện có được kiểm tra trước khi đọc nền Apple Notes để không bật hộp thoại hay mở ứng dụng, và `changeCount` của pasteboard chặn vòng lặp khi sao chép kết quả.

## Phát hiện đa phương tiện

MediaRemote cho tiêu đề, bìa, tiến độ và điều khiển. Thuộc tính đối tượng tiến trình Core Audio 14.4+ xác nhận luồng đầu ra đang chạy và ứng dụng nguồn dự phòng khi thiếu metadata. Danh sách/trạng thái dùng lắng nghe thuộc tính cùng xác minh định kỳ có giới hạn; không thu nội dung âm thanh, không xin Screen Recording/Accessibility. Nguồn tạm dừng/dừng/tắt tiếng không giữ ở vùng media. Các bộ lắng nghe Core Audio cho danh sách tiến trình và đầu ra được đăng ký và gỡ bỏ tuần tự ngoài luồng chính, đồng thời loại bỏ kết quả từ các phiên đã cũ. Ở trạng thái thu gọn, chế độ chi tiết tự động quay về chế độ gọn khi không có lời đồng bộ hoặc khi phát video. Khi siêu dữ liệu MediaRemote toàn cục bị thiếu hoặc trỏ sang ứng dụng khác, zisla truy vấn ứng dụng âm thanh đang hoạt động theo ID gói để hiển thị tiêu đề nội dung đang phát trước khi quay về tên ứng dụng.

## Ghi và trộn ứng dụng

Ghi màn hình/trộn âm tách khỏi phát hiện metadata. Ghi xin Screen Recording và micrô/camera bật, lưu nguồn tại máy, quản lý dự án trong thư mục ghi chọn. Trộn dùng Core Audio tap macOS 14.4+ và cần System Audio Recording.

Máy nhắc chữ khi ghi hình lưu kịch bản riêng trên máy. Bộ lọc ScreenCaptureKit chỉ thêm ID cửa sổ của bảng khi người dùng bật tùy chọn cho lần ghi này. Chế độ ghi cửa sổ chỉ ghi cửa sổ đã chọn.

Xuất GIF một rãnh và nhiều rãnh dùng `RecordingExportFrameProviding` để đọc và tổng hợp khung hình. `RecordingExportGIFWriter` dùng chung vòng lặp khung hình, báo tiến độ và kết thúc ghi; quy tắc đầu ra và lưu giữ nguyên. Nén GIF dùng bảng tra cứu cố định 32 KiB cho các mã giới hạn ở 12 bit, đồng thời giữ nguyên bảng màu, thời gian và các bước kiểm tra hủy.

Xuất MP4 vẫn hoàn tất khi âm thanh kết thúc trước video, giữ nguyên toàn bộ thời lượng đã chỉnh sửa và các khoảng im lặng.

Để thay HUD âm lượng và độ sáng, cần quyền Giám sát đầu vào và Trợ năng. Chỉ báo bàn phím dùng quyền Giám sát đầu vào. Bộ trộn theo ứng dụng dùng quyền Ghi âm thanh hệ thống. Xem trạng thái quyền và mở Cài đặt hệ thống từ Cài đặt → Quyền. Thông báo sử dụng camera và micrô xuất hiện trên đảo khi thu gọn. Thông báo chỉ đọc trạng thái hoạt động. Micrô đỏ có gạch chéo xác nhận đầu vào mặc định đã tắt tiếng. Khi mở bộ trộn và bật điều khiển tắt tiếng micrô, quyền micrô đã cấp cho phép hiển thị thang âm lượng ngang sáng theo độ lớn giọng nói, với các vạch chưa đạt vẫn màu xám. Thu âm dừng khi đóng trang, tắt điều khiển, tắt tiếng micrô, khóa màn hình hoặc thu hồi quyền. Âm thanh không được lưu. Thang âm lượng lấp đầy chiều rộng còn trống của hàng bằng các vạch mảnh. Dùng biểu tượng micrô để bật hoặc tắt tiếng. Thông báo sử dụng micrô chỉ hiển thị biểu tượng màu trắng bên trái và “Đang sử dụng” bên phải, không có nút đóng. Trạng thái hoạt động bị gián đoạn trong chốc lát sẽ không làm thông báo xuất hiện lại. Khi đảo đang mở rộng, xác nhận tắt hoặc bật tiếng micrô xuất hiện bên trong đảo. Chỉ báo micrô hiển thị trạng thái đầu vào: tắt khi bị tắt tiếng và bật khi được bật tiếng trở lại.

Khi ứng dụng khác dùng micrô lúc micrô đang tắt tiếng, đảo sẽ hiển thị trạng thái tắt tiếng trong chốc lát.

## Vật liệu

Trong Cài đặt → Chung → Kiểu Dynamic Island, “Phong cách Dynamic Island” có “Mô phỏng vật thật” hoặc “Phẳng” (mặc định); kiểu mô phỏng vật thật có bộ hẹn giờ cơ học với trống kim loại có vạch chia và kim chỉ cố định, đặt thời lượng bằng cách kéo hoặc cuộn, đồng thời giữ dáng nút gọn gàng với lớp bóng kính nhẹ, ánh sáng dịu khi di chuột hoặc bật và hiệu ứng lõm khi nhấn; điểm sáng được tiết chế. Không thể đổi thời lượng bằng trống khi bộ hẹn giờ đang chạy hoặc tạm dừng. “Làm sạch Màn hình” lan màu đen từ điểm nhấp ra toàn màn hình (đen ngay khi bật Giảm chuyển động); “Giữ Sáng” mô phỏng vật thật giữ mặt trời và chữ bên trái cùng dòng sáng vàng dịu bên phải, chỉ chảy nhẹ liên tục khi bật và đứng yên khi bật Giảm chuyển động. Trong Hộp công cụ kiểu skeuomorphic, biểu tượng dọn màn hình, dọn bàn phím, dọn tệp và Thùng rác có màu trắng tinh khi nghỉ. Phần bên trong biểu tượng màn hình, bàn phím và Thùng rác vẫn trong suốt cho đến khi rê chuột, kích hoạt hoặc bắt đầu hoạt ảnh.

macOS 26 một lớp SwiftUI `glassEffect`, 14/15 một lớp `NSVisualEffectView`. Reduce Transparency đổi nền đục, không chồng nhiều blur/vật liệu.

Đảo mở rộng và các bề mặt kính dùng chung (như Bảng lệnh và Tác vụ nhanh) tuân theo Cài đặt → Chung → Giao diện ở cả chế độ Liquid Glass và Kính Mờ: chế độ Sáng chuyển dần xuống phần đáy trong mờ hơi trắng sáng hơn, còn chế độ Tối chuyển dần xuống màu xám khói (giữ dải chuyển màu đục tương ứng khi bật Giảm độ trong suốt).

Nhấp đúp vào nội dung của một mục trong lịch sử bảng nhớ tạm để sao chép; dấu kiểm hiện nhanh trên dòng đó. Bàn di chuột Force Touch cũng có thể tạo phản hồi xúc giác nhẹ. Thêm hoặc bỏ yêu thích sẽ hiện xác nhận ngắn ở phía trên, kể cả khi mục yêu thích cuối cùng biến mất. Ghi chú nhanh dùng hiệu ứng chọn kính di chuyển giống thanh bên Cài đặt. Nút thao tác phẳng hiện nền và thu nhỏ khi nhấn; phần trăm âm lượng không tắt tiếng trong bộ trộn dùng chữ có độ tương phản cao hơn. Bộ lọc bảng nhớ tạm nằm giữa thanh tiêu đề. Trong chế độ Liquid Glass, thao tác kéo có hiệu ứng khúc xạ màu giống Cài đặt. Trang hiện ngay khi đảo mở rộng, còn chuyển mô-đun vẫn giữ hiệu ứng trượt và mờ dần. Trên bảng pin, dải màu chuyển động nhẹ nhàng theo hướng truyền điện. Khi bật Giảm chuyển động, dòng đứng yên nhưng số liệu vẫn cập nhật và nút giữ nền nhấn mà không đổi kích thước. Nếu tra tên địa điểm thất bại sau khi lấy vị trí, thời tiết giữ tọa độ; hủy vẫn dừng yêu cầu. Khi tải thêm lịch sử, thanh cuộn nằm trên danh sách mà không chừa cột trống. Khi chuyển trang, danh sách trở về đầu. Khi xóa một mục, mục đó mờ dần; khi bật Giảm chuyển động, mục đó biến mất ngay.

## Giới hạn an toàn tải

Swift gọi `yt-dlp` qua `Process.executableURL` và mảng tham số; URL luôn là argv riêng sau `--`. Tắt cấu hình runtime/plugin/exec, rút ống đầu ra đồng thời, phân tích tiến độ qua dấu JSON.

Chỉ thành công khi exit 0, đường ra tồn tại, đường giải quyết vẫn trong thư mục được phép. Mỗi tác vụ chỉ dọn thư mục tạm tên UUID của mình.

## Kiểm tra và tải cập nhật

Kênh chọn tra quốc gia đầu ra công khai mỗi lần chạy, rồi Sparkle lấy appcast đã ký cho bản cài, tải ZIP qua HTTPS, xác minh chữ ký EdDSA của kho/feed trước giải nén, thay ứng dụng và mở lại. `CN` bắt đầu Gitee (`update-release` cho Release, `preview` cho Preview), thử feed GitHub cùng kênh một lần; khác GitHub rồi Gitee một lần. Lỗi tra vẫn Gitee trước; feed trỏ ZIP đã ký trên host của nó. Phát hành appcast mỗi kiến trúc bên cạnh `appcast.xml` chung; bản đơn yêu cầu slice mình (x86_64 phiên dịch yêu cầu `arm64`), không đổi sang universal. Universal đếm slice executable mình, giữ `appcast.xml`, cũng phục vụ bản trước khi có cập nhật kiến trúc. Đổi cài đặt tác động tự động/thủ công, reset chu kỳ Sparkle tiếp. Khóa công khai nhúng không có tài khoản; khóa riêng ở macOS Keychain người duy trì hoặc tệp riêng được bảo vệ.
