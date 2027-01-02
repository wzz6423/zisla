# zisla cho macOS

Tác vụ ảnh, PDF và âm thanh hiển thị hoạt ảnh theo thao tác: ổ khóa đóng khi mã hóa, con dấu cho hình mờ, nội dung thu nhỏ khi nén và dạng sóng thay đổi khi chỉnh sửa âm thanh. Bộ đếm tiến độ vẫn hiển thị. Giảm chuyển động giữ hình minh họa đứng yên. Chạy `ZISLA_DEBUG_MOTION=processing make update` từ thư mục gốc kho mã để mở Cài đặt với Công cụ hình ảnh được chọn. Mỗi trang thao tác sẽ hiển thị hoạt ảnh xử lý. Chuyển giữa công cụ ảnh, PDF và âm thanh trên thanh bên để xem đủ 49 hoạt ảnh. Chế độ này không xử lý tệp. Chạy `make update` không kèm biến để trở lại trạng thái bình thường.

[English](../../../../mac/README.md) | [简体中文](../../../../mac/README.zh-CN.md) | **Tiếng Việt** | [Ngôn ngữ khác](../../README.md)

Thư mục này chứa bản macOS của zisla. Đưa con trỏ đến giữa mép trên để mở đảo, đưa ra để ẩn. Ứng dụng dùng AppKit `NSPanel`, SwiftUI và dịch vụ theo sự kiện, không có cửa sổ trong suốt thường trực bắt chuột hoặc vòng khung hình khi ẩn.

Các tính năng này dựa trên mã nguồn hiện tại, bao gồm cả phần chưa phát hành. Hãy xem ghi chú của phiên bản đã cài để biết tính năng nào khả dụng.

Swift target, ID gói, thư mục dữ liệu và `zislactl` đều dùng tên zisla. Nâng cấp tự chuyển dữ liệu và tùy chọn từ phiên bản trước.

Hỗ trợ macOS 14 trở lên. macOS 26 dùng Liquid Glass; 14/15 dùng vật liệu hệ thống gốc.

Khi mở Cài đặt, một thanh cuộn mảnh xuất hiện nếu nội dung thanh bên vượt quá vùng hiển thị. Thanh cuộn sẽ ẩn khi toàn bộ nội dung vừa với vùng này. Chọn Thoát ở cuối thanh bên Cài đặt. Số liệu gõ phím và hoạt động bản tin hằng ngày đang chờ sẽ được lưu trước khi đóng. Nếu lưu thất bại, ứng dụng vẫn mở để bạn thử lại.

## Tính năng

### 12 mô-đun đảo

Khi ứng dụng khác dùng micrô lúc micrô đang tắt tiếng, đảo sẽ hiển thị trạng thái tắt tiếng trong chốc lát.

Bạn có thể chọn riêng “Quốc tế” và “Trung Quốc” trên cùng một hàng của Qoder. Tiêu đề, ô nhập và các nút thao tác cho thông tin đăng nhập của từng trang web nằm trên một hàng. Khi cuộn, các hàng đã mở rộng thu nhỏ một chút ở cạnh trên và phóng to một chút ở cạnh dưới. Bật “Giảm chuyển động” để tắt hiệu ứng này.

| Mô-đun | Khả năng triển khai |
| --- | --- |
| Trang chủ | Tổng hợp khi cần bộ hẹn giờ Pomodoro hiện tại, tác vụ AI đang chạy đầu tiên, các lượt tải gốc và tiến độ nhiều lượt tải trình duyệt. |
| Âm và thống kê bàn phím | 20 âm có sẵn; bật thống kê tại máy độc lập, xem xu hướng, dòng thời gian ứng dụng và bản đồ nhiệt từng phím. |
| Chuyển tệp | Kéo tệp, nội dung hoặc liên kết lên vùng trên để giữ khay, hiện Finder hoặc chia sẻ. Ảnh lưu có thẻ xanh rộng gấp đôi và nhóm riêng, sao chép ảnh/xuất PNG/xóa. Nén tệp và thư mục thành ZIP, đổi kích thước/định dạng ảnh và trả kết quả thành công về khay, hoặc nhập ảnh, video, âm thanh vào thư viện ghi hình, giữ dự án/dòng thời gian hiện tại. Che thông tin thông minh tìm văn bản nhạy cảm đã chọn ngay trên máy Mac này rồi che bằng làm mờ hoặc khảm. Có thể chỉnh cường độ; mức làm mờ mặc định là trung bình. Khảm thay vùng được che bằng các khối tổng hợp mờ đục thay vì lấy mẫu điểm ảnh gốc. |
| Bảng nhớ tạm | Lịch sử tại máy có tìm kiếm, lọc ảnh/URL/tệp và yêu thích; lịch sử và Thao tác nhanh (gồm phát hiện liên kết tại máy) có công tắc độc lập. Ảnh mới xếp hàng nhận chữ tại máy, tìm chữ tìm ảnh gốc hoặc nhấp phải nhận/sao chép. Có thể hủy nhận diện đang chạy; nền không tự sao chép chữ. |
| Theo dõi AI | Tổng hợp tác vụ, trạng thái, xu hướng token, bản đồ đóng góp và thông báo từ CLI, ứng dụng, IDE hỗ trợ. |
| Tải xuống | `yt-dlp` cho video/âm thanh; thiếu `ffmpeg` dùng AVFoundation đóng gói rãnh tương thích và Bilibili chỉ đọc dự phòng. Tải xuống hiển thị tiến trình theo phần trăm và hiệu ứng gợn nước khi hoàn tất. |
| Lịch trình | Thời tiết hiện tại và tối đa sáu nơi lưu; xem/tạo/xóa sự kiện và lời nhắc, đánh dấu hoàn thành. Thời gian cập nhật danh sách thời tiết nằm trên hàng tiêu đề, bên trái nút làm mới. Khi thông tin thời tiết chưa đầy đủ, các nguồn khác bổ sung cho kết quả đầy đủ nhất; dữ liệu hiện có được giữ lại nếu không lấy được phần còn thiếu. |
| Thư | Đọc các tài khoản Mail.app được chọn để xem hộp thư đến, đánh dấu đã đọc, trả lời, soạn thư và chuyển thư vào thùng rác. Hộp thư đến được làm mới trong nền mỗi 5 phút. Thao tác đánh dấu hàng loạt áp dụng cho các thư đang được hiển thị trong danh sách hiện tại. Danh sách thư chỉ cuộn theo chiều dọc; người gửi, tiêu đề và bản xem trước quá dài được rút gọn ở cuối dòng. Khi danh sách có thể cuộn, thanh cuộn luôn hiển thị mà không làm thay đổi chiều rộng của các hàng. Khi mở lại đảo, thư đã chọn sẽ hiện lại nếu vẫn còn trong danh sách. |
| Ghi chú | Dùng Apple Notes làm nguồn dữ liệu duy nhất để xem, sửa, tạo và xóa ghi chú Markdown, với bản xem trước trực tiếp và tự động ghi thay đổi trở lại. |
| Trộn âm lượng ứng dụng | Trên macOS 14.4+, chỉnh âm lượng hoặc tắt tiếng từng ứng dụng đang phát và ghi nhớ mức âm lượng; cần quyền ghi âm thanh hệ thống. |
| Tiện ích | Pomodoro một âm và thông báo khi hết phiên, giữ thức, ngăn ngủ nhàn rỗi, vệ sinh màn hình/bàn phím, nhắc chữ, gương camera, dọn thùng rác có xác nhận. Tên bộ hẹn giờ chỉ áp dụng cho phiên hiện tại và trở về tên mặc định khi phiên kết thúc hoặc bị hủy. Khi đảo thu gọn, biểu tượng mặt trời cho biết màn hình được giữ sáng, còn biểu tượng máy tính xách tay cho biết máy được ngăn chuyển sang chế độ ngủ khi không sử dụng. Bật Giữ Sáng sẽ tắt cài đặt ngủ của hệ thống. Tắt tính năng này sẽ bật lại cài đặt đó nếu bộ hẹn giờ giữ Mac và màn hình bật không chạy. Thiết lập này vẫn giữ nguyên sau khi thoát zisla; hãy mở lại zisla rồi tắt trực tiếp tính năng này để khôi phục chế độ ngủ bình thường. Cài đặt → Tính năng → Công cụ và theo dõi. Bật “Hộp công cụ” để dùng “Hẹn giờ giữ Mac và màn hình bật”; không có công tắc riêng. Mở Hộp công cụ và bấm “Hẹn giờ giữ Mac và màn hình bật”. Đặt thời lượng rồi bấm “Bắt đầu”. Thời lượng mặc định là 30 phút. Xem thời gian còn lại trong Hộp công cụ. Sau khi tắt “Giữ Sáng”, bộ hẹn giờ vẫn giữ màn hình sáng và ngăn máy Mac ngủ khi không hoạt động hoặc khi đóng nắp. Bấm × để kết thúc sớm hoặc chờ hết giờ. Cấp quyền quản trị viên nếu được hỏi. Màn hình tích hợp có thể tắt khi đóng nắp. Bộ hẹn giờ khôi phục cài đặt chế độ ngủ mà nó đã thay đổi khi hết giờ, khi bạn hủy, khi tắt tính năng hoặc khi thoát zisla nếu “Giữ Sáng” đang tắt. |
| Hệ thống | CPU, GPU, bộ nhớ, đĩa, mạng, nhiệt độ, quạt; giải phóng bộ nhớ, quét bộ đệm/nhật ký/tạm an toàn; sức khỏe pin và phụ kiện. | Biểu đồ tải phạm vi ngày đã chọn; bản xuất vẫn giữ toàn bộ lịch sử. Thiết lập tự động chuyển chế độ nguồn tại Cài đặt → Trạng thái hệ thống và dọn dẹp → Chế độ nguồn. |

Giống như gương, máy nhắc chữ đóng bằng nút × ở góc trên bên phải. Khi đóng gương hoặc máy nhắc chữ, nội dung công cụ mờ dần và nội dung đảo hiện dần. Bề mặt vẫn được căn giữa theo chiều ngang khi chiều rộng và chiều cao thay đổi. Khi bật Giảm chuyển động, nội dung chuyển ngay lập tức. Máy nhắc chữ trong cả Công cụ và Studio ghi hình cũng hỗ trợ cuộn theo giọng nói tùy chọn với ba chế độ trong menu cạnh nút: Chỉ giọng nói, Giọng nói + đọc khẩu hình và Chỉ đọc khẩu hình. Chế độ âm thanh ưu tiên đọc chính tả hệ thống có tăng cường ngữ cảnh kịch bản trên macOS 26+ (tự chuyển về `SFSpeechRecognizer` nếu không khả dụng), chuẩn hóa chữ Trung phồn thể sang giản thể, khớp đồng âm và gần đúng theo pinyin, khôi phục tăng dần cho kịch bản dài và tự khởi động lại liền mạch. Chế độ đọc khẩu hình tái sử dụng LipSense với cửa sổ camera trượt (ở chế độ kết hợp, tiếp tục chỉ dùng âm thanh nếu LipSense tắt, thiếu mô hình hoặc bị từ chối camera). Quyền micrô, nhận dạng giọng nói hoặc camera chỉ được yêu cầu khi bật chế độ tương ứng và không bao giờ lưu âm thanh hay video. Bật tính năng sẽ tạm dừng cuộn tự động tốc độ cố định và ngược lại, tự dừng khi im lặng, tôn trọng Giảm chuyển động và chỉ neo lại dòng hiển thị khi cuộn thủ công thực sự.

**Điều khiển âm thanh và video hệ thống**

Cài đặt → Cài đặt âm thanh và video hệ thống

Các công tắc được bật mặc định. Dùng «Cài đặt → Tính năng → Bộ trộn âm lượng ứng dụng» để bật hoặc tắt toàn bộ tính năng. Quản lý riêng từng điều khiển trên trang này, kể cả âm lượng ứng dụng. Bật DDC/CI trong menu của màn hình ngoài. Bộ trộn chỉ hiển thị điều khiển độ sáng và âm lượng loa mà màn hình và kết nối hỗ trợ. Trong «Kiểu hiển thị», chọn «Thu gọn» hoặc «Mở rộng nhỏ» cho chỉ báo âm lượng và độ sáng. Đèn nền bàn phím và Caps Lock có công tắc riêng. macOS xử lý phím nếu đảo không thể hiện chỉ báo. Mỗi ứng dụng hiển thị biểu tượng, tên, thanh âm lượng và nút tắt tiếng trên một hàng. Màn hình ngoài đặt âm lượng bên trái và độ sáng bên phải trên cùng hàng. Chỉ báo âm lượng và độ sáng tuân theo mức ưu tiên «Gợi ý tạm thời». Chúng tạm thay thế nội dung thu gọn có mức ưu tiên thấp hơn trên màn hình đích và khôi phục nội dung đó khi kết thúc. Hỗ trợ cả Chế độ phần khuyết và Chế độ Dynamic Island.

