# zisla

[English](../../../README.md) | [简体中文](../../../README.zh-CN.md) | **Tiếng Việt** | [Ngôn ngữ khác](../README.md)

**zisla là không gian làm việc macOS gốc, xuất hiện khi bạn cần rồi nhường chỗ cho công việc.** Đưa con trỏ đến giữa mép trên màn hình để mở một khu vực gọn nhẹ cho tác vụ AI đang chạy, nội dung đa phương tiện, chuyển tệp, tải xuống và tiện ích máy tính. Màn hình không có phần khuyết dùng vùng trạng thái mô phỏng cùng hình dạng.

Các tính năng này dựa trên mã nguồn hiện tại, bao gồm cả phần chưa phát hành. Hãy xem ghi chú của phiên bản đã cài để biết tính năng nào khả dụng.

Bản triển khai hiện tại: **macOS 14+**. Apple Silicon là cấu hình được hỗ trợ; gói phát hành Intel có thể hoạt động nhưng không được bảo đảm tương thích.

[Xem toàn bộ hướng dẫn tính năng — 2:40 · 1080p / 60 fps](https://wzz6423.github.io/zisla/media/zisla-launch-1080p60.mp4)

[![Xem phim giới thiệu zisla](../../../web/public/media/zisla-launch-poster.webp)](https://wzz6423.github.io/zisla/media/zisla-launch-1080p60.mp4)

Nhạc: “Funkorama” của Kevin MacLeod · [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) · [Nguồn](https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1100474).

## Vì sao phù hợp với mép trên màn hình

- **Mở khi cần, không chiếm tiêu điểm.** Mở rộng từ mép trên, ghim khi cần và tiếp tục làm việc trong ứng dụng hiện tại. “Đảo nổi khi thu gọn” mặc định tắt. Bật để xem thông báo tạm thời, hạn mức và tiến độ tải xuống hai bên phần khuyết hoặc camera.
- **Một nơi cho công việc đang diễn ra.** Xem nội dung đang phát, tác vụ AI, tải xuống, bộ hẹn giờ, thư, trạng thái hệ thống và pin mà không mở bảng điều khiển đầy đủ.
- **Hoạt động AI không cần truy cập hội thoại.** zisla chỉ đọc sự kiện có cấu trúc và siêu dữ liệu hoạt động cục bộ cần để xác định trạng thái tác vụ. Không đọc lời nhắc hay nội dung câu trả lời.
- **Quyền điều khiển ở máy của bạn.** Mô-đun, lịch sử bảng nhớ tạm và Thao tác nhanh có công tắc riêng; quyền được yêu cầu khi dùng tính năng lần đầu.

## Có thể làm gì

Giống như gương, máy nhắc chữ đóng bằng nút × ở góc trên bên phải. Khi đóng gương hoặc máy nhắc chữ, nội dung công cụ mờ dần và nội dung đảo hiện dần. Bề mặt vẫn được căn giữa theo chiều ngang khi chiều rộng và chiều cao thay đổi. Khi bật Giảm chuyển động, nội dung chuyển ngay lập tức.

### Giúp công việc trên máy tính tiếp tục

| Khả năng | Chức năng |
| --- | --- |
| Đang phát | Hiện ảnh bìa, tiêu đề, tiến độ, lời bài hát, điều khiển phát và các nút tua lại/tua tới tùy chỉnh được (mặc định 15 giây; chỉnh hoặc tắt trong Cài đặt → Thông tin hệ thống); khi thiếu siêu dữ liệu, Core Audio có thể xác định ứng dụng thực sự phát âm thanh. Ở trạng thái thu gọn, chế độ chi tiết tự động quay về chế độ gọn khi không có lời đồng bộ hoặc khi phát video. Khi siêu dữ liệu MediaRemote toàn cục bị thiếu hoặc trỏ sang ứng dụng khác, zisla truy vấn ứng dụng âm thanh đang hoạt động theo ID gói để hiển thị tiêu đề nội dung đang phát trước khi quay về tên ứng dụng. |
| Chuyển và chia sẻ | Thả tệp, nội dung đa phương tiện hoặc liên kết vào vùng kích hoạt trên cùng để giữ trong khay, hiện trong Finder hoặc mở menu chia sẻ macOS. Nén tệp và thư mục đã chọn thành ZIP, đổi kích thước hoặc định dạng ảnh bằng Công cụ Ảnh rồi đưa kết quả thành công về khay, hoặc nhập ảnh, video và âm thanh vào thư viện ghi hình mà giữ nguyên dự án và dòng thời gian hiện tại. Tùy chọn “Cho phép chỉnh sửa lại ảnh chụp đã lưu tạm” được bật mặc định. Chọn “Tiếp tục chỉnh sửa” trên thẻ ảnh chụp ở kệ. Chuyển qua mạng nội bộ chia sẻ tệp đã chọn qua trình duyệt trên cùng mạng. Bạn có thể dùng lại liên kết đến khi hết hạn. Sau khi ghim ảnh, bắt đầu chụp màn hình lần nữa rồi đưa con trỏ lên ảnh đã ghim để vùng chọn tự khớp với cửa sổ ảnh. Che thông tin thông minh tìm văn bản nhạy cảm đã chọn ngay trên máy Mac này rồi che bằng làm mờ hoặc khảm. Có thể chỉnh cường độ; mức làm mờ mặc định là trung bình. Khảm thay vùng được che bằng các khối tổng hợp mờ đục thay vì lấy mẫu điểm ảnh gốc. |
| Bảng nhớ tạm và thông báo | Tùy chọn lưu lịch sử cục bộ, nhận diện liên kết mới trên máy, và hiện nội dung đa phương tiện, AI, tải trình duyệt, bộ hẹn giờ, thư, cập nhật ở trạng thái thu gọn. Thao tác Nhanh tùy chọn hiện thông báo đảo nhỏ sau mỗi lần sao chép với bản xem trước phong phú và hành động phù hợp: mở, hiện trong Finder, tìm, dịch, tính, lưu. Khi trình duyệt tải xong hoặc nhận tệp AirDrop, cùng phím tắt có thể mở thư mục. Ảnh mới trong lịch sử được xếp hàng nhận diện chữ trên thiết bị; tìm chữ để tìm ảnh gốc, hoặc nhấp phải ảnh để nhận diện hay sao chép chữ. Thao tác nhanh cũng có thể đối khớp từ khóa đã sao chép với Ghi chú nhanh và lịch sử bảng nhớ tạm theo thứ tự ưu tiên bạn chọn, rồi sao chép kết quả để bạn tự dán. |
| Dán theo thứ tự | Thu thập văn bản, ảnh và tệp, kể cả nội dung sao chép lặp lại, rồi dán từng mục theo thứ tự đã sao chép. Tính năng này mặc định tắt. Khi dừng thu thập và sau mỗi lần dán, Đảo động hiển thị bản xem trước của mục tiếp theo và số mục còn lại. |
| Không gian hằng ngày | Thời tiết, lịch, lời nhắc, Mail.app, ghi chú Markdown lưu trong Apple Notes, thông tin màn hình khóa và thú cưng máy tính tùy chọn. Xem trước khung hình đầu tiên trước khi nhập thú cưng. Xem trước thú cưng rồi giữ cố định một con, hoặc cho zisla chọn ngẫu nhiên từ danh sách của bạn vào nửa đêm theo giờ địa phương hay theo khoảng thời gian tùy chỉnh. Thú cưng luôn hiện trong lưới 6 cột, với thú cưng đã nhập ở đầu và cuộn dọc bên trong vùng cao 300 điểm. Nhập thú cưng từ phía trên vùng này và xóa thú cưng đã nhập ngay trên thẻ của chúng. Khi thông tin thời tiết chưa đầy đủ, các nguồn khác bổ sung cho kết quả đầy đủ nhất; dữ liệu hiện có được giữ lại nếu không lấy được phần còn thiếu. Thẻ được chọn dùng cùng bề mặt Liquid Glass trung tính như cài đặt giao diện. Thanh cuộn bên trong luôn hiển thị, còn mép trên và dưới dùng cùng hiệu ứng mờ dần và co giãn như trang cài đặt. Khi xoay vòng ngẫu nhiên, Khoảng thời gian đổi nằm ngay dưới Chế độ thú cưng, tiếp theo là lựa chọn phía. Khi xoay vòng ngẫu nhiên, Chọn Tất cả đổi thành Bỏ chọn Tất cả sau khi chọn mọi thú cưng. Xóa hết lựa chọn sẽ ẩn thú cưng cho đến khi bạn chọn lại. |
| Ghim trên màn hình nền | Giữ các mục từ kệ tạm, lịch sử clipboard, ghi chú nhanh và lịch trên màn hình nền. |

### Hiển thị công việc AI

Bạn có thể chọn riêng “Quốc tế” và “Trung Quốc” trên cùng một hàng của Qoder. Tiêu đề, ô nhập và các nút thao tác cho thông tin đăng nhập của từng trang web nằm trên một hàng. Khi cuộn, các hàng đã mở rộng thu nhỏ một chút ở cạnh trên và phóng to một chút ở cạnh dưới. Bật “Giảm chuyển động” để tắt hiệu ứng này.

zisla theo dõi hoạt động cục bộ của Codex, Claude Code, Pi, Rakazo, GitHub Copilot, Gemini, Grok, Kimi Code, Qwen Code, Qoder, ZCode, Zed Agent, Delta, Orca, TRAE, OpenCode, Harnext, WorkBuddy, WorkBuddy AI và các nguồn khác được hỗ trợ. Ứng dụng hiện tác vụ, trạng thái, xu hướng token, bản đồ nhiệt đóng góp và thông báo bên. Công tắc hoạt động và mức dùng theo nhà cung cấp chỉ áp dụng cho tác nhân cục bộ đã phát hiện. Tắt một nhà cung cấp sẽ dừng thu thập hoạt động và mức dùng của nhà cung cấp đó; tắt giám sát AI sẽ dừng tác vụ nền. Mức dùng Grok Build được đọc tăng dần với phần chồng lấn 24 giờ, còn bộ nhớ đệm có giới hạn sẽ giải phóng dữ liệu tạm thời. Bạn vẫn có thể bật tắt hạn mức khi thiếu thông tin xác thực. Trạng thái nhà cung cấp cho biết có cần đăng nhập hoặc dùng tài khoản liên kết để tính phí không. Cài ứng dụng hoặc CLI trước khi bật theo dõi. Lưu Cookie trang web trước khi bật hạn mức tương ứng. Theo dõi và hiển thị Gemini cùng Claude/GPT trong Antigravity vẫn tách biệt. Với Gemini App, lưu Cookie từ gemini.google.com/usage của bất kỳ tài khoản Google nào muốn theo dõi; Gemini CLI độc lập. Delta và Zed dùng chung ngân sách cho các mô hình do Zed lưu trữ. Trong mục “Zed / Delta”, hãy lưu Cookie từ dashboard.zed.dev cho tài khoản bạn dùng trong Delta. Cookie mới thay thế Cookie cũ và xác định tài khoản được theo dõi cho cả Zed và Delta. Khi tắt giám sát hạn mức, phần Cài đặt vẫn hiển thị trạng thái đăng nhập đã phát hiện. GPT và Codex dùng proxy trong Cài đặt → Mạng khi proxy được bật. Cursor hiển thị thành Grok Build và giữ nguyên cài đặt hiện có. Cài đặt hoặc cập nhật Antigravity CLI (agy) riêng với Gemini CLI. Xem hạn mức của agy trong mục Antigravity. Copilot CLI và Qoder có thể dùng phiên đăng nhập trên máy. Nhấp vào biểu tượng chìa khóa để cấp quyền truy cập cho tài khoản hoặc khu vực đã chọn. Antigravity.app được ưu tiên hơn Gemini.app khi cả hai cùng chạy và chỉ quay về Gemini.app hoặc CLI agy khi Antigravity.app không khả dụng. Hạn mức tháng bên thứ ba của Google AI Ultra đã đăng nhập hiển thị riêng là OpenCode · Gemini, Pi · Gemini, Hermes Agent · Gemini, omp · Gemini, OpenClaw · Gemini và fx · Gemini (biểu tượng chìa khóa để cấp quyền Keychain cho fx); Amp · Gemini chưa có endpoint cục bộ được xác minh. Các cuộc trò chuyện Antigravity đang chạy (conversation_summaries.db, gộp tác nhân con đang hoạt động về phiên gốc) và phiên OpenCode v2 (session_v2) được theo dõi trực tiếp từ cơ sở dữ liệu SQLite cục bộ chỉ đọc.

Với công cụ không có nguồn hoạt động cục bộ ổn định, `zislactl` cho phép tập lệnh, CI và hook công cụ báo tiến độ, mức sử dụng, thông báo, trong khi trạng thái giao thức vẫn ở Mac này. Cài đặt cũng phát hiện, cài, cập nhật, gỡ CLI AI phổ biến và quản lý Skills cục bộ. Xem nhà cung cấp và lệnh trong [tham chiếu tích hợp CLI](mac/Docs/cli-reference.md).

Thẻ trạng thái gửi qua zislactl hiển thị trực tiếp trên Trang chủ của đảo, kèm thao tác nhanh tùy chọn.

Tùy chọn “Phê duyệt và trả lời nhanh AI trong đảo” (Cài đặt → AI) tắt theo mặc định. Khi bật, dòng tác vụ AI đang chờ (`blocked`) hiển thị nút Cho phép, Từ chối và trả lời nhanh để xếp phản hồi có cấu trúc cục bộ cho hook `zislactl` mà không đọc prompt hay nội dung trả lời.

### Những công cụ nhỏ hữu ích

| Nhóm | Công cụ có sẵn |
| --- | --- |
| Tải xuống và tài liệu | Tải video, âm thanh qua `yt-dlp`; gộp, tách, xoay, cắt, chuyển đổi, kết xuất, xuất chữ, thêm hình mờ/số trang, mã hóa, mở khóa và sửa siêu dữ liệu PDF tại máy. Hình mờ chữ hoặc ảnh trên hình ảnh và PDF có thể đặt một lần hoặc lặp trên toàn trang, với màu (chỉ chữ), vị trí (đặt một lần), kích thước, độ mờ, góc xoay và khoảng cách (lặp toàn trang) tùy chỉnh. Tải xuống hiển thị tiến trình theo phần trăm và hiệu ứng gợn nước khi hoàn tất. |
| Tập trung và trình bày | Pomodoro phát một âm báo và thông báo cục bộ khi hết phiên, giữ máy thức, ngăn ngủ khi nhàn rỗi, vệ sinh màn hình/bàn phím, máy nhắc chữ và gương camera. Tên bộ hẹn giờ chỉ áp dụng cho phiên hiện tại và trở về tên mặc định khi phiên kết thúc hoặc bị hủy. Khi đảo thu gọn, biểu tượng mặt trời cho biết màn hình được giữ sáng, còn biểu tượng máy tính xách tay cho biết máy được ngăn chuyển sang chế độ ngủ khi không sử dụng. Bật Giữ Sáng sẽ tắt cài đặt ngủ của hệ thống. Tắt tính năng này sẽ bật lại cài đặt đó nếu bộ hẹn giờ giữ Mac và màn hình bật không chạy. Thiết lập này vẫn giữ nguyên sau khi thoát zisla; hãy mở lại zisla rồi tắt trực tiếp tính năng này để khôi phục chế độ ngủ bình thường. Cài đặt → Tính năng → Công cụ và theo dõi. Bật “Hộp công cụ” để dùng “Hẹn giờ giữ Mac và màn hình bật”; không có công tắc riêng. Mở Hộp công cụ và bấm “Hẹn giờ giữ Mac và màn hình bật”. Đặt thời lượng rồi bấm “Bắt đầu”. Thời lượng mặc định là 30 phút. Xem thời gian còn lại trong Hộp công cụ. Sau khi tắt “Giữ Sáng”, bộ hẹn giờ vẫn giữ màn hình sáng và ngăn máy Mac ngủ khi không hoạt động hoặc khi đóng nắp. Bấm × để kết thúc sớm hoặc chờ hết giờ. Cấp quyền quản trị viên nếu được hỏi. Màn hình tích hợp có thể tắt khi đóng nắp. Bộ hẹn giờ khôi phục cài đặt chế độ ngủ mà nó đã thay đổi khi hết giờ, khi bạn hủy, khi tắt tính năng hoặc khi thoát zisla nếu “Giữ Sáng” đang tắt. |
| Hệ thống và pin | Thiết lập tự động chuyển chế độ nguồn tại Cài đặt → Trạng thái hệ thống và dọn dẹp → Chế độ nguồn. |
| Nhập giọng nói | Nhập liệu bằng giọng nói toàn cục có thể dọn bản chép lời và lưu lịch sử giọng nói cục bộ. LipSense hỗ trợ tải riêng mô hình đọc khẩu hình tiếng Anh và Quan thoại. Tiện ích LipSense đọc khẩu hình tiếng Anh chạy trên máy và mặc định tắt. Đặt phím tắt và chế độ ghi âm trong Cài đặt → Nhập Giọng nói. Chỉ bật LipSense một lần trong Cài đặt → Plugin. Trang Nhập Giọng nói hiển thị trạng thái kết hợp và liên kết quản lý mô hình. Nhận dạng giọng nói hệ thống hỗ trợ tiếng Trung và tiếng Anh. LipSense có mô hình đọc khẩu hình cho cả hai ngôn ngữ. Mô hình tiếng Trung có dung lượng khoảng 1,1 GB và chỉ được cấp phép cho nghiên cứu phi thương mại. Khi tải mô hình đọc khẩu hình và bộ từ vựng, zisla ưu tiên ModelScope nếu vùng của máy Mac là Trung Quốc đại lục và Hugging Face ở các vùng khác. Nếu tải không thành công, zisla sẽ thử nguồn còn lại. Tải mô hình trong Cài đặt → Nhập Giọng nói. Quá trình tải vẫn tiếp tục khi bạn đóng phần cài đặt. Theo dõi tiến độ trên một thẻ riêng ở Trang chủ của Đảo động. Trong Cài đặt → Nhập bằng giọng nói, hãy chọn ngôn ngữ nhận dạng hoặc theo hệ thống. Tải riêng từng mô hình đọc khẩu hình. Khi đã cài mô hình phù hợp và cấp quyền máy ảnh, LipSense kết hợp âm thanh và đọc khẩu hình trong nhập liệu bằng giọng nói toàn cục, Glider và Luma / Orbit. Cài đặt nhập liệu bằng giọng nói cũng bổ sung chế độ mặc định và phím tắt tùy chọn cho kết hợp, chỉ giọng nói và chỉ đọc khẩu hình. Trọng số mô hình Quan thoại chỉ dành cho nghiên cứu phi thương mại. |

### Lối vào và quy trình hiện tại

Khi ứng dụng khác dùng micrô lúc micrô đang tắt tiếng, đảo sẽ hiển thị trạng thái tắt tiếng trong chốc lát. Yêu cầu macOS 14.4+.

Đảo có 12 mô-đun: Trang chủ, Chuyển tệp, Bảng nhớ tạm, Theo dõi AI, Âm bàn phím, Tải xuống, Lịch trình, Thư, Ghi chú, Bộ trộn âm lượng ứng dụng, Tiện ích và Hệ thống. Pin ở trong Hệ thống; hiển thị màn hình khóa riêng. Mở PDF, ảnh và âm thanh từ Cài đặt; mở studio ghi hình từ Cài đặt hoặc thanh menu. Chỉnh âm lượng đầu ra và độ sáng bằng hai nút điều khiển cạnh nhau trong bộ trộn trên đảo, hoặc tắt tiếng micrô mặc định. Thông báo sử dụng camera và micrô xuất hiện trên đảo khi thu gọn. Mỗi ứng dụng hiển thị biểu tượng, tên, thanh âm lượng và nút tắt tiếng trên một hàng. Màn hình ngoài đặt âm lượng bên trái và độ sáng bên phải trên cùng hàng.

- **Ghi và tạo:** Ghi màn hình, cửa sổ hoặc vùng với âm hệ thống, micrô, camera tùy chọn. Sửa phụ đề, thu phóng, hiệu ứng chân dung/giọng nói trên các rãnh, xem trước rồi xuất video, GIF, Live Photo hoặc âm thanh. Công cụ ảnh có 9 thao tác cục bộ; âm thanh có 27.
  Máy nhắc chữ trên thanh ghi luôn nổi phía trên và mặc định không xuất hiện trong video.
- **Trộn và phát:** macOS 14.4+ hỗ trợ âm lượng và tắt tiếng theo ứng dụng. Chọn đầu ra ở vùng đa phương tiện, tùy chọn trình phát trong Cài đặt.
- **Máy tính và họp:** Xem trước cửa sổ Dock/Command+Tab, ghi chú theo trang/cửa sổ/màn hình, đếm ngược họp 10 phút, tham gia và liên kết ghi chú. Lắc con trỏ khi kéo tệp để hiện đích thả trên kệ.
- **Bản tin hằng ngày:** 8 mẫu, xem trước, xuất PNG thủ công hoặc theo lịch, chỉ số được chọn và thư mục riêng. Bản tóm tắt hằng ngày chỉ xuất vào thời điểm đã đặt và dùng lại các sự kiện lấy mẫu hệ thống hiện có.
- **Tài khoản AI:** Xem hạn mức hỗ trợ, giờ đặt lại, cảnh báo sắp hết và giờ lấy mẫu; xuất lịch sử token tại máy sang `.xlsx`. Hạn mức Gemini và Claude/GPT của Antigravity có theo dõi, hiển thị và cảnh báo riêng. Hạn mức trò chuyện Gemini App dùng Cookie web của tài khoản Google đã chọn; Gemini CLI được theo dõi riêng. Mục theo dõi AI hiển thị các bot Rakazo Desktop đang chạy. Zisla nhập lịch sử token đã lưu từ bản cài đặt gốc trên máy vào Pi kể cả khi đóng ứng dụng. Grok Build nhập các lượt hoàn tất từ ~/.grok/sessions. Ngày và mô hình gốc được giữ nguyên, không tính trùng khi quét lại. “Cảnh báo hạn mức thấp” là thông báo tạm thời và tự động đóng. Để hạn mức luôn hiển thị, hãy bật “Thông tin hạn mức luôn hiển thị” trong Cài đặt → AI. Tùy chọn này có trên đảo ở vị trí tùy chỉnh, cũng như Chế độ phần khuyết hoặc Vị trí camera khi bật “Đảo nổi khi thu gọn”. Chế độ hiển thị liên tục vẫn bật khi tác vụ AI kết thúc.
- **Thao tác Nhanh:** Hành động trong cửa sổ dùng `Command+1` đến `Command+0` theo thứ tự. Phím kích hoạt mặc định bổ sung cho cấu hình mới là `Command+N` để thực hiện hành động đầu tiên. Nâng cấp giữ phím đã lưu và trạng thái xóa phím kích hoạt. Nếu vùng của macOS là Trung Quốc đại lục, công cụ mặc định là Tìm kiếm Yuanbao. Các vùng khác dùng Google. Tùy chọn “Thông báo khi macOS không mở được ứng dụng” được bật theo mặc định và cần quyền Trợ năng.
- **Cấu hình thả tệp** — Cấu hình thả tệp được bật mặc định. Thiết lập trong Cài đặt → Thông tin → Khác → Kệ tạm. Đặt tên và chọn sao chép vào thư mục, di chuyển vào thư mục, Thùng rác, ZIP, chuyển đổi ảnh, đổi kích thước ảnh, chuyển đổi âm thanh hoặc Chuyển qua mạng nội bộ. Chọn thư mục đích cho thao tác xuất tệp. Thả tệp vào cấu hình trên kệ hoặc cửa sổ mở khi lắc con trỏ, hoặc chọn tệp trên kệ rồi bấm cấu hình. Di chuyển và Thùng rác chỉ nhận tệp gốc. Thao tác chuyển vào Thùng rác yêu cầu xác nhận. Tham chiếu trên kệ sẽ được xóa sau khi di chuyển thành công. Ảnh được thu nhỏ theo tỷ lệ tới cạnh dài nhất đã chọn, ảnh nhỏ giữ nguyên kích thước và kết quả được lưu dưới dạng PNG. Âm thanh được chuyển sang định dạng đã chọn, mặc định là M4A. Chuyển qua mạng nội bộ mở cửa sổ chia sẻ. Bấm Bắt đầu chia sẻ để tạo liên kết. Tệp có sẵn ở đích được giữ nguyên và tên tệp mới được đánh số. Chuyển đổi và đổi kích thước ảnh cần libvips trong mục thành phần phụ thuộc. Chuyển đổi âm thanh cần FFmpeg và ffprobe.
- Bấm “Xóa hết kệ tạm” trên thanh công cụ rồi xác nhận để xóa mọi mục. Tệp gốc vẫn còn trong Finder.

- **Danh mục phần bổ trợ:** Tìm liên kết phần bổ trợ chính thức và bên thứ ba theo tên, ID hoặc URL trên trang Cài đặt → Phần bổ trợ. Danh mục nằm tại `mac/Resources/PluginDirectory.json`. Nhập thư mục hoặc tệp ZIP. Chọn Dùng thử để xem thông báo trong tệp kê khai hoặc Xóa để bỏ mục đã đăng ký trên máy. Các phần bổ trợ bên thứ ba trỏ đến kho mã GitHub, Gitee, GitLab, Codeberg, Bitbucket hoặc GitCode sẽ hiển thị nút Star cạnh các nút thao tác để mở liên kết kho mã.
- **Glider (phần bổ trợ chính thức, tắt mặc định):** Bật Glider (tên tạm) tại Cài đặt → Phần bổ trợ. Theo mặc định, nhấn ⌃⇧A để nhập bằng giọng nói, ⌃⇧B để nhập văn bản và ⌃⇧C để chọn mục tiêu. Ô nhập liệu nằm ngay bên dưới Đảo động và được căn giữa. Ô nhập liệu dự đoán thao tác tiếp theo từ ngữ cảnh và lịch sử cục bộ; nhấn Tab để điền. Trên máy Mac dùng chip Apple chạy macOS 27 trở lên, hãy tải Qwen3-VL 2B trong Cài đặt → Glider. Trang chủ của Đảo động hiển thị một thẻ tiến độ riêng cho mỗi lượt tải. Glider mở ứng dụng bạn chỉ định và kiểm tra hình ảnh cùng các điều khiển trợ năng của cửa sổ đích trước mỗi bước. Xem trạng thái Glider trong Thông tin AI → Chạy nhiệm vụ. Chọn mô hình cục bộ hoặc kênh khóa API hỗ trợ hình ảnh để hướng dẫn hoặc điều khiển Mac bằng văn bản hoặc giọng nói (`⌘D` khi bảng đang được chọn). Cần quyền Ghi màn hình và Trợ năng. Mô hình chỉ nhận hình ảnh của cửa sổ đích. Yêu cầu hình ảnh chặn chuyển hướng HTTP, theo mặc định, các thao tác nhạy cảm cần được xác nhận và nhấn Esc đóng Glider và dừng tác vụ chỉ khi bảng Glider đang có tiêu điểm bàn phím. Các phần bổ trợ đã bật có trang cài đặt sẽ hiển thị trong nhóm Phần bổ trợ bên dưới Khác. Trong “Phê duyệt thao tác”, chọn “Phê duyệt thông minh” (mặc định) hoặc “Thao tác trực tiếp”. Lệnh giọng nói chờ một khoảng ngừng ngắn để hoàn tất chuyển văn bản trước khi gửi, và tiếp tục lắng nghe lệnh tiếp theo sau khi hoàn thành cho đến khi bạn dừng hoặc đóng Glider.
  - “Hiển thị con trỏ thao tác” (`showCursor`) được bật mặc định để đánh dấu mục tiêu và bước hiện tại. Dấu này không xuất hiện trong ảnh chụp màn hình và biến mất khi dừng tác vụ, nhấn Esc hoặc bật chế độ nhập liệu bảo mật.
  - Trong các ứng dụng hỗ trợ thao tác trong nền, Glider chỉ gửi thao tác nhập đến đúng mục tiêu đã xác minh mà không di chuyển con trỏ chuột. Glider dừng nếu không xác minh được mục tiêu.
  - Chọn mục tiêu và nhập “click here 10 times” hoặc “keep clicking here”. Trong lúc Glider nhấp, bạn có thể ra lệnh mới hoặc dùng “pause”, “resume” hay “stop”. Nếu bắt đầu bằng giọng nói, Glider vẫn lắng nghe khi nhấp. Thu gọn bảng để tắt micrô.
  - Trong cài đặt Glider, bấm “Nhập kỹ năng” rồi chọn một tệp (`.md`/`.markdown`/`.txt`) hoặc thư mục. Bạn có thể bật, tắt hoặc xóa riêng từng kỹ năng. Trong phần đầu YAML tùy chọn, hãy liệt kê tên ứng dụng hoặc Bundle ID trong trường `apps`. Để trống để áp dụng cho mọi ứng dụng. Kỹ năng chỉ cung cấp gợi ý. Các quy tắc về bảo mật, quyền riêng tư và xác nhận vẫn có hiệu lực.
  - Trong cài đặt Glider, thêm các gói `.app` vào “Ứng dụng bị chặn” để ngăn Glider chụp màn hình, mở hoặc điều khiển chúng (so khớp Bundle ID không phân biệt hoa thường).
- **Luma · Trò chuyện tác nhân** (`dev.zisla.agent-chat`) Phần bổ trợ chính thức, mặc định tắt. Bật trong Cài đặt → Phần bổ trợ, rồi mở từ trang Luma trên Đảo động hoặc Bảng lệnh. Công cụ tự động bật với dòng thời gian mở rộng xem đầu vào và kết quả; khi tác vụ cần điều khiển máy tính, `operate_mac` tự gọi Glider nếu đã bật và cấu hình, theo quyền của cuộc trò chuyện, cùng tùy chỉnh theo từng cuộc trò chuyện cho mức suy luận (hoặc tắt), kích thước ngữ cảnh và 3 chế độ quyền (Hỏi mỗi lần / Tự động duyệt / Toàn quyền truy cập). Nhấp chuột phải để đổi tên, nhóm theo đường dẫn thư mục Finder hoặc lưu trữ; khôi phục hoặc xóa tại “Cuộc trò chuyện đã lưu trữ”. Chạy hoàn toàn bằng Swift HTTP tự xây dựng, hỗ trợ mô hình cục bộ, 4 giao thức từ xa (Tương thích OpenAI, OpenAI Responses, Tương thích Anthropic, Tương thích Gemini) với trình chỉnh sửa kiểu Magpie (tự dò giao thức, mô hình thử, kiểm tra từng mô hình, danh sách nhiều mô hình, biểu tượng tùy chỉnh/tải về, hiện/ẩn khóa API, tự nhận cửa sổ ngữ cảnh) và cổng cục bộ CC Switch (15721) hoặc magpie (3425) không sao chép thông tin xác thực. Tính năng Tự động hóa (tác vụ theo lịch) mở từ thanh bên Luma: hỗ trợ lịch một lần, theo khoảng cách (mỗi N phút), hằng ngày và hằng tuần với mô hình, chế độ quyền và công tắc bật/tắt riêng cho từng tác vụ, “Chạy ngay” và lịch sử chuỗi trò chuyện riêng (lưu trong `Luma/sessions.json`). Cuộc trò chuyện và mục lưu trữ được lưu trên máy Mac này. Chọn văn bản tin nhắn để bình luận hoặc trả lời, tạo nhánh từ một lượt trò chuyện, rồi dán hoặc đính kèm hình ảnh và tệp. Phím tắt tạo cuộc trò chuyện mới (mặc định ⌃⇧N) mở rộng Đảo động và mở cuộc trò chuyện mới trong Luma. Chọn mô hình bên dưới ô nhập. Dùng dấu + bên trái để đính kèm tệp, “Ảnh chụp ứng dụng” và “Chọn ảnh chụp” (bộ chọn bắt dính kiểu Glider), và micrô cạnh nút Gửi để đọc chính tả (⌘D). Phím tắt Ảnh chụp ứng dụng mặc định: nhấn ba lần U cho Luma và nhấn ba lần R cho Orbit. Ghi lại trong cài đặt Luma hoặc Orbit (một phím thường đơn nhấn ba lần, một phím bổ trợ đơn nhấn đúp, còn tổ hợp phím kích hoạt ngay khi nhấn; phím tắt một phím cần quyền Giám sát đầu vào và các phím đã nhấn vẫn được nhập vào ứng dụng phía trước). Ảnh chụp cần quyền Ghi màn hình và văn bản Trợ năng (AX) cần quyền Trợ năng. Ô nhập mở rộng từ 1 đến 5 dòng, sau đó bạn có thể cuộn bên trong ô.
- **Orbit · Trợ lý màn hình (tên tạm)** (`dev.zisla.orbit`) Tiện ích chính thức, tắt theo mặc định. Bật trong Cài đặt → Tiện ích rồi mở Orbit trên Dynamic Island để tạo bot từ mẫu chính thức (official.json ngoại tuyến) hoặc bên thứ ba (third-party.json). Mỗi bot giữ một cuộc trò chuyện dài hạn, «Bộ nhớ dài hạn» có thể chỉnh sửa (và cập nhật qua `update_memory`) cùng ảnh đại diện sẵn có hoặc ảnh/GIF tùy chỉnh (chuyển động khi làm việc, có nhóm thanh bên (không có lưu trữ hay trang cài đặt riêng), tôn trọng Giảm chuyển động), kèm trò chuyện giọng nói, ghi chú cuộc họp, tệp đính kèm, “Ảnh chụp ứng dụng” / “Chọn ảnh chụp” (bộ chọn bắt dính kiểu Glider; mặc định: nhấn ba lần U cho Luma và R cho Orbit; tùy chỉnh trong cài đặt Luma hoặc Orbit, trong đó phím thường đơn nhấn ba lần và phím bổ trợ đơn nhấn đúp cần quyền Giám sát đầu vào trong khi các phím đã nhấn vẫn được nhập vào ứng dụng phía trước, còn tổ hợp phím kích hoạt khi nhấn; áp dụng quyền Ghi màn hình và Trợ năng) và tác vụ định kỳ. Lưu cục bộ bằng SQLite tại Orbit/bots.sqlite tách biệt với Luma. Hỗ trợ mức suy luận, cửa sổ ngữ cảnh và 3 chế độ quyền, tự động gọi `operate_mac` qua Glider khi đã bật và cấu hình hoặc Computer Use tích hợp khi Glider tắt. [Hướng dẫn](https://wzz6423.github.io/zisla/help.html?lang=vi#guide-orbit)
- **Beam** (`dev.zisla.cloud-share`) Plugin chính thức, mặc định tắt. Bật trong Cài đặt → Plugin để thêm mục Beam cạnh Truyền LAN trong menu chuột phải và menu chọn nhiều của Kệ. Tải tệp (hoặc tệp ZIP tạm tự dọn dẹp cho thư mục/chọn nhiều) lên bucket S3 / Cloudflare R2 của riêng bạn bằng AWS SigV4 viết bằng Swift thuần (chỉ HTTPS, chặn chuyển hướng, Secret Access Key chỉ lưu trong Chuỗi khóa macOS, tùy chọn CDN URL hoặc liên kết GET ký sẵn 15 phút/1 giờ/24 giờ/7 ngày — có chứa Access Key ID không bí mật trong lịch sử cục bộ nếu không đặt CDN tùy chỉnh — và xóa từ xa), sau đó sao chép liên kết hoặc quét mã QR. Không có máy chủ trung tâm. Tải lên PUT đơn tối đa 5 GiB và thông tin xác thực S3 / R2 được lưu nguyên tử trong một mục Chuỗi khóa duy nhất.
- **Harbor** (`dev.zisla.dev-ports`) Tiện ích chính thức, tắt theo mặc định. Bật trong Cài đặt → Tiện ích để xem các cổng TCP đang lắng nghe qua Darwin `libproc` gốc (không tiến trình con hay shell) kèm gợi ý môi trường (Next.js, Vite, Node.js, Bun, Deno, Python/Uvicorn/Django/Flask, Ruby/Rails, Go, Rust, Swift, Docker, Java, PHP, PostgreSQL, Redis), tìm kiếm/lọc, mở URL loopback (`http://127.0.0.1:<port>`, `http://[::1]:<port>` hoặc `http://localhost:<port>`), sao chép URL, hiển thị thư mục dự án đã xác minh trong Finder và dừng tiến trình cùng UID có xác nhận cùng lớp bảo vệ an toàn. Cấu hình dải cổng (`1024–65535`), cổng bỏ qua, cổng hệ thống, và huy hiệu khi thu gọn trong Cài đặt → Harbor. Làm mới nền chạy cố định mỗi 15 giây khi bảng điều khiển hoặc huy hiệu đang bật, kèm nút làm mới thủ công.
- **Echo** (`dev.zisla.im-notifications`) Plugin chính thức, mặc định tắt (từng nền tảng cũng tắt). Bật trong Cài đặt → Plugin để tóm tắt Tin nhắn (`chat.db` chỉ đọc với Quyền truy cập toàn bộ ổ đĩa, lọc Tapback/thu hồi/sự kiện hệ thống; trả lời 1:1 mở trình soạn thảo gốc không dùng AppleScript), Slack (mã Chuỗi khóa không hỏi lại, chỉ HTTPS, hỗ trợ proxy Zisla, chặn chuyển hướng, tuân thủ `Retry-After`, cô lập lỗi từng kênh, chỉ lọc tin nhắn của chính mình, trả lời theo chuỗi) và Feishu/Lark (webhook hoặc App ID/Secret trong Chuỗi khóa, chọn khu vực Feishu/Lark cùng `open.larkoffice.com`, xem trước phong phú, HTTPS hợp lệ, chặn chuyển hướng). Chế độ riêng tư mặc định bật (chỉ hiện nền tảng và người gửi); nhấn thông báo để mở Echo. Lưu tối đa 50 tin mỗi nền tảng trong bộ nhớ cùng 500 ID đã đọc bền vững. Tin nhắn được nhóm theo hội thoại; nhấn vào một hội thoại để xem lịch sử gửi và nhận theo thứ tự thời gian cùng tính năng trả lời nhanh. Khi cấp quyền Danh bạ, tên và ảnh đại diện sẽ được hiển thị; lịch sử kiểu iMessage mở ngay ở tin nhắn mới nhất và gửi phản hồi trực tiếp 1:1 cũng như nhóm qua Tự động hóa của Messages.app.

- Tìm mô-đun trên đảo, công tắc, cài đặt và công cụ bằng bàn phím. Bảng lệnh được bật theo mặc định. Quản lý công tắc tại Cài đặt → Tính năng → Cửa sổ. Cấu hình phím tắt và Phím tắt của Apple tại Cài đặt → Thông tin → Khác, trang cuối trong nhóm Thông tin. Các lựa chọn và phím tắt đã lưu được giữ nguyên. Bảng lệnh dùng kiểu kính mờ hoặc Liquid Glass theo cài đặt của đảo, với phần trên màu đen và phần dưới trong mờ. [Bảng lệnh](https://wzz6423.github.io/zisla/help.html?lang=vi#guide-command-palette)

- Trong Cài đặt → AI → CLI và Skills, bật tự động cập nhật cho các CLI đã cài có hỗ trợ kiểm tra phiên bản khi cần. Trong Skills, chọn đích đồng bộ và “Liên kết tượng trưng” hoặc “Sao chép tệp”; dùng “Đồng bộ Skills Ngay” để cập nhật các bản sao. Cấu hình mới tắt tự động cập nhật CLI và các đích đồng bộ. Các công tắc cho đích đồng bộ và Skills đã tìm thấy nằm ở cuối mỗi hàng.
- Đích đồng bộ Skills bao gồm thư mục người dùng mặc định của mọi Agent được quản lý và mặc định đều tắt. GLM Coding dùng chung Claude Code (~/.claude/skills). Grok dùng ~/.grok/skills; OpenCode dùng ~/.config/opencode/skills; Pi dùng ~/.pi/agent/skills.
- Trong Cài đặt → Thông tin hệ thống, bật “Riêng biệt”, “Gộp” (hai hàng) hoặc cả hai. “Biểu tượng trạng thái gộp” gộp pin, Wi-Fi và một chỉ số trực tiếp; nhấp để mở giám sát hệ thống. Đảo ở vị trí tùy chỉnh cũng có thể hiển thị các biểu tượng này.
- Trong Cài đặt → Mạng, bật proxy http, https, socks5 hoặc socks5h cho lệnh và kiểm tra cập nhật CLI AI, quản lý thành phần phụ thuộc và công cụ đề xuất, cùng tải nội dung đa phương tiện. Trạng thái kết nối kiểm tra máy chủ và cổng proxy. Khi bật, proxy này cũng dùng cho truy vấn hạn mức GPT và Codex.
- Sau khi sao chép lệnh shell, chọn “Chạy ở tiền cảnh” để chạy trong Terminal hoặc iTerm, hoặc “Chạy trong nền” để chạy ẩn. Chỉ sao chép sẽ không thực thi lệnh. Chạy ở tiền cảnh có thể yêu cầu quyền Tự động hóa.

[Trợ giúp người dùng](https://wzz6423.github.io/zisla/help.html?lang=vi#help) — Trợ giúp người dùng trình bày nơi mở tính năng, các bước, quyền và vị trí lưu. [Hướng dẫn macOS](mac/README.md) liệt kê thư mục lưu và phụ thuộc công cụ.

## Bắt đầu

### Cài ứng dụng

Tải DMG mới nhất từ [GitHub Releases](https://github.com/wzz6423/zisla/releases) hoặc [Gitee Releases](https://gitee.com/wzz6423/zisla/releases), gắn ảnh đĩa rồi kéo `zisla.app` vào `Applications`.

Có thể dùng Homebrew:

```bash
brew install --cask wzz6423/tap/zisla
```

Homebrew tải bản đúng chip, nên Mac Apple Silicon/Intel chỉ lấy kiến trúc của mình. Cask từ tap bên thứ ba `wzz6423/tap`, không phải kho cask của Homebrew; cài nghĩa là tin cậy tap này.

Sau khi mở, đưa con trỏ lên giữa mép trên màn hình hiện tại hoặc chọn **Show Island** ở biểu tượng thanh menu. Gói chưa được Apple công chứng; lần mở đầu, bất kể cách cài, cần **Open Anyway** trong **System Settings > Privacy & Security** hoặc tự bỏ thuộc tính cách ly:

```bash
xattr -d com.apple.quarantine /Applications/zisla.app
```

### Cập nhật ứng dụng

Cài đặt → Phản hồi và Cập nhật tập hợp phản hồi, liên kết GitHub và Gitee, chính sách cập nhật, thông tin phiên bản và thao tác cập nhật. Dòng thời gian ghi chú trên trang này hiển thị 3 phiên bản mỗi trang, với nội dung theo ngôn ngữ đã chọn trong cả 17 ngôn ngữ. Khi cập nhật xong, ứng dụng chỉ hiện thông báo ngắn; mở trang này để đọc ghi chú, cửa sổ ghi chú không còn tự mở khi khởi động. Bấm × để hủy tải xuống. Khi bản cập nhật đã sẵn sàng, chọn “Khởi động lại để hoàn tất cập nhật”. Chọn “Kiểm tra Cập nhật” trong điều khiển gọn trên trang này, rồi chọn “Tải bản cập nhật” nếu tìm thấy phiên bản mới; việc kiểm tra, tiến trình tải và khởi động lại đều ở trang này, không mở cửa sổ cập nhật riêng. zisla tự cập nhật qua Sparkle bất kể cách cài. Với Homebrew, `brew upgrade` chỉ thay ứng dụng khi bản hiện có thực sự cũ hơn tap vì Homebrew 5.1.6 trở lên đọc phiên bản trong gói ứng dụng. Homebrew do đó không cản Sparkle hoặc bỏ lại bản cũ. Chỉ định cask theo tên lại dựa trên hồ sơ cài Homebrew, có thể đưa bản Sparkle đã cập nhật về phiên bản tap:  Kiểm tra phiên bản ứng dụng và CLI tự động chạy hằng ngày; CLI dùng chung một lịch kiểm tra. Bạn vẫn có thể kiểm tra thủ công.

```bash
brew upgrade --cask zisla
```

Tap chỉ có bản ổn định; bản xem trước ở Releases nên `brew upgrade` không chuyển sang tiền phát hành. Chỉ định cask khi đang dùng xem trước sẽ thay bằng bản ổn định hiện tại. Sparkle không hạ phiên bản, nên chuyển về Release vẫn giữ bản xem trước đến khi ổn định vượt qua. `brew uninstall --cask zisla` xóa ứng dụng; `brew uninstall --zap --cask zisla` còn xóa dữ liệu cục bộ.

### Chạy từ mã nguồn

Dùng Xcode 27.2 (Swift 6.4.2 và SDK macOS 27.2) cùng Metal Toolchain trên máy Mac dùng chip Apple để biên dịch và kiểm thử trong cùng môi trường với CI.

```bash
cd mac
swift run zisla
```

Trình tải cần `yt-dlp`; `ffmpeg` tùy chọn. Office sang PDF cần LibreOffice hoặc OpenOffice. Hướng dẫn xây dựng, kiểm thử và đóng gói trong [hướng dẫn phát triển macOS](mac/README.md).


Pin phụ kiện, danh mục ứng dụng và lịch được làm mới mỗi 180 giây theo thời điểm so le. Lời nhắc chăm sóc dùng khoảng đã chọn, mặc định 45 phút, cùng sự kiện đánh thức và khóa màn hình thay cho thăm dò mỗi 30 giây.

## Thiết kế không gây cản trở

- Trong Cài đặt → Chung → Kiểu Dynamic Island, “Phong cách Dynamic Island” có “Mô phỏng vật thật” hoặc “Phẳng” (mặc định); kiểu mô phỏng vật thật có bộ hẹn giờ cơ học với trống kim loại có vạch chia và kim chỉ cố định, đặt thời lượng bằng cách kéo hoặc cuộn, đồng thời giữ dáng nút gọn gàng với lớp bóng kính nhẹ, ánh sáng dịu khi di chuột hoặc bật và hiệu ứng lõm khi nhấn; điểm sáng được tiết chế. Không thể đổi thời lượng bằng trống khi bộ hẹn giờ đang chạy hoặc tạm dừng. “Làm sạch Màn hình” lan màu đen từ điểm nhấp ra toàn màn hình (đen ngay khi bật Giảm chuyển động); “Giữ Sáng” mô phỏng vật thật giữ mặt trời và chữ bên trái cùng dòng sáng vàng dịu bên phải, chỉ chảy nhẹ liên tục khi bật và đứng yên khi bật Giảm chuyển động. Trong Hộp công cụ kiểu skeuomorphic, biểu tượng dọn màn hình, dọn bàn phím, dọn tệp và Thùng rác có màu trắng tinh khi nghỉ. Phần bên trong biểu tượng màn hình, bàn phím và Thùng rác vẫn trong suốt cho đến khi rê chuột, kích hoạt hoặc bắt đầu hoạt ảnh.
- Nhấp đúp vào nội dung của một mục trong lịch sử bảng nhớ tạm để sao chép; dấu kiểm hiện nhanh trên dòng đó. Bàn di chuột Force Touch cũng có thể tạo phản hồi xúc giác nhẹ. Thêm hoặc bỏ yêu thích sẽ hiện xác nhận ngắn ở phía trên, kể cả khi mục yêu thích cuối cùng biến mất. Ghi chú nhanh dùng hiệu ứng chọn kính di chuyển giống thanh bên Cài đặt. Nút thao tác phẳng hiện nền và thu nhỏ khi nhấn; phần trăm âm lượng không tắt tiếng trong bộ trộn dùng chữ có độ tương phản cao hơn. Bộ lọc bảng nhớ tạm nằm giữa thanh tiêu đề. Trong chế độ Liquid Glass, thao tác kéo có hiệu ứng khúc xạ màu giống Cài đặt. Trang hiện ngay khi đảo mở rộng, còn chuyển mô-đun vẫn giữ hiệu ứng trượt và mờ dần. Trên bảng pin, dải màu chuyển động nhẹ nhàng theo hướng truyền điện. Khi bật Giảm chuyển động, dòng đứng yên nhưng số liệu vẫn cập nhật và nút giữ nền nhấn mà không đổi kích thước. Nếu tra tên địa điểm thất bại sau khi lấy vị trí, thời tiết giữ tọa độ; hủy vẫn dừng yêu cầu. Khi tải thêm lịch sử, thanh cuộn nằm trên danh sách mà không chừa cột trống. Khi chuyển trang, danh sách trở về đầu. Khi xóa một mục, mục đó mờ dần; khi bật Giảm chuyển động, mục đó biến mất ngay.
- Hỗ trợ nhiều màn hình, Spaces và ứng dụng toàn màn hình thông thường mà không kích hoạt hay lấy tiêu điểm.
- Khi kết nối nhiều màn hình, Cài đặt → Chung → Chế độ màn hình cho phép chọn chế độ Dynamic Island (vị trí camera hoặc tùy chỉnh), chế độ phần khuyết hoặc ẩn riêng từng màn hình. Với một màn hình, mục này được ẩn và dùng giao diện chung; kết nối lại sẽ khôi phục cấu hình đã lưu của từng màn hình. Việc mở rộng, thao tác nhanh, ghi âm và thông báo tạm thời chỉ thay thế đảo trên màn hình tương ứng. Bạn có thể chọn riêng màn hình hiển thị thông báo hoạt động. Chọn riêng màu đen, kính mờ hoặc Liquid Glass cho đảo thu gọn trên mỗi màn hình có hiển thị đảo. Màn hình chưa chọn vật liệu riêng sẽ dùng vật liệu chung.
- Trong Cài đặt → Thông báo và chăm sóc, bật «Hiện đảo khi không có hoạt động» để hiện đảo với vật liệu thu gọn đã chọn ở chế độ phần khuyết hoặc vị trí camera khi không có hoạt động. Tắt tùy chọn để ẩn đảo ở trạng thái này. Đảo ở vị trí tùy chỉnh vẫn hiển thị. Khi các màn hình dùng chế độ khác nhau, mục cài đặt sẽ nêu tên màn hình được áp dụng.
- “Phản chiếu thông báo hệ thống” (tắt theo mặc định, trong Cài đặt → Thông tin → Khác) phản chiếu biểu ngữ thông báo macOS từ ứng dụng khác lên Dynamic Island bằng quyền Trợ năng theo sự kiện, không thăm dò định kỳ. Nhấn để mở ứng dụng nguồn hoặc nhấn × để đóng; thông báo của chính Zisla được loại trừ. Trang chủ khi mở rộng giữ thông báo gần đây trong 30 phút (tạm dừng khi đang mở), xếp chồng và mở rộng theo nguồn, đồng thời thêm nút xóa tất cả trên thanh công cụ Trang chủ.
- Khi ẩn không có cửa sổ trong suốt thường trực bắt chuột hoặc vòng khung hình; theo dõi sự kiện toàn cục và kiểm tra hình học kích hoạt mở.
- Dùng một vật liệu hệ thống; chuyển nền đục khi Reduce Transparency bật.
- Đảo mở rộng và các bề mặt kính dùng chung (như Bảng lệnh và Tác vụ nhanh) tuân theo Cài đặt → Chung → Giao diện ở cả chế độ Liquid Glass và Kính Mờ: chế độ Sáng chuyển dần xuống phần đáy trong mờ hơi trắng sáng hơn, còn chế độ Tối chuyển dần xuống màu xám khói (giữ dải chuyển màu đục tương ứng khi bật Giảm độ trong suốt).
- Trong Cài đặt → Cài đặt chung → Kiểu Dynamic Island, mục “Cảnh sắc bốn mùa, lễ hội & thành phố” (tắt theo mặc định) thêm điểm nhấn nhỏ gọn ở hai góc tự động theo mùa hiện tại, lễ hội và ngôn ngữ ứng dụng (cùng hiệu ứng thời tiết trực tiếp nhẹ nhàng ở ô tìm kiếm và phần đầu Cài đặt khi bật thời tiết), đứng yên khi bật Giảm chuyển động.
- Trong Cài đặt → Cài đặt chung → Cử chỉ bàn di chuột, cả ba cử chỉ hai ngón đều bật mặc định và có thể bật/tắt riêng: vuốt ngang ở thanh đầu để chuyển mô-đun đã bật (hỗ trợ RTL), vuốt ngang trên thanh phương tiện thu gọn để chuyển bài và vuốt ngang trên thông báo tạm thời hoặc HUD thu gọn để đóng ngay. Không bao giờ chiếm quyền cuộn danh sách, thanh trượt hay vòng xoay cơ học và tôn trọng Giảm chuyển động.
- Phát hiện phần khuyết thật từ vùng an toàn hệ thống; màn hình ngoài không có dùng lớp phủ cùng đường viền.

Xem [thiết kế kiến trúc và hiệu năng](mac/Docs/architecture.md) về lựa chọn triển khai.

## Quyền riêng tư và quyền truy cập

zisla xin quyền khi tính năng đã bật cần lần đầu. Bạn có thể tắt mô-đun trong Cài đặt và thu hồi quyền trong cài đặt macOS bất cứ lúc nào. Vòng tiến trình trong Cài đặt → Quyền hiển thị số quyền đã cấp trên tổng số quyền.

| Phạm vi | Giới hạn |
| --- | --- |
| AI | Chỉ sự kiện có cấu trúc và siêu dữ liệu cục bộ; không đọc lời nhắc/câu trả lời. |
| Bảng nhớ tạm và tệp | Lịch sử bảng nhớ tạm và Thao tác nhanh có công tắc cục bộ riêng. Thao tác nhanh phụ trách phát hiện liên kết bảng nhớ tạm tại máy, đồng thời xử lý tải trình duyệt xong và tệp AirDrop độc lập với công tắc tiến độ tải. Nhận diện hoàn toàn trên thiết bị; mở liên kết hay chạy hành động chỉ sau nhấp hoặc phím kích hoạt rõ ràng. Chuyển tệp dùng bookmark giới hạn quyền, không sao chép gốc. |
| Ghi chú, thư, giọng nói | AppleScript/JXA với quyền tự động hóa. Chỉ ghi giọng nói khi hoạt động; xử lý bản chép gửi chữ chỉ đến mô hình cục bộ, nhà cung cấp từ xa hoặc hồ sơ CLI đã chọn. |
| Tải trình duyệt và đa phương tiện | Dùng tiến độ tệp công khai macOS, siêu dữ liệu MediaRemote và trạng thái đầu ra Core Audio; không đọc lịch sử trình duyệt. Khi thiếu lời đồng bộ, ứng dụng gửi tên bài và nghệ sĩ hiện tại đến LRCLIB; nếu không tìm thấy bài khớp, ứng dụng cũng truy vấn NetEase Cloud Music, Kuwo Music, Kugou Music và QQ Music để lấy lời và đầy đủ thông tin nghệ sĩ. Dạng sóng/trộn xử lý tại máy; ghi chỉ lưu âm thanh của nguồn bật. |
| Mạng | Thời tiết, IP công khai, chọn gương cập nhật, tải xuống, kiểm tra hạn mức AI bật, cài phụ thuộc/CLI liên hệ dịch vụ. Dịch, làm sạch giọng và sửa ghi hình AI dùng nhà cung cấp/CLI được chọn. Apple nhận dạng giọng nói có thể dùng mạng tùy hệ thống/ngôn ngữ. |

### Quyền theo tính năng

Xin quyền lần dùng đầu. Nếu đã từ chối, mở mục tương ứng trong **System Settings > Privacy & Security** và cho `zisla` phép; tên có thể khác theo phiên bản.

| Quyền hoặc cài đặt | Khi cần | Truy cập được cấp |
| --- | --- | --- |
| Điều khiển thiết bị và truy cập dữ liệu (Accessibility ở một số bản) | Tự chèn bản chép vào ô chữ ứng dụng hiện tại | Đọc/tìm ô không phải mật khẩu, gửi qua Accessibility hoặc `Cmd+V`. Không quyền vẫn sao chép vào bảng nhớ tạm. |
| Micrô | Nhập giọng nói hoặc bật micrô studio | Thu micrô được chọn để ghi hoặc theo dõi đã bật. |
| Nhận dạng giọng nói | Đổi ghi âm thành chữ | Chỉ xử lý giọng nói được ghi khi hoạt động; nhập cần cả Micrô và Nhận dạng giọng nói. |
| Truy cập toàn bộ đĩa | Xem thư khi Mail.app không chạy | Đọc chỉ mục `~/Library/Mail` để hiện tài khoản, người gửi, chủ đề, tóm tắt, giờ và trạng thái đọc; đường chỉ mục này cần quyền. |
| Tự động hóa | Đọc, soạn, trả lời, đánh dấu, xóa Mail.app; đọc/ghi Apple Notes | Điều khiển ứng dụng tương ứng; có thể thu hồi Mail/Notes riêng. |
| Lịch; Lời nhắc | Mô-đun lịch trình | Đọc/quản lý sự kiện và lời nhắc với quyền riêng. |
| Dịch vụ vị trí | Thời tiết nơi hiện tại | Xin vị trí một lần, không theo dõi liên tục; nơi thêm thủ công không cần. |
| Camera | Gương hoặc xem trước/ghi camera studio | Dùng camera được chọn khi tính năng hoạt động. |
| Theo dõi đầu vào | Âm, thống kê, vệ sinh bàn phím, phím chỉ bổ trợ/nút chuột bên | Quan sát sự kiện tính năng bật, thống kê tại máy; phím tắt toàn cục thông thường không cần. |
| Bluetooth | Pin phụ kiện trong Hệ thống → Pin | Chỉ thông tin công khai của thiết bị nối/ghép đôi. |
| Ghi màn hình và âm hệ thống (Screen Recording ở bản cũ) | Ảnh, xem cửa sổ, ghi, dạng sóng, trộn ứng dụng | Đọc hình và nguồn âm đã chọn; lưu nguồn bật tại máy; trộn cần macOS 14.4+. |
| Thông báo | Pomodoro | Một âm và thông báo tại máy khi hết giờ. |
| Thư mục người dùng chọn (không cấp thủ công) | Chuyển, nhập/xuất, chọn thư mục tải | Bộ chọn tệp hệ thống cấp thư mục; không cần truy cập toàn bộ đĩa. |

Thu hồi quyền chỉ tắt tính năng tương ứng. Nếu chưa dùng được sau thay đổi, thoát và mở lại zisla rồi thử.

[Hướng dẫn macOS](mac/README.md) mô tả đầy đủ quyền và mạng.

## Tài liệu

| Tài liệu | Mục đích |
| --- | --- |
| [Phát triển macOS](mac/README.md) | Mô-đun, AI, build, kiểm thử, ghi hiệu năng ra JSONL cho bản gỡ lỗi/chính thức, quyền và giới hạn. |
| [Hướng dẫn website — tiếng Anh](../../../web/README.md) | Phát triển tại máy, bản sản xuất, liên kết tải hiện tại. |
| [Hướng dẫn phim — tiếng Anh](../../../promo/README.md) | Remotion, xem trước, kết xuất, bố cục, nhạc, giấy phép. |
| [Kiến trúc và hiệu năng](mac/Docs/architecture.md) | Mép trên, cửa sổ, đồng thời, đa phương tiện, an toàn tải. |
| [Tham chiếu CLI](mac/Docs/cli-reference.md) | Nhà cung cấp, lệnh, trường, mã thoát `zislactl`. |
| [Ký và phát hành](mac/Docs/releasing.md) | Ký, công chứng, DMG, kênh cập nhật, nghiệm thu. |
| [Đóng góp](CONTRIBUTING.md) | Môi trường, nhánh, commit, yêu cầu PR. |

## Đóng góp

Hoan nghênh issue và pull request. Đọc [hướng dẫn đóng góp](CONTRIBUTING.md) trước. Báo bảo mật riêng qua [GitHub Security Advisories](https://github.com/wzz6423/zisla/security/advisories/new), không mở issue công khai.

## Giấy phép

[PolyForm Noncommercial License 1.0.0](../../../LICENSE.md). Cho phép phi thương mại; không cho phép bán phần mềm hoặc mục đích thương mại khác.