Nhấn Control–Option–Command–X để bật hoặc tắt tiếng micrô. Bạn có thể ghi phím tắt mới trong cùng mục. Các phím tắt đã lưu được giữ nguyên. Để thay HUD âm lượng và độ sáng, cần quyền Giám sát đầu vào và Trợ năng. Chỉ báo bàn phím dùng quyền Giám sát đầu vào. Bộ trộn theo ứng dụng dùng quyền Ghi âm thanh hệ thống. Xem trạng thái quyền và mở Cài đặt hệ thống từ Cài đặt → Quyền. Vòng tiến trình trong Cài đặt → Quyền hiển thị số quyền đã cấp trên tổng số quyền. Thông báo sử dụng camera và micrô xuất hiện trên đảo khi thu gọn. Thông báo chỉ đọc trạng thái hoạt động. Micrô đỏ có gạch chéo xác nhận đầu vào mặc định đã tắt tiếng. Khi mở bộ trộn và bật điều khiển tắt tiếng micrô, quyền micrô đã cấp cho phép hiển thị thang âm lượng ngang sáng theo độ lớn giọng nói, với các vạch chưa đạt vẫn màu xám. Thu âm dừng khi đóng trang, tắt điều khiển, tắt tiếng micrô, khóa màn hình hoặc thu hồi quyền. Âm thanh không được lưu. Thang âm lượng lấp đầy chiều rộng còn trống của hàng bằng các vạch mảnh. Dùng biểu tượng micrô để bật hoặc tắt tiếng. Thông báo sử dụng micrô chỉ hiển thị biểu tượng màu trắng bên trái và “Đang sử dụng” bên phải, không có nút đóng. Trạng thái hoạt động bị gián đoạn trong chốc lát sẽ không làm thông báo xuất hiện lại. Khi đảo đang mở rộng, xác nhận tắt hoặc bật tiếng micrô xuất hiện bên trong đảo. Chỉ báo micrô hiển thị trạng thái đầu vào: tắt khi bị tắt tiếng và bật khi được bật tiếng trở lại.

Khi điều chỉnh đèn nền bàn phím, đảo hiển thị độ sáng. Bàn phím phải hỗ trợ đọc mức đèn nền. Khi chuyển Caps Lock, đảo hiển thị trạng thái bật hoặc tắt.
- “Phản chiếu thông báo hệ thống” (tắt theo mặc định, trong Cài đặt → Thông tin → Khác) phản chiếu biểu ngữ thông báo macOS từ ứng dụng khác lên Dynamic Island bằng quyền Trợ năng theo sự kiện, không thăm dò định kỳ. Nhấn để mở ứng dụng nguồn hoặc nhấn × để đóng; thông báo của chính Zisla được loại trừ. Trang chủ khi mở rộng giữ thông báo gần đây trong 30 phút (tạm dừng khi đang mở), xếp chồng và mở rộng theo nguồn, đồng thời thêm nút xóa tất cả trên thanh công cụ Trang chủ.

### Chuyển qua mạng nội bộ

1. Chuyển qua mạng nội bộ được bật mặc định. Bạn có thể tắt trong Cài đặt → Thông tin → Khác → Kệ tạm. Trên kệ, bấm chuột phải vào tệp, thư mục hoặc ảnh chụp đã lưu, hoặc mở Tác vụ sau khi chọn nhiều mục. Chọn Chuyển qua mạng nội bộ, nhập thời hạn liên kết từ 1 đến 60 phút (mặc định 10 phút), rồi bấm Bắt đầu chia sẻ. Cửa sổ chia sẻ mở ở giữa màn hình có con trỏ và vẫn ở giữa khi kích thước nội dung thay đổi.
2. Bấm Sao chép liên kết để chia sẻ địa chỉ. Trên iPhone, thiết bị Android hoặc PC Windows cùng mạng nội bộ đáng tin cậy, quét mã QR hoặc mở liên kết đã sao chép trong trình duyệt, rồi bấm Tải xuống. Thư mục hoặc nhiều mục được tải dưới dạng ZIP.

Bạn có thể dùng lại liên kết đến khi hết hạn. Nếu một trong hai thiết bị ngắt kết nối mạng nội bộ, bạn sẽ không truy cập được liên kết. Trước khi hết hạn, liên kết có thể hoạt động lại nếu cả hai thiết bị kết nối lại cùng mạng và máy Mac giữ nguyên địa chỉ. Nhấp nút đóng trên thanh tiêu đề, nhấn Esc hoặc tắt tính năng để thu hồi liên kết. Tệp được gửi qua HTTP không mã hóa.

### Dán theo thứ tự

Thu thập văn bản, ảnh và tệp, kể cả nội dung sao chép lặp lại, rồi dán từng mục theo thứ tự đã sao chép. Tính năng này mặc định tắt. Khi dừng thu thập và sau mỗi lần dán, Đảo động hiển thị bản xem trước của mục tiếp theo và số mục còn lại.

Bật Dán theo thứ tự trong Cài đặt → Tính năng → Đa phương tiện và tệp. Tùy chỉnh phím tắt trong Cài đặt → Thông tin → Khác.

1. Nhấn phím tắt “Bắt đầu hoặc dừng thu thập” một lần hoặc chọn “Bắt đầu thu thập” từ biểu tượng zisla trên thanh menu.
2. Sao chép các mục theo thứ tự mong muốn rồi nhấn lại cùng phím tắt hoặc hoàn tất thu thập từ thanh menu. Đảo động báo khi bắt đầu, khi mỗi mục được thêm vào hàng đợi và khi dừng thu thập.
3. Đặt tiêu điểm vào đích hỗ trợ dán và chọn “Dán mục tiếp theo” trên thanh menu hoặc nhấn phím tắt một lần cho mỗi mục. Dùng thanh menu hoặc phím tắt “Xóa hàng đợi” để xóa các mục còn lại.

Phím tắt mặc định là ⌃⇧⌘D cho “Bắt đầu hoặc dừng thu thập”, ⌃⇧⌘P cho “Dán mục tiếp theo” và ⌃⇧⌘R cho “Xóa hàng đợi”. Mỗi phím tắt cần Control, Shift, Command cùng một phím chữ chưa dùng và có thể xóa bất cứ lúc nào. Phím tắt không hợp lệ, bị xung đột hoặc không thể bật sẽ tự động bị xóa và báo lỗi trên Đảo động. Command+V vẫn là phím tắt dán của hệ thống. Cần quyền Trợ năng của macOS để dán. Command+V dán vào ô nhập hiện tại, bao gồm ô mật khẩu và trình soạn thảo tùy chỉnh. Khi thu thập, tính năng bỏ qua ứng dụng nguồn bị loại trừ trong Thao tác nhanh và các bản sao được đánh dấu riêng tư hoặc tạm thời.

Thao tác nhanh cho nội dung đã sao chép tạm dừng trong lúc thu thập và hoạt động trở lại ở lần sao chép đầu tiên sau khi thu thập xong. Hàng đợi nằm trong bộ nhớ và bị xóa khi tắt tính năng. Nếu đích hoặc bảng nhớ tạm thay đổi trước khi gửi yêu cầu, hoặc không gửi được, mục vẫn ở đó để thử lại. Bản sao mới hơn được giữ lại. Không thể khôi phục bản sao bị ghi đè giữa hai lần kiểm tra bảng nhớ tạm.

### Khả năng liên mô-đun

- **Ghim trên màn hình nền** — Cài đặt → Tính năng → Cửa sổ → Ghim trên màn hình nền. Bấm chuột phải vào một mục trong “Kệ tạm”, “Lịch sử clipboard”, “Ghi chú nhanh” hoặc “Sự kiện Lịch”, rồi chọn “Ghim lên màn hình nền”. Kéo thẻ từ phần đầu. Kéo tay nắm ở góc dưới bên phải hoặc cạnh thẻ để đổi kích thước. Hình ảnh giữ nguyên tỷ lệ gốc. Kéo bản xem trước của tệp đã ghim sang Finder hoặc ứng dụng khác. Chọn văn bản trong thẻ rồi nhấn Command+C để sao chép. Bấm vào một thẻ để làm nổi bật thẻ đó. Bấm vào chỗ trống trên màn hình nền để làm nổi bật mọi thẻ. Khi độ trong suốt được bật, các thẻ dùng Liquid Glass trên macOS 26 trở lên và kính mờ trên các phiên bản cũ hơn khi bạn quay lại cửa sổ ứng dụng. Bản xem trước rút gọn hiển thị phần đầu và cuối văn bản. Bấm vào thẻ rồi cuộn bên trong thẻ để đọc toàn bộ văn bản dài. Chọn “Chỉnh sửa” để sửa toàn bộ nội dung. Khi sửa văn bản trên thẻ, nhấn Command+S hoặc Command+Return để lưu hoặc Esc để hủy. Nhấn Command+C để sao chép và Command+V để dán. Nhấn Command+Z để hoàn tác và Command+Shift+Z để làm lại. Chọn “Luôn ở trên cùng” để giữ thẻ trước các cửa sổ ứng dụng. Chọn “Bỏ ghim lên đầu” để đưa thẻ về màn hình nền. Chọn “Đóng” để gỡ thẻ. Tắt “Ghim trên màn hình nền” để ẩn tất cả thẻ. Bật lại để hiện các thẻ đã lưu. Nhấn Command+W để đóng thẻ. Khi lưu thay đổi trên thẻ clipboard, thẻ được cập nhật và một mục mới được thêm vào lịch sử. Thay đổi với văn bản trên kệ tạm, ghi chú nhanh và lịch được lưu vào mục gốc. Hình ảnh, video và tệp khác chỉ đọc.
- **Đang phát:** MediaRemote hiện ảnh bìa, tiêu đề, tiến độ, lời cuộn và điều khiển, gồm nút tua lại và tua tới (mặc định 15 giây; chọn 5, 10, 15, 30, 60 giây hoặc tắt trong Cài đặt → Thông tin hệ thống → Khoảng tua); Core Audio dự phòng xác định nguồn thật. Tạm dừng, dừng, tắt tiếng bị ẩn. Ở trạng thái thu gọn, chế độ chi tiết tự động quay về chế độ gọn khi không có lời đồng bộ hoặc khi phát video. Khi siêu dữ liệu MediaRemote toàn cục bị thiếu hoặc trỏ sang ứng dụng khác, zisla truy vấn ứng dụng âm thanh đang hoạt động theo ID gói để hiển thị tiêu đề nội dung đang phát trước khi quay về tên ứng dụng.
- **Điều khiển Bluetooth và màn hình khóa:** CPU → Pin thiết bị thêm nút kết nối/ngắt kết nối nhanh và chuyển chế độ nghe AirPods (chống ồn, xuyên âm, thích ứng, tắt) khi đã có quyền Bluetooth mà không thêm vòng lặp quét. Cài đặt → Thông báo và chăm sóc bổ sung công tắc độc lập—chỉ hiển thị khi bật “Thông tin Màn hình Khóa” tại Cài đặt → Tính năng → Thông tin và Thông báo—cho thẻ Pomodoro (bật mặc định, ẩn tên tùy chỉnh), tóm tắt trạng thái tác vụ AI (tắt mặc định, chỉ hiện biểu tượng, trạng thái và số lượng) và huy hiệu pin Bluetooth (bật mặc định).
- **Tải trình duyệt:** Nguồn/tiến độ Safari, Chrome, Edge, Firefox, Brave, Vivaldi, Opera, Arc ở Trang chủ, thu gọn và thông báo bên. Thẻ tải xuống không xuất hiện chỉ vì có tệp `.crdownload` trong thư mục tạm của hệ thống.
- **Nhập giọng nói:** Phím bật/tắt hoặc giữ để nói, phím toàn cục tự chọn, nhận dạng hệ thống, xử lý bản chép tại máy/từ xa, lịch sử ghi tại máy. Tiện ích chính thức tùy chọn “LipSense” (`dev.zisla.lip-reading`, mặc định tắt) chạy các mô hình đọc khẩu hình cục bộ tiếng Anh và Quan thoại được tải riêng. LipSense suy luận INT8 ONNX trên máy và tự giải phóng mô hình khi không hoạt động. Đặt phím tắt và chế độ ghi âm trong Cài đặt → Nhập Giọng nói. Chỉ bật LipSense một lần trong Cài đặt → Plugin. Trang Nhập Giọng nói hiển thị trạng thái kết hợp và liên kết quản lý mô hình. Nhận dạng giọng nói hệ thống hỗ trợ tiếng Trung và tiếng Anh. LipSense có mô hình đọc khẩu hình cho cả hai ngôn ngữ. Mô hình tiếng Trung có dung lượng khoảng 1,1 GB và chỉ được cấp phép cho nghiên cứu phi thương mại. Khi tải mô hình đọc khẩu hình và bộ từ vựng, zisla ưu tiên ModelScope nếu vùng của máy Mac là Trung Quốc đại lục và Hugging Face ở các vùng khác. Nếu tải không thành công, zisla sẽ thử nguồn còn lại. Tải mô hình trong Cài đặt → Nhập Giọng nói. Quá trình tải vẫn tiếp tục khi bạn đóng phần cài đặt. Theo dõi tiến độ trên một thẻ riêng ở Trang chủ của Đảo động Trong Cài đặt → Nhập bằng giọng nói, hãy chọn ngôn ngữ nhận dạng hoặc theo hệ thống. Tải riêng từng mô hình đọc khẩu hình. Khi đã cài mô hình phù hợp và cấp quyền máy ảnh, LipSense kết hợp âm thanh và đọc khẩu hình trong nhập liệu bằng giọng nói toàn cục, Glider và Luma / Orbit. Cài đặt nhập liệu bằng giọng nói cũng bổ sung chế độ mặc định và phím tắt tùy chọn cho kết hợp, chỉ giọng nói và chỉ đọc khẩu hình. Trọng số mô hình Quan thoại chỉ dành cho nghiên cứu phi thương mại. Đồng thời hỗ trợ dịch giọng nói trực tiếp (chọn ngôn ngữ đích và phím tắt riêng mặc định ⌥T; ưu tiên mô hình xử lý giọng nói đã cấu hình và tự động dự phòng bằng bản dịch tích hợp/hệ thống, hiển thị huy hiệu dịch trên Dynamic Island và lưu cả văn bản gốc lẫn bản dịch trong lịch sử) và phong cách theo ứng dụng (chỉ hiện bên dưới mô hình xử lý giọng nói khi đã chọn mô hình AI; khớp bundle ID của ứng dụng đang mở khi bắt đầu ghi âm với mẫu Mặc định, Trò chuyện, Email trang trọng, Mã kỹ thuật, Ghi chú ngắn gọn hoặc Tùy chỉnh tối đa 300 ký tự dưới dạng gợi ý không đáng tin cậy).
- **Thao tác Nhanh:** Sau mỗi sao chép hiện đảo nhỏ với bản xem trước, mở liên kết, Finder, tìm với máy tìm kiếm chọn, dịch, tính, tạo sự kiện từ ngày và lưu chữ dài/ảnh. Tải xong/AirDrop dùng cùng phím mở thư mục, độc lập với tiến độ trình duyệt. Nhận URL, đường dẫn, email, điện thoại, màu CSS xem mẫu, tính, ngày giờ, ngôn ngữ khác hệ thống, mã, chữ có đếm, ảnh thu nhỏ, tham chiếu tệp. Kích hoạt bằng nút, Command+N bổ sung mặc định hoặc phím bổ trợ/nút chuột bên. Có cử chỉ “giữ trái + nhấp phải” sao chép nhanh tắt mặc định, danh sách chặn, công tắc loại, chế độ nhắc nhẹ.
  Tùy chọn “Thông báo khi macOS không mở được ứng dụng” được bật theo mặc định và cần quyền Trợ năng.
  Chọn công cụ tìm kiếm trong Cài đặt → Thao tác nhanh → Công cụ tìm kiếm. Nếu vùng của macOS là Trung Quốc đại lục, công cụ mặc định là Tìm kiếm Yuanbao. Các vùng khác dùng Google. Bản cập nhật giữ nguyên lựa chọn đã lưu.
  Thao tác nhanh hỗ trợ «Khớp Ghi chú nhanh và bảng nhớ tạm»: khi bạn sao chép từ khóa, hệ thống tìm mục chứa nội dung đó trong Ghi chú nhanh và lịch sử bảng nhớ tạm (loại trừ mục trùng khớp hoàn toàn) theo Thứ tự ưu tiên khớp trong Cài đặt → Thao tác nhanh (Ưu tiên Ghi chú nhanh hoặc Ưu tiên bảng nhớ tạm). Thao tác mặc định sao chép kết quả vào bảng nhớ tạm mà không kích hoạt lại Thao tác nhanh để bạn tự dán.
- **CLI và Skills:** Phát hiện/cài/cập nhật/gỡ CLI AI phổ biến, quản lý Skills tại Cài đặt.
- **Thú cưng máy tính:** Trong Cài đặt → Thú cưng, bạn có thể xem trước thú cưng có sẵn và thú cưng đã nhập. “Thú cưng cố định” luôn hiển thị con bạn chọn. Theo mặc định, “Luân phiên ngẫu nhiên” chọn từ tất cả thú cưng vào nửa đêm theo giờ địa phương. Mở “Danh sách chọn ngẫu nhiên” để thu hẹp danh sách. Chọn “Tùy chỉnh” trong “Khoảng thời gian đổi” để đặt từ 1 giây đến 99:59:59. Giá trị ban đầu là 1 giờ. Đặt thú cưng ở bên trái hoặc bên phải đảo. Khi bạn mở rộng đảo trên một màn hình, thú cưng trên các màn hình khác vẫn ở nguyên vị trí. Xem trước khung hình đầu tiên trước khi nhập thú cưng. Thú cưng luôn hiện trong lưới 6 cột, với thú cưng đã nhập ở đầu và cuộn dọc bên trong vùng cao 300 điểm. Nhập thú cưng từ phía trên vùng này và xóa thú cưng đã nhập ngay trên thẻ của chúng. Thẻ được chọn dùng cùng bề mặt Liquid Glass trung tính như cài đặt giao diện. Thanh cuộn bên trong luôn hiển thị, còn mép trên và dưới dùng cùng hiệu ứng mờ dần và co giãn như trang cài đặt. Khi xoay vòng ngẫu nhiên, Khoảng thời gian đổi nằm ngay dưới Chế độ thú cưng, tiếp theo là lựa chọn phía. Khi xoay vòng ngẫu nhiên, Chọn Tất cả đổi thành Bỏ chọn Tất cả sau khi chọn mọi thú cưng. Xóa hết lựa chọn sẽ ẩn thú cưng cho đến khi bạn chọn lại.
- **Cập nhật:** Kênh Release hoặc Preview được chọn tra mã quốc gia của kết nối Internet công khai một lần mỗi lần mở ứng dụng. `CN` kiểm tra appcast Gitee đã ký trước rồi thử GitHub một lần; quốc gia khác kiểm tra GitHub trước rồi Gitee một lần. Nếu không tra được, vẫn ưu tiên Gitee. Sau đó Sparkle tải, xác minh, cài đặt và khởi động lại ứng dụng. Đổi kênh áp dụng cho cả kiểm tra tự động và thủ công. Kiểm tra phiên bản ứng dụng và CLI tự động chạy hằng ngày; CLI dùng chung một lịch. Kiểm tra thủ công vẫn khả dụng. Cài đặt → Phản hồi và Cập nhật tập hợp phản hồi, liên kết GitHub và Gitee, chính sách cập nhật, thông tin phiên bản và thao tác cập nhật. Dòng thời gian ghi chú trên trang này hiển thị 3 phiên bản mỗi trang, với nội dung theo ngôn ngữ đã chọn trong cả 17 ngôn ngữ. Khi cập nhật xong, ứng dụng chỉ hiện thông báo ngắn; mở trang này để đọc ghi chú, cửa sổ ghi chú không còn tự mở khi khởi động. Bấm × để hủy tải xuống. Khi bản cập nhật đã sẵn sàng, chọn “Khởi động lại để hoàn tất cập nhật”. Chọn “Kiểm tra Cập nhật” trong điều khiển gọn trên trang này, rồi chọn “Tải bản cập nhật” nếu tìm thấy phiên bản mới; việc kiểm tra, tiến trình tải và khởi động lại đều ở trang này, không mở cửa sổ cập nhật riêng.
- **Giao diện và tương tác:** Cài đặt có thể theo giao diện hệ thống, sáng hoặc tối. Đảo hỗ trợ bề mặt trong suốt hoặc mờ, ghim trạng thái mở, nhiều màn hình, Spaces và màn hình ngoài không có phần khuyết. Khi trình duyệt ở chế độ toàn màn hình, hãy di con trỏ lên đảo để mở rộng đảo ngay trên màn hình nền hiện tại. “Đảo nổi khi thu gọn” mặc định tắt. Ở phần khuyết hoặc vị trí camera, thông báo tạm thời, hạn mức và tiến độ tải xuống xuất hiện trong các viên nang ở hai bên. Mỗi bên có tối đa một viên nang. Tắt tiếng micrô là thông báo tạm thời theo mức ưu tiên của lời nhắc tạm thời và tự động thu lại sau thời lượng phản hồi hiện có. Thiết bị đang tắt tiếng không có biểu tượng thường trực. Tác vụ AI chạy lâu và nội dung đa phương tiện vẫn ở đảo chính. Cả hai kiểu hiển thị hạn mức đều đặt biểu tượng của nhà cung cấp ở tâm vòng tròn. Kiểu gọn chỉ hiện vòng tròn và biểu tượng; kiểu chi tiết hiện thêm số liệu. Thú cưng dịch ra ngoài ở bên đang đứng. Các viên nang tách và nhập theo kiểu iPhone qua phần nối thuôn mỏng từ đảo chính về phía viên nang, đối xứng ở hai bên, và vẫn hiển thị trong ảnh chụp màn hình. Tất cả đảo nổi và phần nối tạm thời dùng chất liệu thu gọn đã chọn — đen, kính mờ hoặc Liquid Glass — bao gồm lựa chọn riêng cho từng màn hình.
- Trong Cài đặt → Chung → Kiểu Dynamic Island, “Phong cách Dynamic Island” có “Mô phỏng vật thật” hoặc “Phẳng” (mặc định); kiểu mô phỏng vật thật có bộ hẹn giờ cơ học với trống kim loại có vạch chia và kim chỉ cố định, đặt thời lượng bằng cách kéo hoặc cuộn, đồng thời giữ dáng nút gọn gàng với lớp bóng kính nhẹ, ánh sáng dịu khi di chuột hoặc bật và hiệu ứng lõm khi nhấn; điểm sáng được tiết chế. Không thể đổi thời lượng bằng trống khi bộ hẹn giờ đang chạy hoặc tạm dừng. “Làm sạch Màn hình” lan màu đen từ điểm nhấp ra toàn màn hình (đen ngay khi bật Giảm chuyển động); “Giữ Sáng” mô phỏng vật thật giữ mặt trời và chữ bên trái cùng dòng sáng vàng dịu bên phải, chỉ chảy nhẹ liên tục khi bật và đứng yên khi bật Giảm chuyển động. Trong Hộp công cụ kiểu skeuomorphic, biểu tượng dọn màn hình, dọn bàn phím, dọn tệp và Thùng rác có màu trắng tinh khi nghỉ. Phần bên trong biểu tượng màn hình, bàn phím và Thùng rác vẫn trong suốt cho đến khi rê chuột, kích hoạt hoặc bắt đầu hoạt ảnh.
- **Mặc định:** Cài mới bật mô-đun; tính năng, chỉ báo thu gọn, thông báo bên, số liệu thanh menu, cập nhật điều chỉnh độc lập; cài cũ giữ cấu hình.
- Khi kết nối nhiều màn hình, Cài đặt → Chung → Chế độ màn hình cho phép chọn chế độ Dynamic Island (vị trí camera hoặc tùy chỉnh), chế độ phần khuyết hoặc ẩn riêng từng màn hình. Với một màn hình, mục này được ẩn và dùng giao diện chung; kết nối lại sẽ khôi phục cấu hình đã lưu của từng màn hình. Việc mở rộng, thao tác nhanh, ghi âm và thông báo tạm thời chỉ thay thế đảo trên màn hình tương ứng. Bạn có thể chọn riêng màn hình hiển thị thông báo hoạt động. Chọn riêng màu đen, kính mờ hoặc Liquid Glass cho đảo thu gọn trên mỗi màn hình có hiển thị đảo. Màn hình chưa chọn vật liệu riêng sẽ dùng vật liệu chung.
- Trong Cài đặt → Thông báo và chăm sóc, bật «Hiện đảo khi không có hoạt động» để hiện đảo với vật liệu thu gọn đã chọn ở chế độ phần khuyết hoặc vị trí camera khi không có hoạt động. Tắt tùy chọn để ẩn đảo ở trạng thái này. Đảo ở vị trí tùy chỉnh vẫn hiển thị. Khi các màn hình dùng chế độ khác nhau, mục cài đặt sẽ nêu tên màn hình được áp dụng.

### Công cụ độc lập và quy trình

- **Danh mục phần bổ trợ:** Tìm liên kết phần bổ trợ chính thức và bên thứ ba theo tên, ID hoặc URL trên trang Cài đặt → Phần bổ trợ. Danh mục nằm tại `mac/Resources/PluginDirectory.json`. Nhập thư mục hoặc tệp ZIP. Chọn Dùng thử để xem thông báo trong tệp kê khai hoặc Xóa để bỏ mục đã đăng ký trên máy. Đặt `plugin.json` ở thư mục gốc. Tệp ZIP có thể chứa tệp kê khai ngay ở gốc hoặc trong một thư mục cấp đầu tiên. Các phần bổ trợ bên thứ ba trỏ đến kho mã GitHub, Gitee, GitLab, Codeberg, Bitbucket hoặc GitCode sẽ hiển thị nút Star cạnh các nút thao tác để mở liên kết kho mã. Trang này cũng hỗ trợ lọc theo danh mục (AI, Năng suất, Lập trình, Đa phương tiện, Hệ thống, Tiện ích), bảng chi tiết, siêu dữ liệu tùy chọn (`summary`, `category`, `tags`, `capabilities`). **Hoạt động trực tiếp** được cung cấp dưới dạng phần bổ trợ chính thức mặc định tắt (danh mục Lập trình): bật trong Cài đặt → Phần bổ trợ để mở trang cài đặt riêng với API HTTP loopback `127.0.0.1` tùy chọn, hiện/sao chép/đổi mã Bearer và hướng dẫn kết nối thu gọn (`live-activity.sock` quyền `0600` cùng `Contents/Helpers/zislactl` đi kèm).
- **Glider (phần bổ trợ chính thức, tắt mặc định):** Bật Glider (tên tạm) tại Cài đặt → Phần bổ trợ. Theo mặc định, nhấn ⌃⇧A để nhập bằng giọng nói, ⌃⇧B để nhập văn bản và ⌃⇧C để chọn mục tiêu. Ô nhập liệu nằm ngay bên dưới Đảo động và được căn giữa. Ô nhập liệu dự đoán thao tác tiếp theo từ ngữ cảnh và lịch sử cục bộ; nhấn Tab để điền. Trên máy Mac dùng chip Apple chạy macOS 27 trở lên, hãy tải Qwen3-VL 2B trong Cài đặt → Glider. Trang chủ của Đảo động hiển thị một thẻ tiến độ riêng cho mỗi lượt tải. Glider mở ứng dụng bạn chỉ định và kiểm tra hình ảnh cùng các điều khiển trợ năng của cửa sổ đích trước mỗi bước. Xem trạng thái Glider trong Thông tin AI → Chạy nhiệm vụ. Chọn mô hình cục bộ hoặc kênh khóa API hỗ trợ hình ảnh để hướng dẫn hoặc điều khiển Mac bằng văn bản hoặc giọng nói (`⌘D` khi bảng đang được chọn). Cần quyền Ghi màn hình và Trợ năng. Mô hình chỉ nhận hình ảnh của cửa sổ đích. Yêu cầu hình ảnh chặn chuyển hướng HTTP, theo mặc định, các thao tác nhạy cảm cần được xác nhận và nhấn Esc đóng Glider và dừng tác vụ chỉ khi bảng Glider đang có tiêu điểm bàn phím. Tắt mặc định. Sử dụng ID chính thức `dev.wzz.zisla.desktop-assistant`, không thể bị ghi đè bởi tệp kê khai cục bộ. Tốc độ thao tác hỗ trợ Chậm, Cân bằng (mặc định) và Nhanh. Glider tiếp tục chạy khi bạn dùng ứng dụng khác. Esc chỉ dừng tác vụ khi bảng Glider đang có tiêu điểm bàn phím. Giọng nói chỉ chuyển thành văn bản, không lưu tệp âm thanh. Hỗ trợ giao thức Tương thích OpenAI, OpenAI Responses, Tương thích Anthropic và Tương thích Gemini. Các thao tác nhạy cảm (gửi, xóa, mua, chia sẻ, Terminal/Cài đặt/Mật khẩu, phím Return/Delete/Save/Close, kéo thả hoặc bước được mô hình đánh dấu) sẽ chờ xác nhận. Tác vụ cũng dừng khi nhập liệu bảo mật, khóa màn hình, ngủ hoặc thay đổi màn hình, và loại trừ cửa sổ Zisla khi chụp. Các phần bổ trợ đã bật có trang cài đặt sẽ hiển thị trong nhóm Phần bổ trợ bên dưới Khác. Trong “Phê duyệt thao tác”, chọn “Phê duyệt thông minh” (mặc định) hoặc “Thao tác trực tiếp”. Lệnh giọng nói chờ một khoảng ngừng ngắn để hoàn tất chuyển văn bản trước khi gửi, và tiếp tục lắng nghe lệnh tiếp theo sau khi hoàn thành cho đến khi bạn dừng hoặc đóng Glider.
  - “Hiển thị con trỏ thao tác” (`showCursor`) được bật mặc định để đánh dấu mục tiêu và bước hiện tại. Dấu này không xuất hiện trong ảnh chụp màn hình và biến mất khi dừng tác vụ, nhấn Esc hoặc bật chế độ nhập liệu bảo mật.
  - Trong các ứng dụng hỗ trợ thao tác trong nền, Glider chỉ gửi thao tác nhập đến đúng mục tiêu đã xác minh mà không di chuyển con trỏ chuột. Glider dừng nếu không xác minh được mục tiêu.
  - Chọn mục tiêu và nhập “click here 10 times” hoặc “keep clicking here”. Trong lúc Glider nhấp, bạn có thể ra lệnh mới hoặc dùng “pause”, “resume” hay “stop”. Nếu bắt đầu bằng giọng nói, Glider vẫn lắng nghe khi nhấp. Thu gọn bảng để tắt micrô.
  - Trong cài đặt Glider, bấm “Nhập kỹ năng” rồi chọn một tệp (`.md`/`.markdown`/`.txt`) hoặc thư mục. Bạn có thể bật, tắt hoặc xóa riêng từng kỹ năng. Trong phần đầu YAML tùy chọn, hãy liệt kê tên ứng dụng hoặc Bundle ID trong trường `apps`. Để trống để áp dụng cho mọi ứng dụng. Kỹ năng chỉ cung cấp gợi ý. Các quy tắc về bảo mật, quyền riêng tư và xác nhận vẫn có hiệu lực.
  - Trong cài đặt Glider, thêm các gói `.app` vào “Ứng dụng bị chặn” để ngăn Glider chụp màn hình, mở hoặc điều khiển chúng (so khớp Bundle ID không phân biệt hoa thường).
- **Luma · Trò chuyện tác nhân** (`dev.zisla.agent-chat`) Phần bổ trợ chính thức, mặc định tắt. Bật trong Cài đặt → Phần bổ trợ, rồi mở từ trang Luma trên Đảo động hoặc Bảng lệnh. Công cụ tự động bật với dòng thời gian mở rộng xem đầu vào và kết quả; khi tác vụ cần điều khiển máy tính, `operate_mac` tự gọi Glider nếu đã bật và cấu hình, theo quyền của cuộc trò chuyện, cùng tùy chỉnh theo từng cuộc trò chuyện cho mức suy luận (hoặc tắt), kích thước ngữ cảnh và 3 chế độ quyền (Hỏi mỗi lần / Tự động duyệt / Toàn quyền truy cập). Nhấp chuột phải để đổi tên, nhóm theo đường dẫn thư mục Finder hoặc lưu trữ; khôi phục hoặc xóa tại “Cuộc trò chuyện đã lưu trữ”. Chạy hoàn toàn bằng Swift HTTP tự xây dựng, hỗ trợ mô hình cục bộ, 4 giao thức từ xa (Tương thích OpenAI, OpenAI Responses, Tương thích Anthropic, Tương thích Gemini) với trình chỉnh sửa kiểu Magpie (tự dò giao thức, mô hình thử, kiểm tra từng mô hình, danh sách nhiều mô hình, biểu tượng tùy chỉnh/tải về, hiện/ẩn khóa API, tự nhận cửa sổ ngữ cảnh) và cổng cục bộ CC Switch (15721) hoặc magpie (3425) không sao chép thông tin xác thực. Tính năng Tự động hóa (tác vụ theo lịch) mở từ thanh bên Luma: hỗ trợ lịch một lần, theo khoảng cách (mỗi N phút), hằng ngày và hằng tuần với mô hình, chế độ quyền và công tắc bật/tắt riêng cho từng tác vụ, “Chạy ngay” và lịch sử chuỗi trò chuyện riêng (lưu trong `Luma/sessions.json`). Cuộc trò chuyện và mục lưu trữ được lưu trên máy Mac này. Chọn văn bản tin nhắn để bình luận hoặc trả lời, tạo nhánh từ một lượt trò chuyện, rồi dán hoặc đính kèm hình ảnh và tệp. Phím tắt tạo cuộc trò chuyện mới (mặc định ⌃⇧N) mở rộng Đảo động và mở cuộc trò chuyện mới trong Luma. Chọn mô hình bên dưới ô nhập. Dùng dấu + bên trái để đính kèm tệp, “Ảnh chụp ứng dụng” và “Chọn ảnh chụp” (bộ chọn bắt dính kiểu Glider), và micrô cạnh nút Gửi để đọc chính tả (⌘D). Phím tắt Ảnh chụp ứng dụng mặc định: nhấn ba lần U cho Luma và nhấn ba lần R cho Orbit. Ghi lại trong cài đặt Luma hoặc Orbit (một phím thường đơn nhấn ba lần, một phím bổ trợ đơn nhấn đúp, còn tổ hợp phím kích hoạt ngay khi nhấn; phím tắt một phím cần quyền Giám sát đầu vào và các phím đã nhấn vẫn được nhập vào ứng dụng phía trước). Ảnh chụp cần quyền Ghi màn hình và văn bản Trợ năng (AX) cần quyền Trợ năng. Ô nhập mở rộng từ 1 đến 5 dòng, sau đó bạn có thể cuộn bên trong ô.
- **Orbit · Trợ lý màn hình (tên tạm)** (`dev.zisla.orbit`) Tiện ích chính thức, tắt theo mặc định. Bật trong Cài đặt → Tiện ích rồi mở Orbit trên Dynamic Island để tạo bot từ mẫu chính thức (official.json ngoại tuyến) hoặc bên thứ ba (third-party.json). Mỗi bot giữ một cuộc trò chuyện dài hạn, «Bộ nhớ dài hạn» có thể chỉnh sửa (và cập nhật qua `update_memory`) cùng ảnh đại diện sẵn có hoặc ảnh/GIF tùy chỉnh (chuyển động khi làm việc, có nhóm thanh bên (không có lưu trữ hay trang cài đặt riêng), tôn trọng Giảm chuyển động), kèm trò chuyện giọng nói, ghi chú cuộc họp, tệp đính kèm, “Ảnh chụp ứng dụng” / “Chọn ảnh chụp” (bộ chọn bắt dính kiểu Glider; mặc định: nhấn ba lần U cho Luma và R cho Orbit; tùy chỉnh trong cài đặt Luma hoặc Orbit, trong đó phím thường đơn nhấn ba lần và phím bổ trợ đơn nhấn đúp cần quyền Giám sát đầu vào trong khi các phím đã nhấn vẫn được nhập vào ứng dụng phía trước, còn tổ hợp phím kích hoạt khi nhấn; áp dụng quyền Ghi màn hình và Trợ năng) và tác vụ định kỳ. Lưu cục bộ bằng SQLite tại Orbit/bots.sqlite tách biệt với Luma. Hỗ trợ mức suy luận, cửa sổ ngữ cảnh và 3 chế độ quyền, tự động gọi `operate_mac` qua Glider khi đã bật và cấu hình hoặc Computer Use tích hợp khi Glider tắt. Thêm mẫu tùy chỉnh tại ~/Library/Application Support/zisla/Orbit/bots/third-party.json bằng đường dẫn tương đối hoặc liên kết HTTPS .md trực tiếp rồi bấm Làm mới trong trình chỉnh sửa. [Hướng dẫn](https://wzz6423.github.io/zisla/help.html?lang=vi#guide-orbit)
- **Bảng Phím tắt** (`dev.zisla.shortcuts-panel`) Plugin chính thức, mặc định tắt. Bật trong Cài đặt → Plugin, sau đó nhấp Làm mới trong Cài đặt → Bảng Phím tắt hoặc mô-đun trên đảo để tải Phím tắt Apple theo yêu cầu (không chạy khi khởi động). Hỗ trợ ghim, bỏ ghim, sắp xếp lại, tùy chỉnh SF Symbol và màu nhấn, chuyển giữa lưới gọn và danh sách, tìm kiếm và chạy bằng một cú nhấp với chỉ báo đang chạy, chặn chạy trùng và thông báo tạm thời khi đảo thu gọn. Cấu hình được lưu nguyên tử tại `~/Library/Application Support/zisla/ShortcutsPanel/pins.json`.
- **Beam** (`dev.zisla.cloud-share`) Plugin chính thức, mặc định tắt. Bật trong Cài đặt → Plugin để thêm mục Beam cạnh Truyền LAN trong menu chuột phải và menu chọn nhiều của Kệ. Tải tệp (hoặc tệp ZIP tạm tự dọn dẹp cho thư mục/chọn nhiều) lên bucket S3 / Cloudflare R2 của riêng bạn bằng AWS SigV4 viết bằng Swift thuần (chỉ HTTPS, chặn chuyển hướng, Secret Access Key chỉ lưu trong Chuỗi khóa macOS, tùy chọn CDN URL hoặc liên kết GET ký sẵn 15 phút/1 giờ/24 giờ/7 ngày — có chứa Access Key ID không bí mật trong lịch sử cục bộ nếu không đặt CDN tùy chỉnh — và xóa từ xa), sau đó sao chép liên kết hoặc quét mã QR. Không có máy chủ trung tâm. Tải lên PUT đơn tối đa 5 GiB và thông tin xác thực S3 / R2 được lưu nguyên tử trong một mục Chuỗi khóa duy nhất.
- **Harbor** (`dev.zisla.dev-ports`) Tiện ích chính thức, tắt theo mặc định. Bật trong Cài đặt → Tiện ích để xem các cổng TCP đang lắng nghe qua Darwin `libproc` gốc (không tiến trình con hay shell) kèm gợi ý môi trường (Next.js, Vite, Node.js, Bun, Deno, Python/Uvicorn/Django/Flask, Ruby/Rails, Go, Rust, Swift, Docker, Java, PHP, PostgreSQL, Redis), tìm kiếm/lọc, mở URL loopback (`http://127.0.0.1:<port>`, `http://[::1]:<port>` hoặc `http://localhost:<port>`), sao chép URL, hiển thị thư mục dự án đã xác minh trong Finder và dừng tiến trình cùng UID có xác nhận cùng lớp bảo vệ an toàn. Cấu hình dải cổng (`1024–65535`), cổng bỏ qua, cổng hệ thống, và huy hiệu khi thu gọn trong Cài đặt → Harbor. Làm mới nền chạy cố định mỗi 15 giây khi bảng điều khiển hoặc huy hiệu đang bật, kèm nút làm mới thủ công.
- **Relay** (`dev.zisla.shortcuts-panel`) Plugin chính thức, mặc định tắt. Bật trong Cài đặt → Plugin; lần đầu mở Cài đặt → Relay hoặc mô-đun trên đảo sẽ tự động tải Phím tắt Apple một lần (không chạy khi khởi động hoặc khi tắt), đồng thời vẫn có nút Làm mới thủ công. Bố cục danh sách hai cột hỗ trợ ghim, bỏ ghim, sắp xếp lại, tùy chỉnh SF Symbol và màu nhấn, tìm kiếm và chạy bất đồng bộ bằng một cú nhấp qua pseudo-terminal (TTY trên stdin/stdout) với chỉ báo đang chạy, chặn chạy trùng, biểu ngữ lỗi có thể đóng và thông báo tạm thời khi đảo thu gọn. Cấu hình được lưu nguyên tử tại `~/Library/Application Support/zisla/ShortcutsPanel/pins.json` (bỏ qua khóa `layout` cũ).
- **Invert** (`dev.zisla.scroll-reverser`) Plugin chính thức, tắt theo mặc định. Bật trong Cài đặt → Plugin để đảo chiều cuộn dọc và ngang độc lập cho chuột và bàn di chuột/Magic Mouse, hỗ trợ loại trừ theo PID cửa sổ đích (dự phòng sang ứng dụng phía trước, khớp Bundle ID không phân biệt hoa thường) và chỉ hiện biểu ngữ cảnh báo khi thiếu quyền Trợ năng hoặc khởi động thất bại.
- **Folio · Kho Markdown cục bộ & Obsidian** (`dev.zisla.markdown-vault`) Plugin chính thức, mặc định tắt. Bật trong Cài đặt → Plugin để thêm thư mục Markdown cục bộ hoặc kho Obsidian qua lựa chọn bảo mật theo phạm vi (không cần Toàn quyền truy cập đĩa; chỉ đọc `.obsidian`). Kiểm soát chặt ranh giới kho (từ chối `../`, đường dẫn tuyệt đối, ký tự không hợp lệ và symlink thoát ra ngoài; bỏ qua `.git`/`.obsidian`/`.trash`; giới hạn 2 MiB), phân tích YAML frontmatter, `#tags` và `[[wikilink]]`, hiển thị trích đoạn văn bản thuần sạch, hỗ trợ `⌘1`–`⌘9` và `⌘↑`/`⌘↓`, tạo ngay ghi chú trống 0 byte và tự động đặt con trỏ, đổi tên an toàn không ghi đè, chuyển vào Thùng rác, Finder, ứng dụng mặc định, sao chép Markdown/văn bản thuần, trình soạn thảo native hỗ trợ tô màu an toàn IME, thanh định dạng, Enter thông minh, đề mục và liên kết ngược, xem trước `WKWebView` ngoại tuyến không JS (bảng GFM, đánh dấu việc cần làm, callout, khối mã có nút sao chép, ảnh cục bộ/`![[...]]` trong ranh giới kho, wikilink, liên kết tự động, tô sáng, công thức, chú thích cuối trang), lưu nguyên tử kèm phát hiện xung đột và gửi thông báo lỗi qua thông báo Zisla.
- **Studio ghi:** Mở thanh menu/Cài đặt. Ghi màn hình, cửa sổ, vùng, âm hệ thống/micrô/camera tùy chọn. Sửa video, âm, ảnh, chữ trên rãnh, gồm phụ đề, thu phóng, chuyển động, chân dung/giọng; xem trước xuất video/GIF/Live Photo/âm. Một số định dạng cần FFmpeg, HDR theo thiết bị. Nhập ảnh/video/âm từ kệ vào thư viện giữ dự án/dòng thời gian. Trong dòng thời gian của studio, Delete/Forward Delete/Command+Delete xóa các clip đã chọn; Command+A chọn tất cả, Command+C sao chép, Command+X cắt, Command+V dán, Command+Z hoàn tác và Command+Shift+Z làm lại. Command+S lưu dự án. Khi ô văn bản có tiêu điểm, các phím tắt chỉnh sửa tác động lên văn bản. Giữ Command rồi nhấp để chuyển trạng thái chọn clip.
  Mở máy nhắc chữ trên thanh ghi rồi nhập hoặc dán kịch bản. Kéo tay nắm phía trên để di chuyển hoặc kéo cạnh để đổi kích thước. Di con trỏ lên bảng để chỉnh tốc độ, cỡ chữ, giãn dòng, độ đục của chữ và nền, căn giữa hoặc lật chữ theo chiều ngang. Mặc định bảng không được ghi lại. Để đưa bảng vào lần ghi màn hình hoặc vùng này, chọn “Ghi hình máy nhắc chữ” trước khi bắt đầu.
- **Ảnh, âm và PDF:** Từ Cài đặt. Ảnh 9 thao tác cục bộ và xuất lô/ZIP; âm 27 gồm trộn, chuẩn LUFS, xử lý nhiễu, cần FFmpeg/ffprobe; khi cuộn danh sách thao tác âm thanh, nhãn và biểu tượng thu nhỏ ở gần đầu danh sách và phóng to ở gần cuối; PDF 13, Office cần LibreOffice/OpenOffice. Mở thêm hình mờ trong công cụ ảnh hoặc PDF, chọn chữ hoặc ảnh rồi đặt một lần hoặc lặp trên toàn trang. Điều chỉnh màu (chỉ chữ), vị trí (đặt một lần), kích thước, độ mờ, góc xoay và khoảng cách (lặp toàn trang), rồi xuất tệp riêng; văn bản PDF vẫn chọn được. Xuất có hình mờ giữ nguyên trang đích, vị trí và mức thu phóng của liên kết nội bộ PDF.
- **Bản tin hằng ngày:** Chọn một trong 8 mẫu và các chỉ số trong Cài đặt, xem trước rồi xuất PNG thủ công hoặc vào giờ hằng ngày. Chỉ số không có dữ liệu không được hiển thị như số 0 đã đo. Xuất tự động được lên lịch đúng giờ đã chọn và dùng lại số đo hệ thống hiện có.
- **Xem trước cửa sổ:** Đưa con trỏ lên Dock hoặc chuyển bằng Command+Tab, rồi nhấp bản xem trước để kích hoạt cửa sổ tương ứng. Cửa sổ cũ xếp bên trái, cửa sổ mới bên phải, và di chuột lên thẻ Dock sẽ hiển thị tạm cửa sổ trên màn hình trước khi nhấp. Quản lý tính năng và quyền trong Cài đặt.
- **Ghi chú theo ngữ cảnh/họp:** Giữ phím ghi chú và lắc để gắn trang/cửa sổ/màn hình. Sự kiện có liên kết đếm 10 phút trước; tham gia, tạo hoặc nối ghi chú. Quản lý ở kệ.
- **Lắc để thả:** Lắc con trỏ khi kéo tệp để hiện vùng thả; cử chỉ này có công tắc riêng trong Cài đặt.
- **Đầu ra âm thanh và tùy chọn trình phát:** Chọn thiết bị đầu ra trong vùng đa phương tiện. Cài đặt cho phép chọn nguồn tự động hoặc trình phát ưu tiên, bố cục gọn và điều kiện dừng âm thanh môi trường.
- **Hạn mức và đặt lại AI:** Theo dõi AI và Cài đặt hiển thị hạn mức tài khoản được hỗ trợ, thời gian lấy mẫu, thời gian đặt lại và cảnh báo sắp hết, gồm các cửa sổ 5h/7d có sẵn và ngân sách Grok Build bằng USD. Dữ liệu này tách biệt với lịch sử token được ghi tại máy. Hạn mức Gemini và Claude/GPT của Antigravity có theo dõi, hiển thị và cảnh báo riêng. Hạn mức trò chuyện Gemini App dùng Cookie web của tài khoản Google đã chọn; Gemini CLI được theo dõi riêng. Lịch sử token bao gồm mức sử dụng được lưu trong cơ sở dữ liệu cuộc trò chuyện cục bộ của Antigravity. Mục theo dõi AI hiển thị các bot Rakazo Desktop đang chạy. Zisla nhập lịch sử token đã lưu từ bản cài đặt gốc trên máy vào Pi kể cả khi đóng ứng dụng. Grok Build nhập các lượt hoàn tất từ ~/.grok/sessions. Ngày và mô hình gốc được giữ nguyên, không tính trùng khi quét lại. Grok Build nhập tối đa 168 ngày sử dụng lần đầu, sau đó đọc các thay đổi tăng dần với phần chồng lấn 24 giờ. “Cảnh báo hạn mức thấp” là thông báo tạm thời và tự động đóng. Để hạn mức luôn hiển thị, hãy bật “Thông tin hạn mức luôn hiển thị” trong Cài đặt → AI. Tùy chọn này có trên đảo ở vị trí tùy chỉnh, cũng như Chế độ phần khuyết hoặc Vị trí camera khi bật “Đảo nổi khi thu gọn”. Chế độ hiển thị liên tục vẫn bật khi tác vụ AI kết thúc. Bạn vẫn có thể bật tắt hạn mức khi thiếu thông tin xác thực. Trạng thái nhà cung cấp cho biết có cần đăng nhập hoặc dùng tài khoản liên kết để tính phí không. Cài ứng dụng hoặc CLI trước khi bật theo dõi. Lưu Cookie trang web trước khi bật hạn mức tương ứng. Theo dõi và hiển thị Gemini cùng Claude/GPT trong Antigravity vẫn tách biệt. Với Gemini App, lưu Cookie từ gemini.google.com/usage của bất kỳ tài khoản Google nào muốn theo dõi; Gemini CLI độc lập. Delta và Zed dùng chung ngân sách cho các mô hình do Zed lưu trữ. Trong mục “Zed / Delta”, hãy lưu Cookie từ dashboard.zed.dev cho tài khoản bạn dùng trong Delta. Cookie mới thay thế Cookie cũ và xác định tài khoản được theo dõi cho cả Zed và Delta. Khi tắt giám sát hạn mức, phần Cài đặt vẫn hiển thị trạng thái đăng nhập đã phát hiện. GPT và Codex dùng proxy trong Cài đặt → Mạng khi proxy được bật. Cursor hiển thị thành Grok Build và giữ nguyên cài đặt hiện có. Cài đặt hoặc cập nhật Antigravity CLI (agy) riêng với Gemini CLI. Xem hạn mức của agy trong mục Antigravity. Copilot CLI và Qoder có thể dùng phiên đăng nhập trên máy. Nhấp vào biểu tượng chìa khóa để cấp quyền truy cập cho tài khoản hoặc khu vực đã chọn. Antigravity.app được ưu tiên hơn Gemini.app khi cả hai cùng chạy và chỉ quay về Gemini.app hoặc CLI agy khi Antigravity.app không khả dụng. Hạn mức tháng bên thứ ba của Google AI Ultra đã đăng nhập hiển thị riêng là OpenCode · Gemini, Pi · Gemini, Hermes Agent · Gemini, omp · Gemini, OpenClaw · Gemini và fx · Gemini (biểu tượng chìa khóa để cấp quyền Keychain cho fx); Amp · Gemini chưa có endpoint cục bộ được xác minh. Các cuộc trò chuyện Antigravity đang chạy (conversation_summaries.db, gộp tác nhân con đang hoạt động về phiên gốc) và phiên OpenCode v2 (session_v2) được theo dõi trực tiếp từ cơ sở dữ liệu SQLite cục bộ chỉ đọc.
- **Cấu hình thả tệp** — Cấu hình thả tệp được bật mặc định. Thiết lập trong Cài đặt → Thông tin → Khác → Kệ tạm. Đặt tên và chọn sao chép vào thư mục, di chuyển vào thư mục, Thùng rác, ZIP, chuyển đổi ảnh, đổi kích thước ảnh, chuyển đổi âm thanh hoặc Chuyển qua mạng nội bộ. Chọn thư mục đích cho thao tác xuất tệp. Thả tệp vào cấu hình trên kệ hoặc cửa sổ mở khi lắc con trỏ, hoặc chọn tệp trên kệ rồi bấm cấu hình. Di chuyển và Thùng rác chỉ nhận tệp gốc. Thao tác chuyển vào Thùng rác yêu cầu xác nhận. Tham chiếu trên kệ sẽ được xóa sau khi di chuyển thành công. Ảnh được thu nhỏ theo tỷ lệ tới cạnh dài nhất đã chọn, ảnh nhỏ giữ nguyên kích thước và kết quả được lưu dưới dạng PNG. Âm thanh được chuyển sang định dạng đã chọn, mặc định là M4A. Chuyển qua mạng nội bộ mở cửa sổ chia sẻ. Bấm Bắt đầu chia sẻ để tạo liên kết. Tệp có sẵn ở đích được giữ nguyên và tên tệp mới được đánh số. Chuyển đổi và đổi kích thước ảnh cần libvips trong mục thành phần phụ thuộc. Chuyển đổi âm thanh cần FFmpeg và ffprobe.
- Bấm “Xóa hết kệ tạm” trên thanh công cụ rồi xác nhận để xóa mọi mục. Tệp gốc vẫn còn trong Finder.

- Bảng lệnh được bật theo mặc định. Quản lý công tắc tại Cài đặt → Tính năng → Cửa sổ. Cấu hình phím tắt và Phím tắt của Apple tại Cài đặt → Thông tin → Khác, trang cuối trong nhóm Thông tin. Các lựa chọn và phím tắt đã lưu được giữ nguyên. Phím tắt mặc định là ⇧⌘S. Bạn có thể ghi phím tắt toàn hệ thống khác, chẳng hạn ⌘K. Nhấn lại phím tắt này hoặc nhấn Esc để đóng Bảng lệnh. Dùng ↑ và ↓ để di chuyển và Return để chọn. Tìm kiếm bằng bất kỳ ngôn ngữ nào được hỗ trợ hoặc dùng pinyin tiếng Trung như baochiliangping, bao chi liang ping hay chữ cái đầu bclp. Chọn Giữ Sáng để mở công tắc tương ứng trong Hộp công cụ. Nhấp vào × để xóa nội dung tìm kiếm và hiện lại danh sách đầy đủ. Bảng lệnh dùng kiểu kính mờ hoặc Liquid Glass theo cài đặt của đảo, với phần trên màu đen và phần dưới trong mờ. Để chụp bảng lệnh đang mở, nhấn phím tắt chụp màn hình của Zisla và kéo để chọn vùng chứa bảng lệnh. [Bảng lệnh](https://wzz6423.github.io/zisla/help.html?lang=vi#guide-command-palette) Nút × vẫn hiển thị khi ô tìm kiếm trống. Sau khi xóa, tiêu điểm vẫn ở ô tìm kiếm. Tại Cài đặt → Thông tin → Khác, bật Phím tắt của Apple để hiện các phím tắt có sẵn trên máy Mac này. Chọn một mục để chạy.

- Đảo mở rộng và các bề mặt kính dùng chung (như Bảng lệnh và Tác vụ nhanh) tuân theo Cài đặt → Chung → Giao diện ở cả chế độ Liquid Glass và Kính Mờ: chế độ Sáng chuyển dần xuống phần đáy trong mờ hơi trắng sáng hơn, còn chế độ Tối chuyển dần xuống màu xám khói (giữ dải chuyển màu đục tương ứng khi bật Giảm độ trong suốt).
- Trong Cài đặt → Cài đặt chung → Kiểu Dynamic Island, mục “Cảnh sắc bốn mùa, lễ hội & thành phố” (tắt theo mặc định) thêm điểm nhấn nhỏ gọn ở hai góc tự động theo mùa hiện tại, lễ hội và ngôn ngữ ứng dụng (cùng hiệu ứng thời tiết trực tiếp nhẹ nhàng ở ô tìm kiếm và phần đầu Cài đặt khi bật thời tiết), đứng yên khi bật Giảm chuyển động.
- Trong Cài đặt → Cài đặt chung → Cử chỉ bàn di chuột, cả ba cử chỉ hai ngón đều bật mặc định và có thể bật/tắt riêng: vuốt ngang ở thanh đầu để chuyển mô-đun đã bật (hỗ trợ RTL), vuốt ngang trên thanh phương tiện thu gọn để chuyển bài và vuốt ngang trên thông báo tạm thời hoặc HUD thu gọn để đóng ngay. Không bao giờ chiếm quyền cuộn danh sách, thanh trượt hay vòng xoay cơ học và tôn trọng Giảm chuyển động.

- Trong Cài đặt → AI → CLI và Skills, bật tự động cập nhật cho các CLI đã cài có hỗ trợ kiểm tra phiên bản khi cần. Trong Skills, chọn đích đồng bộ và “Liên kết tượng trưng” hoặc “Sao chép tệp”; dùng “Đồng bộ Skills Ngay” để cập nhật các bản sao. Cấu hình mới tắt tự động cập nhật CLI và các đích đồng bộ. Các công tắc cho đích đồng bộ và Skills đã tìm thấy nằm ở cuối mỗi hàng.
- Đích đồng bộ Skills bao gồm thư mục người dùng mặc định của mọi Agent được quản lý và mặc định đều tắt. GLM Coding dùng chung Claude Code (~/.claude/skills). Grok dùng ~/.grok/skills; OpenCode dùng ~/.config/opencode/skills; Pi dùng ~/.pi/agent/skills.
- Trong Cài đặt → Thông tin hệ thống, bật “Riêng biệt”, “Gộp” (hai hàng) hoặc cả hai. “Biểu tượng trạng thái gộp” gộp pin, Wi-Fi và một chỉ số trực tiếp; nhấp để mở giám sát hệ thống. Đảo ở vị trí tùy chỉnh cũng có thể hiển thị các biểu tượng này.
- Trong Cài đặt → Mạng, bật proxy http, https, socks5 hoặc socks5h cho lệnh và kiểm tra cập nhật CLI AI, quản lý thành phần phụ thuộc và công cụ đề xuất, cùng tải nội dung đa phương tiện. Trạng thái kết nối kiểm tra máy chủ và cổng proxy. Khi bật, proxy này cũng dùng cho truy vấn hạn mức GPT và Codex.
- Sau khi sao chép lệnh shell, chọn “Chạy ở tiền cảnh” để chạy trong Terminal hoặc iTerm, hoặc “Chạy trong nền” để chạy ẩn. Chỉ sao chép sẽ không thực thi lệnh. Chạy ở tiền cảnh có thể yêu cầu quyền Tự động hóa.

### Thứ tự phím Thao tác Nhanh

Cửa sổ Thao tác Nhanh gán `Command+1` đến `Command+9`, rồi `Command+0`, theo thứ tự hành động hiện tại. Phím kích hoạt mặc định bổ sung của cấu hình mới là `Command+N`, chạy hành động đầu tiên; `Command+Delete` đóng cửa sổ. Thiết lập phím kích hoạt, nút chuột bên và thứ tự hành động trong Cài đặt. Nâng cấp giữ mọi tổ hợp đã lưu rõ ràng, gồm `Command+1` cũ, phím tự đặt và trạng thái xóa phím kích hoạt; chỉ cấu hình mới hoặc thiếu trường kích hoạt mới dùng `Command+N`.

### Nơi lưu

Cài đặt → Nơi lưu cho phép chọn thư mục riêng cho tải xuống, ảnh chụp màn hình, công cụ ảnh, ghi hình, PDF, Thao tác Nhanh và bản tin hằng ngày. Cấu hình mới mặc định dùng thư mục con của `~/Downloads`: `picture` cho ảnh chụp/ảnh, `video` cho ghi hình, `pdf`, `quick` và `daily`. Công cụ âm thanh dùng hộp thoại xuất để chọn tệp hoặc thư mục. Tệp trên kệ giữ tham chiếu đến bản gốc; ảnh cất và trạng thái ghi chú theo ngữ cảnh được quản lý cục bộ trong `~/Library/Application Support/zisla`, còn dự án ghi dùng thư mục ghi hình. Nội dung ghi chú nhanh nằm trong Apple Notes.

[Trợ giúp và từng bước](https://wzz6423.github.io/zisla/help.html?lang=vi#help) — Trợ giúp người dùng trình bày nơi mở tính năng, các bước, quyền và vị trí lưu.

### Phím tắt và cất ảnh màn hình

Sau khi ghim ảnh, bắt đầu chụp màn hình lần nữa rồi đưa con trỏ lên ảnh đã ghim để vùng chọn tự khớp với cửa sổ ảnh.

Kết quả nhận dạng văn bản có khoảng cách bên dưới biểu tượng và ở hai bên, đồng thời tự xuống dòng khi dòng quá dài. Hộp thoại có giới hạn chiều cao; kết quả dài có thể cuộn lên xuống bên trong. Sao chép giữ nguyên toàn bộ văn bản. Biểu tượng kết quả có các góc bo tròn. Mép cuộn trong kết quả nhận dạng văn bản và phần cài đặt mờ dần; khi cuộn đến đầu hoặc cuối, dòng đầu hoặc dòng cuối sẽ hiển thị rõ nét. Danh sách thư, danh sách ghi chú và trình sửa ghi chú trong Đảo Động cũng dùng hiệu ứng mép cuộn mềm tương tự. Văn bản làm mờ cũng nhạt dần vào nền một cách mượt mà, không có đường phân cách rõ hoặc mép cắt đột ngột. Vùng chuyển tiếp trong trình sửa ghi chú được mở rộng và cũng áp dụng cho phần trên của mỗi trang Đảo Động cùng cả hai ngăn cài đặt. Cửa sổ kết quả nhận dạng văn bản mở ở giữa vùng khả dụng của màn hình hiện tại. Tính năng chụp khớp cửa sổ cũng bao gồm cửa sổ Cài đặt của zisla.

Mũi tên mặc định dùng kiểu “Thuôn dần”. Bộ chọn kiểu hiển thị “Thuôn dần” bên trái và “Đường thẳng” bên phải.

**Stash** giữa **Pin** và **Copy** lưu ảnh cuối đã sửa, gồm chú thích/chụp cuộn hoàn tất, vào khay không sao chép bảng nhớ. PNG và metadata ứng dụng gốc/thời gian lưu SQLite tại máy, còn sau khởi động lại. **Stashed screenshots** chỉ hiện các thẻ đó.

Tùy chọn “Cho phép chỉnh sửa lại ảnh chụp đã lưu tạm” được bật mặc định. Chọn “Tiếp tục chỉnh sửa” trên thẻ ảnh chụp ở kệ. “Áp dụng chỉnh sửa” cập nhật đúng mục đó và giữ cửa sổ chỉnh sửa mở. Khi bật tùy chọn, ảnh gốc và chú thích được lưu trên máy Mac này. Xóa ảnh chụp đã lưu tạm cũng xóa cả ảnh gốc lẫn chú thích. Thao tác sao chép và xuất sử dụng PNG đã chỉnh sửa. Khi tắt tùy chọn, ảnh mới chỉ lưu ở dạng PNG. Ảnh gốc đã lưu vẫn được giữ lại. Dùng “Chọn màu” để lấy mẫu màu và sao chép mã HEX. Đảo động hiện thông báo “Đã sao chép vào clipboard” sau khi sao chép ảnh hoặc màu.

**Highlighter** sau **Brush** tô bán trong suốt; đường đầu và dấu tròn mặc định giữ, tắt ở menu. **Extract** sau **Blur** trích chủ thể/nền macOS hoặc vùng vẽ tay. Nhiều vòng gộp vùng, có Select All/Clear; pixel không chọn trong suốt, có hoàn tác. Góc mặc định bán kính 0; kéo nút trên vùng hoặc **Corner radius**, nhãn kích thước `r`. PNG góc trong suốt; về 0 khôi phục pixel gốc.

Khi chọn vùng chụp màn hình, trỏ vào một màu và nhấn `C` để sao chép giá trị HEX; bảng màu hiển thị phím tắt này. Sau khi sao chép, “Đã sao chép” tạm thay gợi ý, sau đó gợi ý xuất hiện trở lại.

Trong trình sửa ảnh chụp màn hình hoặc hình ảnh, chọn Hình chữ nhật hoặc Bút tô sáng. Nhấn `Control+C` để bật hoặc tắt Chọn vùng thông minh. Di chuột để xem trước văn bản, liên kết hoặc vùng chữ nhật được nhận diện trên máy Mac này. Nhấp vào kết quả. Kéo từ dòng này sang dòng khác để vùng chọn bám theo chỗ xuống dòng. Khi không chọn một đoạn văn bản, bạn vẫn có thể tự kéo khung chữ nhật. Trong tùy chọn Hình chữ nhật, Bán kính góc nằm cùng hàng với màu và độ dày nét. Góc mặc định là góc vuông. Hình dạng được giữ khi xuất PNG và khi lưu để sửa tiếp. Sau khi chọn văn bản bằng Chọn vùng thông minh, kéo hai tay nắm ở đầu và cuối để điều chỉnh phạm vi; các tay nắm sẽ tự căn theo ranh giới văn bản. Hình chữ nhật và hình elip mặc định có viền đỏ và nền trong suốt. Chọn viền hoặc màu tô, sau đó dùng màu có sẵn, bảng màu hoặc ống hút màu. Bạn cũng có thể kéo tay nắm ngay trên hình chữ nhật đang chọn để chỉnh bán kính góc. Bạn có thể xoay hình elip bằng tay nắm xoay. Khi chọn mũi tên, thanh trượt độ dày hiển thị độ dày nét hiện tại và áp dụng thay đổi ngay.

Mở Làm mờ trên thanh công cụ của trình sửa ảnh chụp màn hình, rồi chọn Che thông tin thông minh. Quá trình quét bắt đầu ngay khi chọn. Nếu không tìm thấy nội dung phù hợp, tùy chọn Che thông tin thông minh vẫn được chọn và ảnh chụp màn hình không thay đổi. Lọc kết quả trong Danh mục ở bên phải. Bạn có thể di chuyển hoặc xóa riêng từng vùng. Chọn email, số điện thoại, địa chỉ IP, địa chỉ web, thẻ thanh toán hoặc khóa truy cập. Chọn Làm mờ hoặc Khảm rồi chỉnh cường độ. Quét văn bản nhanh chỉ chạy trên máy Mac này khi bạn khởi động. Nhận diện văn bản có thể bỏ sót nội dung; hãy kiểm tra từng vùng trước khi chia sẻ. Sao chép và xuất dùng ảnh đã áp dụng hiệu ứng. Khi bật lưu ảnh để chỉnh sửa lại, ảnh gốc và chú thích vẫn nằm trên máy Mac này. Khảm thay vùng được che bằng các khối tổng hợp mờ đục thay vì lấy mẫu điểm ảnh gốc.

| Ngữ cảnh | Thao tác | Phím mặc định |
| --- | --- | --- |
| Toàn cục | Chụp màn hình | `Control+1` |
| Toàn cục | Chụp cuộn | `Control+2` |
| Trình sửa ảnh | Ghim | `Control+1` |
| Trình sửa ảnh | Cất khay | `Control+2` |
| Trình sửa ảnh | Chữ nhật | `Control+3` |
| Trình sửa ảnh | Elip | `Control+4` |
| Trình sửa ảnh | Cọ | `Control+5` |
| Trình sửa ảnh | Tô sáng | `Control+6` |
| Trình sửa ảnh | Mũi tên | `Control+7` |
| Trình sửa ảnh | Số | `Control+8` |
| Trình sửa ảnh | Chữ | `Control+9` |
| Trình sửa ảnh | Làm mờ | `Control+0` |
| Trình sửa ảnh | Trích xuất | `Control+A` |
| Trình sửa ảnh | Chụp cuộn | `Control+B` |
| Trình sửa ảnh | Chọn vùng thông minh | `Control+C` |
| Trình sửa ảnh | Sao chép | `Enter` |
| Trình sửa ảnh | Lưu | `Command+S` |
| Trình sửa ảnh | Hoàn tác | `Command+Z` |
| Trình sửa ảnh | Làm lại | `Command+Shift+Z` |

Cài đặt ảnh chụp hiển thị và ghi lại phím toàn cục cùng phím của trình sửa. Sao chép, Lưu, Hoàn tác và Làm lại được hiển thị nhưng không thể ghi lại. Phím do người dùng ghi được giữ khi nâng cấp; Pin là thao tác trong trình sửa, không phải phím toàn cục riêng, nhưng mục menu vẫn có.

Phím mặc định của trình sửa theo thứ tự thanh công cụ: `Control+1` đến `Control+9`, rồi `Control+0`, `Control+A`, `Control+B` và các chữ tiếp theo. Việc phân bổ bỏ `Q`, `M`, `N` và `W`: nhấn nhầm Command có thể thoát ứng dụng, thu nhỏ, mở hoặc đóng cửa sổ. Người dùng vẫn có thể ghi các tổ hợp này.

Khi nâng cấp, bố cục cũ chưa chỉnh, gồm bố cục Pin/Stash trước đây, chuyển một lần sang mặc định trên. Nếu bất kỳ phím chụp nào đã được tùy chỉnh, bố cục hiện tại được giữ. Khi phím mặc định của thao tác mới xung đột, nó chọn tổ hợp Control còn trống theo cùng thứ tự an toàn. Các tổ hợp ban đầu này cũng có thể ghi lại.


Pin phụ kiện, danh mục ứng dụng và lịch được làm mới mỗi 180 giây theo thời điểm so le. Lời nhắc theo khoảng đã chọn, mặc định 45 phút, và phản hồi sự kiện đánh thức cùng khóa màn hình.

### Chuyển động và phản hồi xúc giác

Nhấp đúp vào nội dung của một mục trong lịch sử bảng nhớ tạm để sao chép; dấu kiểm hiện nhanh trên dòng đó. Bàn di chuột Force Touch cũng có thể tạo phản hồi xúc giác nhẹ. Thêm hoặc bỏ yêu thích sẽ hiện xác nhận ngắn ở phía trên, kể cả khi mục yêu thích cuối cùng biến mất. Ghi chú nhanh dùng hiệu ứng chọn kính di chuyển giống thanh bên Cài đặt. Nút thao tác phẳng hiện nền và thu nhỏ khi nhấn; phần trăm âm lượng không tắt tiếng trong bộ trộn dùng chữ có độ tương phản cao hơn. Bộ lọc bảng nhớ tạm nằm giữa thanh tiêu đề. Trong chế độ Liquid Glass, thao tác kéo có hiệu ứng khúc xạ màu giống Cài đặt. Trang hiện ngay khi đảo mở rộng, còn chuyển mô-đun vẫn giữ hiệu ứng trượt và mờ dần. Trên bảng pin, dải màu chuyển động nhẹ nhàng theo hướng truyền điện. Khi bật Giảm chuyển động, dòng đứng yên nhưng số liệu vẫn cập nhật và nút giữ nền nhấn mà không đổi kích thước. Nếu tra tên địa điểm thất bại sau khi lấy vị trí, thời tiết giữ tọa độ; hủy vẫn dừng yêu cầu. Khi tải thêm lịch sử, thanh cuộn nằm trên danh sách mà không chừa cột trống. Khi chuyển trang, danh sách trở về đầu. Khi xóa một mục, mục đó mờ dần; khi bật Giảm chuyển động, mục đó biến mất ngay.

## Bắt đầu nhanh

Trừ khi có ghi chú khác, hãy chạy các lệnh SwiftPM và `Scripts/` bên dưới từ thư mục `mac/`.

### Môi trường

- macOS 14 trở lên để chạy ứng dụng
- Dùng Xcode 27.2 (Swift 6.4.2 và SDK macOS 27.2) cùng Metal Toolchain trên máy Mac dùng chip Apple để biên dịch và kiểm thử trong cùng môi trường với CI.
- Tùy chọn `yt-dlp` và `ffmpeg`; Office sang PDF cần LibreOffice/OpenOffice

Nếu `xcrun --find metal` không tìm thấy trình biên dịch, hãy chạy `xcodebuild -downloadComponent MetalToolchain`.

Homebrew:

```bash
brew install yt-dlp ffmpeg
brew install --cask libreoffice
```

### Chạy mã nguồn

```bash
swift run zisla
```

Ứng dụng khởi động như tiện ích thanh menu. Đưa con trỏ vào vùng 6 px ở giữa mép trên của màn hình hiện tại để mở đảo, hoặc chọn “Show Island” từ biểu tượng thanh menu.

Để thử khoảng thời gian 5 giây trong bản gỡ lỗi, chạy `ZISLA_DEBUG_PET_ROTATION_SECONDS=5 make run` tại thư mục gốc của kho mã, bật “Luân phiên ngẫu nhiên” và chọn ít nhất hai thú cưng. Chạy `make update` mà không đặt biến để khôi phục khoảng thời gian đã lưu.

### Ghi hiệu năng ứng dụng

Chạy từ thư mục gốc kho mã trên macOS với Python 3. Khởi động bản gỡ lỗi bằng `make run` hoặc mở bản chính thức đã cài. Khi không có tiến trình phù hợp, tập lệnh ghi `waiting` và theo dõi các lần mở, khởi động lại sau đó.

```bash
python3 -B mac/Scripts/monitor-performance.py --variant debug --output ~/Desktop/zisla-debug.jsonl
python3 -B mac/Scripts/monitor-performance.py --variant release --interval 2 --samples 60 --output ~/Desktop/zisla-release.jsonl
```

Bỏ `--variant` để ghi cả hai bản. Chỉ cách chọn theo phiên bản mới theo dõi các lần khởi động lại. `--pid 12345` ghi một tiến trình đang chạy có dữ liệu đọc được và các tiến trình con. Việc ghi dừng khi tiến trình kết thúc hoặc PID được dùng lại. Chu kỳ mặc định là một giây; `--samples` giới hạn số khoảng. `Ctrl+C` hoặc `SIGTERM` dừng ghi. Thư mục cha được tạo, tệp có sẵn bị từ chối và tệp mới chỉ chủ sở hữu được truy cập (`0600`).

Trường siêu dữ liệu `total_fields` liệt kê các chỉ số tổng hợp trong `totals`.

JSONL gồm siêu dữ liệu và các mẫu có thời gian được ghi ngay, kèm dữ liệu từng tiến trình và tổng: mức dùng CPU (100% = một lõi), thời gian CPU, chu kỳ, lệnh, CPI theo khoảng (chu kỳ trên lệnh), bộ nhớ thường trú/vật lý/khóa/ảo/đỉnh, tổng và tốc độ đọc/ghi đĩa, ghi logic, chênh lệch và tốc độ TCP/UDP, luồng/luồng đang chạy, ưu tiên, lỗi trang/nạp trang, chuyển ngữ cảnh, lời gọi Mach/Unix, thông điệp IPC và đánh thức. `libproc` cung cấp chỉ số tiến trình và đổi nhịp CPU Mach ra giây; `nettop` cung cấp chênh lệch mạng trong khoảng đã đặt.

Bộ đếm không có, dòng mạng bị thiếu và tổng không đầy đủ là `null`; lỗi vẫn nằm trong mẫu. CPI tùy phần cứng và macOS. Tiến trình con được tìm lại mỗi khoảng; dịch vụ tách rời/XPC và tiến trình ngắn kết thúc giữa các mẫu không được quy hết. Không có GPU, FPS hay công suất theo watt. Ghi dữ liệu tăng tải. Nhật ký chứa đường dẫn tệp thực thi, không chứa đối số hay địa chỉ mạng.

### Xây `.app`

```bash
Scripts/generate-icon.sh
Scripts/build-app.sh
open "dist/zisla.app"
```

Đóng gói helper `yt-dlp` chính thức:

```bash
Scripts/fetch-yt-dlp.sh
Scripts/build-app.sh
```

`fetch-yt-dlp.sh` tải phiên bản độc lập chính thức được cố định của `yt-dlp_macos`, đối chiếu `SHA2-256SUMS` chính thức và kiểm tra khả năng giả lập trình duyệt ngoại tuyến trước khi cài vào `Tools/yt-dlp`. Bản này tích hợp `curl_cffi` và curl-impersonate; Homebrew tự cài curl-impersonate làm phụ thuộc của công thức yt-dlp. Zisla kiểm tra khả năng giả lập trước khi thay Helper do mình quản lý và giữ bản cũ nếu xác thực thất bại.

## Tích hợp AI

### Phát hiện tự động

zisla đọc trạng thái phiên cục bộ công khai hoặc ổn định của công cụ được hỗ trợ, chỉ trích sự kiện có cấu trúc và siêu dữ liệu cần để xác định trạng thái tác vụ. Không đọc lời nhắc hay nội dung câu trả lời.

| Môi trường | Phát hiện |
| --- | --- |
| OpenAI / Anthropic | Codex CLI/Desktop, Claude Code và môi trường chứa |
| GitHub / Google / xAI | GitHub Copilot CLI/VS Code, Gemini CLI/Desktop, Grok CLI |
| Độc lập/khu vực | Pi, Kimi Code, Qwen Code, Qoder, ZCode Desktop/CLI, TRAE, OpenCode, Harnext/Harness, WorkBuddy |

Chờ phê duyệt hoặc câu trả lời được hiển thị màu vàng, lỗi công cụ/lệnh màu đỏ, chạy bình thường màu xanh; các nguồn đồng thời được nhóm theo thứ tự đỏ, vàng, xanh. Tiến trình phụ Qwen chỉ được coi là hoạt động khi PID còn sống, tránh báo trạng thái cũ sau khi thoát.

Ứng dụng chat không lưu sự kiện không thể phân biệt mở nhàn rỗi và tạo đáp án. Dùng hook `zislactl` bên dưới cho những ứng dụng như ChatGPT; zisla không giả hoạt động từ tiến trình thường trú.

### Giao thức cục bộ `zislactl`

`zislactl` ghi trạng thái tác vụ và lịch sử sử dụng vào SQLite:

```text
~/Library/Application Support/zisla/ai-state.sqlite
```

Lịch sử sử dụng vẫn còn sau khởi động lại, cập nhật thay ứng dụng và xóa tác vụ. Chỉ việc người dùng xóa dữ liệu ứng dụng thủ công mới làm mất lịch sử.

Ví dụ:

```bash
swift run zislactl update \
  --id build-42 \
  --provider claude \
  --title "Refactor index" \
  --progress 68 \
  --detail "17/25"

swift run zislactl usage \
  --provider claude \
  --input-tokens 12400 \
  --output-tokens 2100 \
  --model claude-opus-4-8

swift run zislactl finish --id build-42 --detail "Complete"
```

Nhà cung cấp chuẩn gồm `claude`, `codex`, `gemini`, `grok`, `gpt`, `copilot`, `kimi`, `qwen`, `coder`, `zcode`, `trae`, `opencode`, `pi`, `harness` và `doubao`; bí danh phổ biến được chuẩn hóa tự động. Có thể gọi từ hook công cụ, trình bao shell hoặc tập lệnh tác vụ.

Danh sách tác vụ AI và trạng thái thu gọn dùng logo chính thức của từng công cụ để nhận diện nguồn.

Xem [tham chiếu CLI](Docs/cli-reference.md).

Thẻ trạng thái gửi qua zislactl hiển thị trực tiếp trên Trang chủ của đảo, kèm thao tác nhanh tùy chọn.

Tùy chọn “Phê duyệt và trả lời nhanh AI trong đảo” (Cài đặt → AI) tắt theo mặc định. Khi bật, dòng tác vụ AI đang chờ (`blocked`) hiển thị nút Cho phép, Từ chối và trả lời nhanh để xếp phản hồi có cấu trúc cục bộ cho hook `zislactl` mà không đọc prompt hay nội dung trả lời.

## Tiến độ tải trình duyệt

zisla theo dõi thông tin tiến độ tệp công khai của macOS trong Downloads và kết hợp đuôi tệp tạm, thuộc tính mở rộng của nguồn tải cùng trình duyệt đang chạy để nhận diện nguồn. Không đọc cơ sở dữ liệu lịch sử hoặc gửi yêu cầu mạng để xác định tiến độ; dấu hoàn thành còn khoảng ba giây. Thao tác Nhanh dùng cùng nguồn sự kiện, cung cấp Open Folder khi chuyển thành công đến vị trí cuối. Thời gian thông báo theo cài đặt Thao tác Nhanh; thông báo sao chép hoặc chuyển mới nhất thay thông báo trước.

Phần mở rộng dùng chung .part được gán cho Firefox sau khi kiểm tra các handle tệp mở để ghi ở chế độ nền. Nếu không thể kiểm tra tiến trình, Firefox phải đang chạy. Khi tệp tạm biến mất, thẻ ẩn sau khoảng 0,5 giây và giữ thông tin để xác nhận hoàn tất sau đó.

## Trình tải

Tệp thực thi được tìm theo thứ tự:

1. `zisla.app/Contents/Helpers/yt-dlp`
2. `/opt/homebrew/bin/yt-dlp`
3. `/usr/local/bin/yt-dlp`
4. `~/.local/bin/yt-dlp`

URL được truyền vào `Process` bằng giá trị argv riêng, không qua shell. Cấu hình lúc chạy và plugin bị bỏ qua, `--exec` bị tắt, giới hạn một mục được áp dụng, và tệp cuối được kiểm tra nằm trong thư mục được cấp quyền.

Thiếu `ffmpeg`:

- Video ưu tiên AVC/MP4 và M4A rồi AVFoundation gói MP4; tệp đơn giữ nguyên.
- Âm ưu tiên M4A hoặc giữ gốc.
- Khi yt-dlp nhận HTTP 412, không tìm thấy định dạng hoặc không có tại máy, Bilibili dùng API chỉ đọc để lấy rãnh DASH và cùng quy trình đóng gói gốc, không cài công cụ khác.

## Ghi chú

Ghi chú Markdown trong đảo dùng Apple Notes làm nguồn dữ liệu duy nhất. Bạn có thể tạo, xem, sửa và xóa ghi chú có sẵn, thay vì chỉ thêm ghi chú mới.

- **Danh sách:** Khi mở, JXA (`osascript -l JavaScript`) đọc tiêu đề và ngày sửa các ghi chú chưa xóa, sắp xếp theo lần sửa mới nhất. Quay lại từ Notes làm mới danh sách; ghi chú trong Recently Deleted bị ẩn. Chọn ghi chú để sửa, làm mới, tạo ghi chú hoặc xóa từ menu ngữ cảnh.
- **Xem và sửa:** AppleScript đọc `plaintext` của ghi chú đã chọn, tức mã nguồn Markdown, vào trình sửa. `TextEditor` gốc ghi thay đổi trở lại sau khoảng 0,8 giây ngừng nhập để tránh gọi AppleScript mỗi lần nhấn phím. Ghi chú mới được tạo trong Apple Notes và chọn tự động.
- **Xem trước:** Bộ phân tích khối có sẵn kết xuất tiêu đề, danh sách không thứ tự/có thứ tự/tác vụ, trích dẫn, khối mã có hàng rào, đường phân cách, chữ đậm, nghiêng, mã nội dòng, gạch bỏ và liên kết thành `AttributedString`.
- **Lưu trữ:** Mã nguồn Markdown được lưu bằng văn bản thuần trong `body`, với ký tự HTML được xử lý thoát và dòng trống được giữ. Đọc `plaintext` khôi phục mã nguồn; Apple Notes hiển thị văn bản thuần, không kết xuất Markdown.
- **Quyền:** Lần đọc hoặc ghi đầu tiên kích hoạt yêu cầu tự động hóa macOS cho Apple Notes; từ chối sẽ trả thông báo lỗi trong danh sách hoặc trình sửa.

Mô-đun Ghi chú không giữ bản sao cục bộ thứ hai; Apple Notes là hệ thống lưu trữ.

## Quyền và riêng tư

- **Lịch:** Quyền Lịch và Lời nhắc được yêu cầu riêng khi mở lần đầu; sự kiện và lời nhắc được làm mới sau tạo, xóa hoặc hoàn thành.
- **Vị trí:** Xin một lần không theo dõi; tìm/lưu/xóa nơi khác Cài đặt.
- **Tệp:** Bookmark giới hạn quyền; chuyển không chép gốc.
- **Bảng nhớ:** Cài đặt mới bật lịch sử và Thao tác nhanh (quản lý phát hiện liên kết tại máy) bằng công tắc riêng. Mỗi `changeCount` tối đa một liên kết tại máy; không log query, không clear/declare/write, không thay bảng nhớ liên thiết bị.
- **Thao tác Nhanh:** Cục bộ mỗi `changeCount` và tải/AirDrop xong; modifier/chuột bên có thể cần theo dõi đầu vào. Cử chỉ sao chép còn gửi ⌘C tổng hợp cần Accessibility. Nhận không mạng, mở/tìm/dịch/lưu chỉ nhấp/phím. Danh sách chặn/loại cho sao chép, công tắc chung cả chuyển.
- **Trạng thái AI:** Phát hiện tự động chỉ đọc sự kiện có cấu trúc và siêu dữ liệu hoạt động cục bộ cần để xác định trạng thái tác vụ.
- **Giọng nói:** Chỉ truy cập micrô và nhận dạng sau hành động rõ ràng của người dùng. Ghi âm, bản chép gốc và văn bản đã xử lý được quản lý tại máy; văn bản chỉ gửi đến mô hình cục bộ, nhà cung cấp từ xa hoặc hồ sơ CLI đã chọn, còn thông tin đăng nhập từ xa được giữ trong cơ sở dữ liệu riêng.
- **Bluetooth và thiết bị:** Chỉ đọc mức pin phụ kiện và thiết bị di động Apple tin cậy khi phần Pin trong Hệ thống đang mở.
- **Camera/đầu vào:** Gương và phòng thu yêu cầu quyền truy cập camera. Quản lý quyền truy cập camera của LipSense trong Cài đặt → Quyền. Âm thanh bàn phím, thống kê, vệ sinh bàn phím và thao tác bằng phím bổ trợ hoặc nút chuột bên dùng quyền giám sát đầu vào. Dữ liệu thống kê được lưu trên máy và mỗi tính năng có công tắc riêng.
- **Màn hình/âm:** Ảnh/ghi/xem cần Screen Recording; nguồn chọn lưu tại máy, micrô/camera chỉ khi bật. Trộn macOS 14.4+ System Audio Recording và Core Audio tap.
- **Trình duyệt:** Ứng dụng kiểm tra tiến độ tệp công khai, tệp tải tạm và thông tin tiến trình cục bộ có handle tệp mở để ghi. Truy vấn chạy nền qua API libproc của macOS. Không đọc lịch sử trình duyệt hoặc nội dung trang.
- **Đa phương tiện:** MediaRemote cung cấp siêu dữ liệu và trạng thái đầu ra tiến trình Core Audio xác nhận việc phát. MediaRemote là framework riêng, nên bản hiện tại không phù hợp gửi trực tiếp lên Mac App Store; khi thiếu siêu dữ liệu, ứng dụng dùng nguồn âm thanh đang hoạt động. Tính năng tìm lời và đầy đủ thông tin nghệ sĩ gửi tên bài hát và nghệ sĩ đến LRCLIB, NetEase Cloud Music, Kuwo Music, Kugou Music và QQ Music khi cần.
- **Mạng:** Dự báo truy vấn China Weather, Open-Meteo và MET Norway theo khu vực và hỏi thêm nguồn khác khi dữ liệu chưa đầy đủ. Cảnh báo chính thức được lấy riêng từ China Weather hoặc WeatherKit. `ipinfo.io/country` một lần: `CN` Gitee→GitHub, khác ngược, lỗi Gitee. Bilibili thông tin/URL/CDN chỉ đọc; nhận liên kết không mạng. Hạn mức bật đến nhà cung cấp; dịch/sửa AI/clean transcript đến mô hình/CLI. Speech Apple theo hệ thống/ngôn ngữ. Cài/cập nhật phụ thuộc/CLI, IP và thao tác mạng chọn cũng yêu cầu.
- **Tự động hóa:** AppleScript/JXA liệt kê, xem, sửa, tạo và xóa Apple Notes. Cần quyền tự động hóa, không dùng mạng và giữ dữ liệu trong Apple Notes.

## Kiểm thử

```bash
swift test
```

## Tài liệu

- [Kiến trúc/hiệu năng](Docs/architecture.md)
- [Tham chiếu CLI](Docs/cli-reference.md)
- [Ký/phát hành](Docs/releasing.md)
- [Phụ thuộc kèm — tiếng Anh](../../../../mac/Vendor/README.md)
- [Thông báo bên thứ ba — tiếng Anh](../../../../mac/Resources/ThirdPartyLicenses/README.md)

## Giới hạn hệ thống

- macOS không có API Dynamic Island công khai; phần khuyết thật được suy ra từ `safeAreaInsets` và vùng phụ phía trên, còn màn hình không khuyết dùng cùng lớp phủ mô phỏng.
- Video DRM, cửa sổ đăng nhập, màn hình khóa và một số ứng dụng toàn màn hình độc quyền có thể không cung cấp dữ liệu Đang phát hoặc không cho phép lớp phủ.
- Không tích hợp media center có thể chỉ nguồn, không bảo đảm tiêu đề/bìa/tiến độ; dừng/tạm dừng/tắt âm cố ý ẩn.
- Trình duyệt phải công bố tiến độ tệp macOS hoặc dùng tệp tạm có thể nhận diện trong Downloads để zisla hiện phần trăm.
- Sức khỏe pin, nhiệt độ, công suất hiện tại và mức pin phụ kiện phụ thuộc phần cứng, cách kết nối và dữ liệu macOS cung cấp; trường thiếu hiển thị là không có dữ liệu.
- Office PDF cần LibreOffice/OpenOffice, PDF khác tại máy.
- Gói chưa được công chứng và có thể cần **Open Anyway** lần đầu. Bản ổn định dùng một chứng chỉ tự ký để giữ quyền macOS qua cập nhật; Sparkle xác minh riêng mọi cập nhật bằng khóa công khai EdDSA nhúng trước giải nén, thay và khởi động lại ứng dụng.

## Giấy phép

[PolyForm Noncommercial License 1.0.0](../../../../LICENSE.md). Phi thương mại được phép; bán và thương mại khác không.
