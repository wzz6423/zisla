import { createCatalog } from './createCatalog';

export const vi = createCatalog({
  meta: {
    documentTitle: 'zisla · Không gian làm việc động',
    description:
      'zisla là không gian macOS cho tác vụ AI, báo cáo hằng ngày và biên tập bản ghi, với thú cưng tùy chỉnh, ảnh chụp và quyền ở một nơi.',
    ogTitle: 'zisla · Đưa mọi thứ đang diễn ra đến nơi bạn có thể thấy',
    ogDescription:
      'Theo dõi tác vụ AI và ngày của bạn, ghi và biên tập trên Mac, nhập thú cưng và quản lý quyền ở một nơi.',
  },
  tagline: 'Không gian làm việc động nguyên bản cho macOS',
  header: {
    navAriaLabel: 'Điều hướng chính',
    brandHomeAriaLabel: 'Trang chủ zisla',
    menuOpenLabel: 'Mở menu điều hướng',
    menuCloseLabel: 'Đóng điều hướng',
    menuButtonTitle: 'Mở điều hướng',
    navItems: {
      help: "Trợ giúp",
      showcase: 'Tính năng',
      ai: 'Quy trình AI',
      download: 'Tải xuống',
      changelog: 'Nhật ký thay đổi',
      faq: 'Câu hỏi thường gặp',
      developers: 'Nhà phát triển',
    },
    downloadCta: 'Tải xuống',
    downloadCtaAriaLabel: 'Đến phần tải xuống',
    languageLabel: 'Ngôn ngữ giao diện',
    themeLabel: 'Giao diện',
    themeModes: { auto: 'Tự động (theo hệ thống)', light: 'Chế độ sáng', dark: 'Chế độ tối' },
  },
  hero: {
    eyebrow: 'KHÔNG GIAN LÀM VIỆC MACOS NGUYÊN BẢN',
    title: 'zisla<br><em>Điều đang diễn ra,<br>ngay nơi bạn có thể thấy.</em>',
    lede:
      'Gom tác vụ AI, phương tiện, tệp và lịch ở đầu màn hình. Sau khi bạn sao chép, một thanh thao tác nhanh riêng hiển thị bản xem trước và gợi ý bước tiếp theo. Thanh xuất hiện khi cần rồi thu lại khi xong.',
    downloadCta: 'Tải xuống',
    downloadCtaAriaLabel: 'Tải xuống',
    sourceCta: 'Xem mã nguồn',
    sourceCtaAriaLabel: 'Xem mã nguồn zisla trên GitHub',
    hints: [
      'Di chuyển con trỏ lên đầu màn hình để mở rộng, không cần nhấp',
      'Sau khi sao chép, nhấn Command+N cho bước thông minh tiếp theo',
      'Tự thu lại mà không làm gián đoạn công việc',
    ],
  },
  proof: {
    ariaLabel: 'Tổng quan sản phẩm',
    items: {
      modules: { title: '{count} mô-đun trên cùng', desc: 'Bật các quy trình bạn cần' },
      os: { title: 'macOS 14+', desc: 'Trải nghiệm desktop nguyên bản' },
      displays: { title: 'Nhiều màn hình', desc: 'Hoạt động với màn hình có notch và màn hình ngoài' },
      local: { title: 'Ưu tiên cục bộ', desc: 'Trạng thái AI không bao giờ đọc cuộc trò chuyện' },
    },
  },
  showcase: {
    eyebrow: 'MỘT ĐIỂM TRUY CẬP / QUY TRÌNH HẰNG NGÀY',
    title: 'Quy trình hằng ngày, <span>ở đầu màn hình.</span>',
    lede:
      'Từ tác vụ AI đến clipboard, lịch và trạng thái hệ thống, zisla gom các quy trình desktop rời rạc vào một điểm truy cập.',
    ariaLabel: 'Danh mục tính năng zisla',
    summaryMono: '{modules} MÔ-ĐUN / {groups} QUY TRÌNH',
    summaryLede: "Các tính năng này dựa trên mã nguồn hiện tại, bao gồm cả phần chưa phát hành. Hãy xem ghi chú của phiên bản đã cài để biết tính năng nào khả dụng.",
    summaryNote: '{modules} mô-đun trên cùng và {features} khả năng độc lập, từ xem trước cửa sổ và chụp màn hình đến quản lý AI và ứng dụng đề xuất.',
    groupNames: {
      island: 'Quy trình trên cùng',
      ai: 'Quy trình AI',
      daily: 'Thông tin hằng ngày',
      tools: 'Tiện ích',
    },
    groupCount: '{count} mô-đun',
    pointsAriaLabel: 'Điểm nổi bật của {name}',
    modules: {
      dashboard: { name: 'Trang chính', caption: 'Thẻ động chỉ xuất hiện khi có phiên tập trung, tác vụ AI, lượt tải hoặc thẻ trạng thái được gửi đang hoạt động; khi không có gì xảy ra, chúng không chiếm chỗ. Trang chính nhóm các tác vụ AI đang chạy theo ứng dụng và hiển thị trực tiếp thẻ trạng thái gửi bằng zislactl card-update cùng các thao tác nhanh tùy chọn.', points: ['Xuất hiện khi cần', 'Tiến trình trực tiếp', 'Bố cục tự điều chỉnh'] },
      shelf: { name: 'Kệ', caption: "Giữ tệp trên kệ để tìm, chọn và chia sẻ. Tạo ZIP hoặc PDF, đổi kích thước hay định dạng ảnh và gửi phương tiện tới ghi chú hoặc studio. Bấm chuột phải vào một mục trên kệ để ghim mục đó lên màn hình nền. Tùy chọn “Cho phép chỉnh sửa lại ảnh chụp đã lưu tạm” được bật mặc định. Chọn “Tiếp tục chỉnh sửa” trên thẻ ảnh chụp ở kệ. Cấu hình thả tệp hỗ trợ sao chép, di chuyển, nén ZIP, chuyển tệp gốc vào Thùng rác, đổi kích thước hoặc định dạng ảnh, chuyển đổi âm thanh và mở Chuyển qua mạng nội bộ. Chia sẻ tệp đã chọn qua mạng nội bộ bằng mã QR hoặc liên kết dùng lại được trong thời hạn từ 1 đến 60 phút. Để tải xuống, cả hai thiết bị phải duy trì kết nối với cùng một mạng nội bộ.", points: ['Tìm kiếm, hàng loạt và Cấu hình thả tệp', 'Ảnh thành PDF và Ghi chú nhanh', 'Sửa video trong studio'] },
      clipboard: { name: 'Clipboard', caption: "Tìm lịch sử cục bộ và chữ trong ảnh. Lọc theo loại hoặc ứng dụng, lưu mục yêu thích và gửi đến Ghi chú nhanh. Bật Dán theo thứ tự để thu thập văn bản, ảnh và tệp đúng thứ tự sao chép rồi dán từng mục bằng phím tắt tùy chỉnh hoặc từ thanh menu.", points: ["Lịch sử trong đảo", "Lọc theo loại", "Hàng đợi Dán theo thứ tự"] },
      aiMonitor: { name: 'Trình theo dõi AI', caption: 'Tổng hợp tác vụ và trạng thái từ CLI AI, ứng dụng desktop và IDE. Dữ liệu số đáng tin cậy tạo xu hướng token và bản đồ hoạt động; chọn ngày để xem token đầu vào, đầu ra và tổng theo nhà cung cấp và mô hình. Xem lịch sử, xuất toàn bộ thành .xlsx hoặc xóa trong Cài đặt. Hiển thị hạn mức thực còn lại, thời điểm đặt lại và cảnh báo hạn mức thấp, gồm khung 5h/7d và ngân sách Grok Build bằng đô la khi có dữ liệu. Không đọc nội dung prompt hay câu trả lời. Các bố cục đảo gọn cũng hiển thị hạn mức còn lại bằng vòng tròn. Chọn khu vực tài khoản riêng biệt; bản ghi sử dụng hằng ngày và màu hạn mức còn lại nhất quán giữa các bố cục. Hạn mức Gemini và Claude/GPT của Antigravity có theo dõi, hiển thị và cảnh báo riêng. Hạn mức trò chuyện Gemini App dùng Cookie web của tài khoản Google đã chọn; Gemini CLI được theo dõi riêng. Lịch sử token bao gồm mức sử dụng được lưu trong cơ sở dữ liệu cuộc trò chuyện cục bộ của Antigravity. Hạn mức tháng bên thứ ba của Google AI Ultra được theo dõi riêng theo từng agent là OpenCode · Gemini, Pi · Gemini, Hermes Agent · Gemini, omp · Gemini, OpenClaw · Gemini và fx · Gemini; Amp · Gemini được đánh dấu chưa hỗ trợ tra cứu cục bộ.', points: ['Tác vụ từ nhiều công cụ AI', 'Lịch sử mô hình và xuất .xlsx', 'Hạn mức và thời điểm đặt lại'] },
      keyboardSound: { name: 'Âm thanh bàn phím', caption: 'Phát 20 âm thanh bàn phím cơ tích hợp cho phím bấm toàn hệ thống, có âm lượng và biến thiên cao độ tự nhiên. Bật thống kê gõ cục bộ để xem tổng quan, xu hướng, lịch sử, dòng thời gian ứng dụng và bản đồ phím F1-F12. Tổng nhập giọng nói, thời gian đọc chính tả, tốc độ và thời gian tiết kiệm cũng có trên bảng bàn phím. Cấu hình mới bật âm thanh và thống kê; có thể tắt riêng.', points: ['20 âm thanh tích hợp', 'Âm thanh nhả phím và biến thiên cao độ', 'Thống kê bật tắt riêng'] },
      download: { name: 'Trình tải xuống', caption: "Dán liên kết hoặc để zisla nhận liên kết từ clipboard khi bật. Chọn video hoặc âm thanh và tải vào thư mục mặc định hay thư mục bạn chọn. Liên kết được hỗ trợ hiển thị nguồn, tiến trình theo phần trăm và hiệu ứng gợn nước khi hoàn tất. Chọn thư mục tải xuống trong Cài đặt → Vị trí lưu, riêng với ảnh chụp và bản ghi. Liên kết Bilibili tải phần video đã chọn. Quản lý thành phần tại Cài đặt → Thành phần phụ thuộc và chọn cập nhật hằng ngày các thành phần đã cài. Thành phần yt-dlp chính thức tích hợp khả năng giả lập trình duyệt. Zisla kiểm tra ngoại tuyến trước khi cài đặt hoặc thay thế; không cần cài riêng curl-impersonate. Proxy tùy chọn hỗ trợ tải nội dung đa phương tiện, yêu cầu CLI AI và công cụ được quản lý.", points: ['Chế độ video / âm thanh', 'Thư mục mặc định hoặc tùy chỉnh', 'Nguồn và tiến trình trực tiếp'] },
      agenda: { name: 'Lịch và thời tiết', caption: 'Hiển thị thời tiết tại vị trí hiện tại và tối đa sáu nơi đã chọn. Xem, thêm hoặc xóa sự kiện và lời nhắc, rồi đánh dấu lời nhắc đã hoàn tất. Sự kiện có liên kết họp hiển thị đếm ngược 10 phút trước giờ bắt đầu và cho phép tham gia bằng một lần bấm. Tạo ghi chú họp hoặc liên kết và gỡ liên kết ghi chú theo vị trí có sẵn. Thời gian cập nhật danh sách thời tiết nằm trên hàng tiêu đề, bên trái nút làm mới. Khi thông tin thời tiết chưa đầy đủ, các nguồn khác bổ sung cho kết quả đầy đủ nhất; dữ liệu hiện có được giữ lại nếu không lấy được phần còn thiếu.', points: ['Thời tiết và lịch', 'Đếm ngược 10 phút trước cuộc họp', 'Tham gia và liên kết ghi chú'] },
      mail: { name: 'Mail', caption: 'Đọc các tài khoản được bật trong Mail. Xem hộp thư đến, đánh dấu một thư hoặc tất cả thư đang hiển thị trong danh sách đã đọc, trả lời, soạn và chuyển thư vào Thùng rác ngay trong đảo. Chọn tệp đính kèm khi soạn; hướng dẫn rõ ràng sẽ xuất hiện nếu thiếu quyền. Hộp thư đến được làm mới trong nền mỗi 5 phút. Danh sách thư chỉ cuộn theo chiều dọc; người gửi, tiêu đề và bản xem trước quá dài được rút gọn ở cuối dòng. Khi danh sách có thể cuộn, thanh cuộn luôn hiển thị mà không làm thay đổi chiều rộng của các hàng. Khi mở lại đảo, thư đã chọn sẽ hiện lại nếu vẫn còn trong danh sách.', points: ['Tài khoản Mail', 'Trả lời và soạn trong đảo', 'Hướng dẫn quyền minh bạch'] },
      quickNotes: { name: 'Ghi chú nhanh', caption: 'Dùng ứng dụng Ghi chú của hệ thống để xem, sửa, tạo và xóa ghi chú với bản xem trước Markdown trực tiếp, và nhảy thẳng đến chín ghi chú đầu tiên bằng Command+1 đến 9. Bản nháp tự động được ghi lại. Xem trước tệp đính kèm viết tay và sửa văn bản phía trước hoặc sau, đồng thời giữ nguyên bản gốc. Dùng Command và phím mũi tên để di chuyển giữa các ghi chú. Văn bản được dán theo kiểu chữ gốc của phần nội dung.', points: ['Dữ liệu nằm trong Ghi chú', 'Trình soạn Markdown', 'Tự động lưu bản nháp'] },
      volumeMixer: {
        name: 'Bộ trộn âm lượng theo ứng dụng',
        caption: 'Điều chỉnh âm lượng và tắt tiếng riêng cho từng ứng dụng đang phát âm thanh. Cần macOS 14.4 trở lên và quyền ghi âm thanh hệ thống. Ghi nhớ âm lượng cho từng ứng dụng và bỏ nguồn âm thanh cũ khi dừng phát. Chỉnh âm lượng đầu ra và độ sáng bằng hai nút điều khiển cạnh nhau trong bộ trộn trên đảo, hoặc tắt tiếng micrô mặc định. Thông báo sử dụng camera và micrô xuất hiện trên đảo khi thu gọn. Khi ứng dụng khác dùng micrô lúc micrô đang tắt tiếng, đảo sẽ hiển thị trạng thái tắt tiếng trong chốc lát. Mỗi ứng dụng hiển thị biểu tượng, tên, thanh âm lượng và nút tắt tiếng trên một hàng. Màn hình ngoài đặt âm lượng bên trái và độ sáng bên phải trên cùng hàng. Cursor nhập tối đa 168 ngày sử dụng lần đầu, sau đó đọc các thay đổi tăng dần với phần chồng lấn 24 giờ.',
        points: ['Âm lượng từng ứng dụng', 'Tắt tiếng riêng', 'macOS 14.4+'],
      },
      toolbox: { name: 'Tiện ích', caption: 'Bộ đếm tập trung, giữ màn hình sáng, vệ sinh màn hình và bàn phím có chặn cả F1-F12, máy nhắc chữ, gương và Thùng rác trong một trang. Tạm dừng, tiếp tục hoặc đặt lại Pomodoro và theo dõi tiến độ ở cả bố cục gọn ngang và dọc. Bắt đầu dọn tệp không cần thiết từ tiện ích bằng cài đặt dọn hệ thống và theo dõi tiến độ cùng kết quả trên đảo. Tên bộ hẹn giờ chỉ áp dụng cho phiên hiện tại và trở về tên mặc định khi phiên kết thúc hoặc bị hủy. Khi đảo thu gọn, biểu tượng mặt trời cho biết màn hình được giữ sáng, còn biểu tượng máy tính xách tay cho biết máy được ngăn chuyển sang chế độ ngủ khi không sử dụng. Chạy nhiều bộ đếm ngược có tên cùng với Pomodoro. Bạn có thể tạm dừng, tiếp tục hoặc hủy từng bộ đếm. Phần khuyết hiển thị bộ đếm sắp hết giờ nhất, còn đảo nổi hiển thị tối đa hai hàng. Bật Giữ Sáng sẽ tắt cài đặt ngủ của hệ thống. Tắt tính năng này sẽ bật lại cài đặt đó nếu bộ hẹn giờ giữ Mac và màn hình bật không chạy. Thiết lập này vẫn giữ nguyên sau khi thoát zisla; hãy mở lại zisla rồi tắt trực tiếp tính năng này để khôi phục chế độ ngủ bình thường. “Hẹn giờ giữ Mac và màn hình bật” nằm trong Hộp công cụ mà không có công tắc riêng. Tính năng giữ màn hình sáng và ngăn máy Mac ngủ khi không hoạt động hoặc khi đóng nắp trong thời gian bạn chọn (mặc định 30 phút). Cấp quyền quản trị viên nếu được hỏi. Bạn có thể xem thời gian còn lại hoặc hủy sớm. Trong Hộp công cụ kiểu skeuomorphic, biểu tượng dọn màn hình, dọn bàn phím, dọn tệp và Thùng rác có màu trắng tinh khi nghỉ. Phần bên trong biểu tượng màn hình, bàn phím và Thùng rác vẫn trong suốt cho đến khi rê chuột, kích hoạt hoặc bắt đầu hoạt ảnh.', points: ['Đếm giờ tập trung', 'Chặn F1-F12 khi dọn dẹp', 'Teleprompter và gương · đóng bằng nút × ở góc trên bên phải · khi đóng, đổi kích thước quanh tâm và hiện dần nội dung đảo'] },
      system: { name: 'Trạng thái hệ thống', caption: "Theo dõi CPU, GPU, bộ nhớ, đĩa, mạng, quạt và nhiệt độ NVMe SMART khi có dữ liệu. Xem lịch sử từng phút theo khoảng ngày, xuất .xlsx hoặc xóa trong Cài đặt. Kiểm tra sức khỏe, chu kỳ, nhiệt độ, dung lượng pin, pin thiết bị gần đó và IPv4/IPv6 công cộng. Chọn chế độ nguồn tự động khi cắm điện hoặc dùng pin, với tùy chọn tiết kiệm điện ở mức 20% trở xuống. Sạc ngay đến 100% khi macOS cho phép. Xem xét bộ nhớ đệm, nhật ký, tùy chọn còn sót và không gian AI bị bỏ lại trước khi chuyển vào Thùng rác; có thể tự dọn mỗi 7, 15 hoặc 30 ngày. Tự dọn theo lịch mặc định tắt; chọn chỉ mục đáng tin cậy hoặc tất cả mục có thể xử lý, kể cả mục cần xem xét. Chạy dọn dẹp ở chế độ nền với tiến độ và kết quả trên đảo. Tìm các bản cài đặt ứng dụng trùng lặp và tệp còn sót sau khi cập nhật. Biểu tượng giám sát có thể hiển thị riêng, gộp thành hai hàng hoặc thành một biểu tượng trạng thái chung. Thiết lập tự động chuyển chế độ nguồn tại Cài đặt → Trạng thái hệ thống và dọn dẹp → Chế độ nguồn.", points: ['Theo dõi cấp chip', 'Biểu đồ lịch sử và xuất .xlsx', 'Kiểm tra trước khi chuyển vào Thùng rác'] },
    },
  },
  extensions: {
    eyebrow: 'TRONG VÀ NGOÀI ĐẢO',
    title: 'Rời khỏi đảo, <span>vẫn là công cụ desktop.</span>',
    lede: 'Ảnh chụp, công cụ ảnh và âm thanh, nhập giọng nói, phương tiện, tải xuống trình duyệt và quản lý AI xuất hiện ở nơi dễ truy cập.',
    ariaLabel: 'Khả năng desktop độc lập',
    summaryMono: 'VƯỢT RA NGOÀI ĐẢO',
    summaryLede: 'Các khả năng dùng thường xuyên, mỗi khả năng ở đúng vị trí tự nhiên.',
    summaryNote: 'Xem trước cửa sổ, chụp màn hình và Thao tác nhanh luôn dễ truy cập; ứng dụng đề xuất giúp bạn tìm thêm công cụ cho máy tính.',
    features: {
      floatingIsland: {
        title: 'Đảo nổi thích ứng với bố cục',
        description: 'Dùng vị trí camera hoặc chọn vị trí ở cạnh màn hình. Vị trí tùy chỉnh được nhớ khi đổi chế độ. Bố cục gọn ngang và dọc thay đổi chiều dài theo biểu tượng trạng thái, tác vụ AI, tải xuống và phương tiện, có tùy chọn hiển thị thêm thông tin. Kéo để sắp xếp các mô-đun trong Cài đặt → Bố cục Dynamic Island, hoặc khôi phục thứ tự mặc định. Bạn cũng có thể đặt thứ tự ưu tiên cho thông tin trạng thái gọn trên cùng trang này. Khi kết nối nhiều màn hình, Cài đặt → Chung → Chế độ màn hình cho phép chọn chế độ Dynamic Island (vị trí camera hoặc tùy chỉnh), chế độ phần khuyết hoặc ẩn riêng từng màn hình. Với một màn hình, mục này được ẩn và dùng giao diện chung; kết nối lại sẽ khôi phục cấu hình đã lưu của từng màn hình. Việc mở rộng, thao tác nhanh, ghi âm và thông báo tạm thời chỉ thay thế đảo trên màn hình tương ứng. Bạn có thể chọn riêng màn hình hiển thị thông báo hoạt động. Chọn riêng màu đen, kính mờ hoặc Liquid Glass cho đảo thu gọn trên mỗi màn hình có hiển thị đảo. Màn hình chưa chọn vật liệu riêng sẽ dùng vật liệu chung. Khi đảo mở rộng, nhấn Command+Mũi tên trái hoặc Command+Mũi tên phải để lần lượt chuyển qua các mô-đun đang hiển thị. “Đảo nổi khi thu gọn” mặc định tắt. Ở phần khuyết hoặc vị trí camera, thông báo tạm thời, hạn mức và tiến độ tải xuống xuất hiện trong các viên nang ở hai bên. Mỗi bên có tối đa một viên nang. Tắt tiếng micrô là thông báo tạm thời theo mức ưu tiên của lời nhắc tạm thời và tự động thu lại sau thời lượng phản hồi hiện có. Thiết bị đang tắt tiếng không có biểu tượng thường trực. Tất cả viên nang có cùng chiều cao với viên nang tắt tiếng. Tác vụ AI chạy lâu và nội dung đa phương tiện vẫn ở đảo chính. Cả hai kiểu hiển thị hạn mức đều đặt biểu tượng của nhà cung cấp ở tâm vòng tròn. Kiểu gọn chỉ hiện vòng tròn và biểu tượng; kiểu chi tiết hiện thêm số liệu. Chiều rộng của viên nang chi tiết thay đổi theo nội dung. Thú cưng dịch ra ngoài ở bên đang đứng. Trong hiệu ứng kiểu iPhone, viên nang kéo ra khỏi đảo chính. Phần nối giãn ra, dày ở phía đảo chính và thuôn mỏng về phía viên nang, đối xứng ở hai bên, rồi thắt lại và đứt. Khi đứng yên, viên nang tách hẳn khỏi đảo chính. Khi viên nang biến mất, chuyển động diễn ra theo chiều ngược lại để nhập vào đảo chính. Các viên nang vẫn hiển thị trong ảnh chụp màn hình. Tất cả đảo nổi và phần nối tạm thời dùng chất liệu thu gọn đã chọn — đen, kính mờ hoặc Liquid Glass — bao gồm lựa chọn riêng cho từng màn hình. Trong Cài đặt → Chung → Kiểu Dynamic Island, “Phong cách Dynamic Island” có “Mô phỏng vật thật” hoặc “Phẳng” (mặc định); kiểu mô phỏng vật thật có bộ hẹn giờ cơ học với trống kim loại có vạch chia và kim chỉ cố định, đặt thời lượng bằng cách kéo hoặc cuộn, đồng thời giữ dáng nút gọn gàng với lớp bóng kính nhẹ, ánh sáng dịu khi di chuột hoặc bật và hiệu ứng lõm khi nhấn; điểm sáng được tiết chế. Không thể đổi thời lượng bằng trống khi bộ hẹn giờ đang chạy hoặc tạm dừng. “Làm sạch Màn hình” lan màu đen từ điểm nhấp ra toàn màn hình (đen ngay khi bật Giảm chuyển động); “Giữ Sáng” mô phỏng vật thật giữ mặt trời và chữ bên trái cùng dòng sáng vàng dịu bên phải, chỉ chảy nhẹ liên tục khi bật và đứng yên khi bật Giảm chuyển động. Đảo mở rộng và các bề mặt kính dùng chung (như Bảng lệnh và Tác vụ nhanh) tuân theo Cài đặt → Chung → Giao diện ở cả chế độ Liquid Glass và Kính Mờ: chế độ Sáng chuyển dần xuống phần đáy trong mờ hơi trắng sáng hơn, còn chế độ Tối chuyển dần xuống màu xám khói (giữ dải chuyển màu đục tương ứng khi bật Giảm độ trong suốt). Trong Cài đặt → Cài đặt chung → Kiểu Dynamic Island, mục “Cảnh sắc bốn mùa, lễ hội & thành phố” (tắt theo mặc định) thêm điểm nhấn nhỏ gọn ở hai góc tự động theo mùa hiện tại, lễ hội và ngôn ngữ ứng dụng (cùng hiệu ứng thời tiết trực tiếp nhẹ nhàng ở ô tìm kiếm và phần đầu Cài đặt khi bật thời tiết), đứng yên khi bật Giảm chuyển động. “Phản chiếu thông báo hệ thống” (tắt theo mặc định, trong Cài đặt → Tính năng → Thông tin và thông báo) phản chiếu biểu ngữ thông báo macOS từ ứng dụng khác lên Dynamic Island bằng quyền Trợ năng theo sự kiện, không thăm dò định kỳ. Nhấn để mở ứng dụng nguồn hoặc nhấn × để đóng; thông báo của chính Zisla được loại trừ.',
        detail: 'Vị trí tùy chỉnh · Biểu tượng trạng thái thường trực · Thông tin thích ứng · Kết nối mới thay thế thông báo cũ',
      },
      dailyBriefing: {
        title: 'Một ngày trong báo cáo hằng ngày',
        description: "Chọn từ tám mẫu, chọn dữ liệu sử dụng, nhập liệu, hệ thống và hoạt động zisla rồi xem trước. Xuất PNG thủ công hoặc vào giờ hằng ngày đã chọn. Lịch sử Thời gian sử dụng chỉ dùng khi được bật và có sẵn. Chọn thư mục xuất riêng trong Cài đặt → Vị trí lưu. Bạn cũng có thể đưa vào hạn mức thực còn lại của tài khoản và thời điểm lấy dữ liệu. Xuất tự động được lên lịch đúng giờ đã chọn và dùng lại số đo hệ thống hiện có.",
        detail: '8 mẫu · Chọn nội dung · Xem trước và xuất PNG theo lịch',
      },
      userCare: {
        title: 'Nhắc chăm sóc khi làm việc',
        description: 'Đặt khoảng nhắc nghỉ, uống nước, vận động và nghỉ mắt. Thông điệp thay đổi theo chủ đề và thời điểm trong ngày. Nghỉ tự nhiên, khóa và ngủ đặt lại bộ đếm. Hoàn tất tập trung và thao tác ghi chú có thể hiển thị phản hồi ngắn. Bật hoặc tắt trong Cài đặt.',
        detail: 'Khoảng nhắc tùy chỉnh · Thông điệp theo giờ · Emoji và kaomoji ngẫu nhiên',
      },
      contextNotes: {
        title: 'Ghi chú gắn với vị trí',
        description: 'Lưu ghi chú có thể sửa cho trang web, cửa sổ ứng dụng hoặc màn hình nền và thấy khi quay lại. Đính kèm ảnh cửa sổ, quản lý trên kệ và đặt nhắc lặp lại từ một giờ đến ba ngày hoặc tắt nhắc.',
        detail: 'Ghi chú vị trí · Ảnh cửa sổ · Nhắc lặp lại',
      },
      recording: {
        title: 'Ghi và biên tập trong studio',
        description: "Ghi màn hình, cửa sổ hoặc vùng, sửa các rãnh, phụ đề và hiệu ứng hình/giọng rồi xuất. HDR trên thiết bị phù hợp và nhập từ kệ. Bạn có thể ghi cả Đảo động khi quay toàn màn hình hoặc một vùng đã chọn. Tùy chọn này mặc định tắt và không áp dụng khi ghi một cửa sổ riêng lẻ. Máy nhắc chữ trên thanh ghi luôn nổi phía trên và mặc định không xuất hiện trong video.",
        detail: 'Hiệu ứng chân dung và giọng nói · Vệt con trỏ có màu · Phát và xuất nhiều rãnh',
      },
      permissions: {
        title: 'Quyền hệ thống ở một nơi',
        description: "Xem trạng thái tại Cài đặt → Quyền, bắt đầu yêu cầu được hỗ trợ hoặc mở trang hệ thống tương ứng. Trạng thái quyền cập nhật sau khi được cấp quyền truy cập. Trợ giúp kéo ứng dụng hỗ trợ các quyền yêu cầu thêm ứng dụng. Vòng tiến trình trong Cài đặt → Quyền hiển thị số quyền đã cấp trên tổng số quyền.",
        detail: "Trạng thái quyền · Yêu cầu và liên kết",
      },
      imageTools: {
        title: 'Công cụ hình ảnh',
        description: 'Chín công cụ cục bộ trong Cài đặt: nén; chuyển PNG, JPEG, WebP, AVIF và JPEG XL; đổi kích thước và cắt; so sánh định dạng nhỏ nhất; xoay và lật; hình mờ; khảm và làm mờ; nhận dạng chữ và bảng; xóa nền. Xuất hàng loạt hoặc ZIP với thư mục riêng trong Cài đặt → Vị trí lưu. Hình mờ chữ hoặc ảnh có thể đặt một lần hoặc lặp trên toàn trang, với màu (chỉ chữ), vị trí (đặt một lần), kích thước, độ mờ, góc xoay và khoảng cách (lặp toàn trang) tùy chỉnh.',
        detail: '9 công cụ cục bộ · Năm định dạng · Xuất hàng loạt và ZIP · Hoạt ảnh theo thao tác',
      },
      audioTools: {
        title: 'Công cụ âm thanh',
        description: '27 thao tác cục bộ trong Cài đặt, gồm chuyển đổi, nén, cắt, chia đoạn, nối và trộn, lấy âm thanh từ video, chuẩn hóa LUFS, tăng giảm dần, tốc độ và cao độ, khử nhiễu và xóa khoảng lặng, EQ, dải động, kênh và thẻ. Cần FFmpeg và ffprobe; chọn tệp hoặc thư mục khi xuất.',
        detail: '27 thao tác cục bộ · Chỉnh sửa và trộn · FFmpeg và ffprobe · Hoạt ảnh theo thao tác',
      },
      pdf: {
        title: 'Công cụ PDF',
        description: "Có trong Cài đặt. 13 thao tác ngay trên máy: hợp nhất, tách, xoay, cắt, chuyển đổi ảnh và tệp Office, kết xuất ảnh, trích xuất văn bản, thêm hình mờ và số trang, mã hóa, xóa mật khẩu và sửa siêu dữ liệu. Chữ và ảnh dùng chung một trang thêm hình mờ, đặt một lần hoặc lặp trên toàn trang, với màu (chỉ chữ), vị trí (đặt một lần), kích thước, độ mờ, góc xoay và khoảng cách (lặp toàn trang) tùy chỉnh. Văn bản tài liệu vẫn chọn được. Xuất có hình mờ giữ nguyên trang đích, vị trí và mức thu phóng của liên kết nội bộ PDF.",
        detail: '13 công cụ trên máy · Hợp nhất theo thứ tự bạn muốn · Không có dữ liệu rời khỏi Mac · Hoạt ảnh theo thao tác',
      },

      windowPreviews: {
        title: 'Xem trước cửa sổ, nhấp để chuyển',
        description:
          'Xem trước cửa sổ từ Dock hoặc khi dùng Command-Tab, rồi bấm thẻ để kích hoạt cửa sổ. Các cửa sổ được sắp xếp từ cũ (bên trái) đến mới (bên phải), và di chuột lên thẻ xem trước Dock sẽ hiển thị tạm cửa sổ trên màn hình trước khi bấm. Cấu hình mới bật tính năng này; quản lý tính năng và quyền trong Cài đặt. Lọc cửa sổ đã đóng và trùng lặp; ẩn bản xem trước Dock trong khi menu ngữ cảnh đang mở.',
        detail: 'Dock và Command-Tab · Bấm để chuyển cửa sổ · Có thể cấu hình',
      },
      capture: { title: 'Ảnh chụp, ảnh cuộn và ghim', description: 'Chọn vùng thông minh giúp Hình chữ nhật và Bút tô sáng đánh dấu văn bản hoặc liên kết qua nhiều dòng. Có thể chỉnh bán kính góc chữ nhật. ' + 'Chụp, ghim hoặc ghép ảnh cuộn bằng phím tắt tùy chỉnh. Tô sáng vùng, trích phần ảnh, bo góc và giữ chú thích khi xuất. Nhận dạng và sao chép chữ, dịch rồi sao chép kết quả hoặc xuất bảng sang .xlsx. Lưu ảnh trên kệ. Cài đặt kiểm tra xung đột với nhập giọng nói và Thao tác nhanh. Hộp thoại lưu mở trong thư mục ảnh chụp của Cài đặt → Vị trí lưu. Ảnh đã ghim được giữ khi chụp tiếp. Dùng cuộn tự động chậm cho ảnh chụp dài và chụp HDR trên thiết bị được hỗ trợ. Vùng chụp tự khớp với cửa sổ bao gồm cả cửa sổ cài đặt. Ảnh được ghim thay đổi kích thước theo khung khi thu phóng bằng thanh công cụ hoặc trackpad, hay khi kéo một góc. Tùy chọn “Cho phép chỉnh sửa lại ảnh chụp đã lưu tạm” được bật mặc định. Chọn “Tiếp tục chỉnh sửa” trên thẻ ảnh chụp ở kệ. “Áp dụng chỉnh sửa” cập nhật đúng mục đó và giữ cửa sổ chỉnh sửa mở. Sau khi ghim ảnh, bắt đầu chụp màn hình lần nữa rồi đưa con trỏ lên ảnh đã ghim để vùng chọn tự khớp với cửa sổ ảnh. Che thông tin thông minh tìm văn bản nhạy cảm đã chọn ngay trên máy Mac này rồi che bằng làm mờ hoặc khảm. Có thể chỉnh cường độ; mức làm mờ mặc định là trung bình. Khảm thay vùng được che bằng các khối tổng hợp mờ đục thay vì lấy mẫu điểm ảnh gốc.', detail: 'Tô sáng và trích xuất · Nhận dạng, dịch và sao chép · Bo góc và .xlsx' },
voice: { title: 'Nhập giọng nói và làm sạch', description: 'Nhấn phím để bật/tắt hoặc giữ để nói với tính năng nhận dạng giọng nói của hệ thống, từ vựng chuyên ngành và từ tùy chỉnh. Có thể dùng Ollama, LM Studio hoặc mô hình từ xa để sửa bản chép lời mà vẫn giữ nguyên ý nghĩa và định dạng các mục được liệt kê rõ ràng. Cài đặt → Giám sát Hệ thống và Dọn dẹp có thể xóa âm thanh đã lưu quá 7, 15 hoặc 30 ngày mà vẫn giữ bản chép lời; dọn tự động mặc định tắt. Plugin chính thức tùy chọn “LipSense” (dev.zisla.lip-reading, mặc định tắt) hỗ trợ tải riêng mô hình đọc khẩu hình tiếng Anh và Quan thoại, đồng thời tự giải phóng mô hình khi không hoạt động. Đặt phím tắt và chế độ ghi âm trong Cài đặt → Nhập Giọng nói. Chỉ bật LipSense một lần trong Cài đặt → Plugin. Trang Nhập Giọng nói hiển thị trạng thái kết hợp và liên kết quản lý mô hình. Nhận dạng giọng nói hệ thống hỗ trợ tiếng Trung và tiếng Anh. LipSense có mô hình đọc khẩu hình cho cả hai ngôn ngữ. Mô hình tiếng Trung có dung lượng khoảng 1,1 GB và chỉ được cấp phép cho nghiên cứu phi thương mại. Khi tải mô hình đọc khẩu hình và bộ từ vựng, zisla ưu tiên ModelScope nếu vùng của máy Mac là Trung Quốc đại lục và Hugging Face ở các vùng khác. Nếu tải không thành công, zisla sẽ thử nguồn còn lại. Tải mô hình trong Cài đặt → Nhập Giọng nói. Quá trình tải vẫn tiếp tục khi bạn đóng phần cài đặt. Theo dõi tiến độ trên một thẻ riêng ở Trang chủ của Đảo động. Trong Cài đặt → Nhập bằng giọng nói, hãy chọn ngôn ngữ nhận dạng hoặc theo hệ thống. Tải riêng từng mô hình đọc khẩu hình. Khi đã cài mô hình phù hợp và cấp quyền máy ảnh, LipSense kết hợp âm thanh và đọc khẩu hình trong nhập liệu bằng giọng nói toàn cục, Glider và Luma / Orbit. Cài đặt nhập liệu bằng giọng nói cũng bổ sung chế độ mặc định và phím tắt tùy chọn cho kết hợp, chỉ giọng nói và chỉ đọc khẩu hình. Trọng số mô hình Quan thoại chỉ dành cho nghiên cứu phi thương mại.', detail: 'Hai chế độ ghi âm · Từ vựng và từ nóng · Làm sạch tùy chọn' },
      media: { title: 'Phương tiện và âm thanh nền hệ thống', description: 'Điều khiển nội dung đang phát từ đầu đảo hoặc chọn âm thanh nền macOS. Âm thanh có thể tự dừng khi khóa màn hình, bật trình bảo vệ hoặc màn hình ngủ. Chọn dạng sóng hoặc quầng sáng bìa; tiến trình phát cũng xuất hiện ở bố cục gọn và đảo nổi. Xem tất cả nghệ sĩ góp mặt và theo dõi lời bài hát theo nhịp nhạc. Ở trạng thái thu gọn, chế độ chi tiết tự động quay về chế độ gọn khi không có lời đồng bộ hoặc khi phát video. Khi siêu dữ liệu MediaRemote toàn cục bị thiếu hoặc trỏ sang ứng dụng khác, zisla truy vấn ứng dụng âm thanh đang hoạt động theo ID gói để hiển thị tiêu đề nội dung đang phát trước khi quay về tên ứng dụng.', detail: 'Điều khiển phát · Lời bài hát đồng bộ · Tự dừng âm thanh' },
      browserDownloads: { title: 'Tiến trình tải xuống trình duyệt', description: 'Phát hiện tải xuống từ Safari, Chrome, Edge, Firefox, Brave, Vivaldi, Opera và Arc, hiển thị nguồn và tiến trình trực tiếp ở trên. Tiến trình hiển thị tên tệp đích thực tế khi trình duyệt cung cấp. Thẻ tải xuống không xuất hiện chỉ vì có tệp .crdownload trong thư mục tạm của hệ thống. Tệp .part của công cụ dòng lệnh không tạo thẻ tải trình duyệt. Khi tệp tạm biến mất, thẻ ẩn sau khoảng 0,5 giây. Nếu việc chuyển tệp được xác nhận thành công sau đó, ứng dụng vẫn cung cấp Mở thư mục.', detail: '8 trình duyệt · Nhận dạng nguồn · Thông báo hoàn tất' },
      copyAssistant: { title: 'Thao tác nhanh và bước tiếp theo', description: "Khi bật, văn bản, liên kết, tệp hoặc ảnh đã sao chép được xem trước trong thanh riêng, kèm đề xuất mở, hiện trong Finder, tìm kiếm, dịch, tính toán hoặc lưu chỉ sau khi bạn xác nhận. Mở thư mục chứa tệp qua Thao tác nhanh sau khi tải bằng trình duyệt hoặc nhận qua AirDrop. Hỗ trợ thư mục tải mặc định và tự chọn của Chrome, với công tắc riêng so với hiển thị tiến trình tải. Địa chỉ IP có thao tác tra cứu và mở liên kết riêng. Chuyển đổi nhận biết đơn vị tiền tệ nhỏ; danh mục gồm Emoji 18.0. Văn bản và ảnh được lưu dùng thư mục Thao tác nhanh riêng trong Cài đặt → Vị trí lưu. Khi ứng dụng không mở được, Thao tác nhanh kiểm tra tính toàn vẹn, chữ ký và chính sách bảo mật của macOS, rồi gỡ thuộc tính cách ly và mở ứng dụng sau khi vượt qua kiểm tra. Đổi thứ tự thao tác cho từng loại nhận dạng tại Cài đặt → Thao tác nhanh. Số tiền hỗ trợ ký hiệu theo khu vực và mã tiền tệ có tiền tố. Nhận diện lệnh hỗ trợ here-document. Chọn Tìm kiếm Yuanbao hoặc công cụ khác trong Cài đặt → Thao tác nhanh → Công cụ tìm kiếm. Tính năng cũng có thể đối khớp từ khóa đã sao chép với Ghi chú nhanh và lịch sử bảng nhớ tạm (trừ mục trùng hệt) theo Thứ tự ưu tiên khớp (Ưu tiên Ghi chú nhanh hoặc Ưu tiên bảng nhớ tạm) tại Cài đặt → Thao tác nhanh, rồi sao chép mục khớp để bạn tự dán. Tùy chọn “Thông báo khi macOS không mở được ứng dụng” được bật theo mặc định và cần quyền Trợ năng. Thao tác chủ động chạy lệnh shell đã sao chép trong Terminal hoặc iTerm, hoặc chạy ẩn ở nền.", detail: 'Nhận dạng cục bộ · Khớp Ghi chú & bảng nhớ tạm · Command+N mặc định' },
      aiManagement: { title: 'Quản lý CLI và Skills AI', description: "Phát hiện, cài đặt, cập nhật và gỡ CLI AI trong Cài đặt, đồng thời xem và quản lý Skills cục bộ để ít phải chuyển giữa các terminal. Chọn tự động cập nhật cho các CLI đã cài có hỗ trợ kiểm tra phiên bản và đồng bộ Skills bằng liên kết tượng trưng hoặc bản sao tệp.", detail: 'Phát hiện và cài đặt · Cập nhật và gỡ · Skills cục bộ' },
      pet: { title: 'Thú cưng trong đảo', description: 'Thú cưng luôn hiện trong lưới 6 cột, với thú cưng đã nhập ở đầu và cuộn dọc bên trong vùng cao 300 điểm. Nhập thú cưng từ phía trên vùng này và xóa thú cưng đã nhập ngay trên thẻ của chúng. Chọn từ danh mục động vật và nhân vật mở rộng, hoặc nhập ảnh, ảnh động hay video được hỗ trợ rồi đặt tên. Xem trước thú cưng rồi giữ cố định một con, hoặc cho zisla chọn ngẫu nhiên từ danh sách của bạn vào nửa đêm theo giờ địa phương hay theo khoảng thời gian tùy chỉnh. Đặt thú cưng ở hai bên đảo và xóa thú cưng đã nhập trong Cài đặt. Hoạt ảnh tối đa 30 giây, tệp tối đa 100 MB. Khi bạn mở rộng đảo trên một màn hình, thú cưng trên các màn hình khác vẫn ở nguyên vị trí. Xem trước khung hình đầu tiên trước khi nhập thú cưng. Thẻ được chọn dùng cùng bề mặt Liquid Glass trung tính như cài đặt giao diện. Thanh cuộn bên trong luôn hiển thị, còn mép trên và dưới dùng cùng hiệu ứng mờ dần và co giãn như trang cài đặt. Khi xoay vòng ngẫu nhiên, Khoảng thời gian đổi nằm ngay dưới Chế độ thú cưng, tiếp theo là lựa chọn phía. Khi xoay vòng ngẫu nhiên, Chọn Tất cả đổi thành Bỏ chọn Tất cả sau khi chọn mọi thú cưng. Xóa hết lựa chọn sẽ ẩn thú cưng cho đến khi bạn chọn lại.', detail: 'Xem trước và luân phiên ngẫu nhiên · Nhập ảnh và video · Xóa thú cưng tùy chỉnh' },
      lockScreen: { title: 'Thông tin màn hình khóa', description: "Tùy chọn hiển thị ngày, trạng thái và nội dung đang phát trên màn hình khóa macOS.", detail: "Tùy chọn bật · Không chiếm tiêu điểm" },
      agentChat: {
        title: "Luma · Trò chuyện tác nhân",
        description: "Phần bổ trợ chính thức, mặc định tắt. Bật trong Cài đặt → Phần bổ trợ, rồi mở từ trang Luma trên Đảo động hoặc Bảng lệnh. Công cụ tự động bật với dòng thời gian mở rộng xem đầu vào và kết quả; khi tác vụ cần điều khiển máy tính, `operate_mac` tự gọi Glider nếu đã bật và cấu hình, theo quyền của cuộc trò chuyện, cùng tùy chỉnh theo từng cuộc trò chuyện cho mức suy luận (hoặc tắt), kích thước ngữ cảnh và 3 chế độ quyền (Hỏi mỗi lần / Tự động duyệt / Toàn quyền truy cập). Nhấp chuột phải để đổi tên, nhóm theo đường dẫn thư mục Finder hoặc lưu trữ; khôi phục hoặc xóa tại “Cuộc trò chuyện đã lưu trữ”. Chạy hoàn toàn bằng Swift HTTP tự xây dựng, hỗ trợ mô hình cục bộ, 4 giao thức từ xa (Tương thích OpenAI, OpenAI Responses, Tương thích Anthropic, Tương thích Gemini) với trình chỉnh sửa kiểu Magpie (tự dò giao thức, mô hình thử, kiểm tra từng mô hình, danh sách nhiều mô hình, biểu tượng tùy chỉnh/tải về, hiện/ẩn khóa API, tự nhận cửa sổ ngữ cảnh) và cổng cục bộ CC Switch (15721) hoặc magpie (3425) không sao chép thông tin xác thực. Tính năng Tự động hóa (tác vụ theo lịch) mở từ thanh bên Luma: hỗ trợ lịch một lần, theo khoảng cách (mỗi N phút), hằng ngày và hằng tuần với mô hình, chế độ quyền và công tắc bật/tắt riêng cho từng tác vụ, “Chạy ngay” và lịch sử chuỗi trò chuyện riêng (lưu trong `Luma/sessions.sqlite`). Chọn văn bản tin nhắn để bình luận hoặc trả lời, tạo nhánh từ một lượt trò chuyện, rồi dán hoặc đính kèm hình ảnh và tệp. Phím tắt tạo cuộc trò chuyện mới (mặc định ⌃⇧N) mở rộng Đảo động và mở cuộc trò chuyện mới trong Luma. Chọn mô hình bên dưới ô nhập. Dùng dấu + bên trái để đính kèm tệp, “Ảnh chụp ứng dụng” và “Chọn ảnh chụp” (bộ chọn bắt dính kiểu Glider), và micrô cạnh nút Gửi để đọc chính tả (⌘D). Phím tắt Ảnh chụp ứng dụng mặc định: nhấn ba lần U cho Luma và nhấn ba lần R cho Orbit. Ghi lại trong cài đặt Luma hoặc Orbit (một phím thường đơn nhấn ba lần, một phím bổ trợ đơn nhấn đúp, còn tổ hợp phím kích hoạt ngay khi nhấn; phím tắt một phím cần quyền Giám sát đầu vào và các phím đã nhấn vẫn được nhập vào ứng dụng phía trước). Ảnh chụp cần quyền Ghi màn hình và văn bản Trợ năng (AX) cần quyền Trợ năng. Ô nhập mở rộng từ 1 đến 5 dòng, sau đó bạn có thể cuộn bên trong ô. Hỗ trợ dòng thời gian suy nghĩ và thực thi trực tiếp theo phong cách nanobot (truyền phát suy luận, thanh dọc, thời lượng từng bước và thẻ chi tiết suy nghĩ cùng đầu vào/đầu ra công cụ lưu trong SQLite).",
        detail: "Cuộc trò chuyện và mục lưu trữ được lưu trên máy Mac này.",
      },
      orbit: {
        title: "Orbit · Trợ lý màn hình (tên tạm)",
        description: "Tiện ích chính thức, tắt theo mặc định. Bật trong Cài đặt → Tiện ích rồi mở Orbit trên Dynamic Island để tạo bot từ mẫu chính thức (official.json ngoại tuyến) hoặc bên thứ ba (third-party.json). Mỗi bot giữ một cuộc trò chuyện dài hạn, «Bộ nhớ dài hạn» có thể chỉnh sửa (và cập nhật qua `update_memory`) cùng ảnh đại diện sẵn có hoặc ảnh/GIF tùy chỉnh (chuyển động khi làm việc, có nhóm thanh bên (không có lưu trữ; có trang cài đặt Orbit riêng cho phím tắt Ảnh chụp ứng dụng, tạo/quản lý/giao việc giữa các bot, kỹ năng dùng chung, nhân bản/ẩn, @ và ⌘K), tôn trọng Giảm chuyển động), kèm trò chuyện giọng nói, ghi chú cuộc họp, tệp đính kèm, “Ảnh chụp ứng dụng” / “Chọn ảnh chụp” (bộ chọn bắt dính kiểu Glider; mặc định: nhấn ba lần U cho Luma và R cho Orbit; tùy chỉnh trong cài đặt Luma hoặc Orbit, trong đó phím thường đơn nhấn ba lần và phím bổ trợ đơn nhấn đúp cần quyền Giám sát đầu vào trong khi các phím đã nhấn vẫn được nhập vào ứng dụng phía trước, còn tổ hợp phím kích hoạt khi nhấn; áp dụng quyền Ghi màn hình và Trợ năng) và tác vụ định kỳ. Lưu cục bộ bằng SQLite tại Orbit/bots.sqlite tách biệt với Luma. Hỗ trợ mức suy luận, cửa sổ ngữ cảnh và 3 chế độ quyền, tự động gọi `operate_mac` qua Glider khi đã bật và cấu hình hoặc Computer Use tích hợp khi Glider tắt. Bộ nhớ nay dùng kiến trúc 3 lớp (Bộ nhớ Bot, Bộ nhớ chung và Nhật ký hàng ngày) với `manage_memory`, tự động ghi nhớ, chống trùng lặp, lưu nhật ký 30 ngày, hiển thị trích dẫn kèm nút Quên nhanh và Chế độ riêng tư.",
        detail: "Quản lý bot, bộ nhớ dài hạn, ảnh đại diện GIF, giọng nói và tác vụ định kỳ trên Dynamic Island.",
      },
      localPlugins: {
        title: "Danh mục phần bổ trợ",
        description: "Tìm liên kết phần bổ trợ chính thức và bên thứ ba theo tên, ID hoặc URL trên trang Cài đặt → Phần bổ trợ. Nhập thư mục hoặc tệp ZIP. Chọn Dùng thử để xem thông báo trong tệp kê khai hoặc Xóa để bỏ mục đã đăng ký trên máy. Ngay trên trang này, bạn có thể bật phần bổ trợ chính thức Glider (tên tạm, tắt mặc định) để hướng dẫn hoặc điều khiển Mac bằng giọng nói hoặc văn bản với mô hình hỗ trợ hình ảnh. Mô hình chỉ nhận hình ảnh của cửa sổ đích. Thao tác nhạy cảm sẽ tạm dừng chờ xác nhận. Theo mặc định, nhấn ⌃⇧A để nhập bằng giọng nói, ⌃⇧B để nhập văn bản và ⌃⇧C để chọn mục tiêu. Ô nhập liệu nằm ngay bên dưới Đảo động và được căn giữa. Ô nhập liệu dự đoán thao tác tiếp theo từ ngữ cảnh và lịch sử cục bộ; nhấn Tab để điền. Trên máy Mac dùng chip Apple chạy macOS 27 trở lên, hãy tải Qwen3-VL 2B trong Cài đặt → Glider. Trang chủ của Đảo động hiển thị một thẻ tiến độ riêng cho mỗi lượt tải. Glider mở ứng dụng bạn chỉ định và kiểm tra hình ảnh cùng các điều khiển trợ năng của cửa sổ đích trước mỗi bước. Xem trạng thái Glider trong Thông tin AI → Chạy nhiệm vụ. Esc chỉ đóng Glider và dừng tác vụ khi bảng Glider đang có tiêu điểm bàn phím. Các phần bổ trợ đã bật có trang cài đặt sẽ hiển thị trong nhóm Phần bổ trợ bên dưới Khác. Trong “Phê duyệt thao tác”, chọn “Phê duyệt thông minh” (mặc định) hoặc “Thao tác trực tiếp”. “Hiển thị con trỏ thao tác” (`showCursor`) được bật mặc định để đánh dấu mục tiêu. Dấu này không xuất hiện trong ảnh chụp màn hình và biến mất khi dừng tác vụ, nhấn Esc hoặc bật chế độ nhập liệu bảo mật. Trong các ứng dụng hỗ trợ thao tác trong nền, Glider chỉ gửi thao tác nhập đến đúng mục tiêu đã xác minh mà không di chuyển con trỏ chuột. Glider dừng nếu không xác minh được mục tiêu. Trong cài đặt Glider, bấm “Nhập kỹ năng” rồi chọn một tệp (`.md`/`.markdown`/`.txt`) hoặc thư mục. Bạn có thể bật, tắt hoặc xóa riêng từng kỹ năng. Trong phần đầu YAML tùy chọn, hãy liệt kê tên ứng dụng hoặc Bundle ID trong trường `apps`. Để trống để áp dụng cho mọi ứng dụng. Kỹ năng chỉ cung cấp gợi ý. Các quy tắc về bảo mật, quyền riêng tư và xác nhận vẫn có hiệu lực. Lệnh giọng nói chờ một khoảng ngừng ngắn để hoàn tất chuyển văn bản trước khi gửi, và tiếp tục lắng nghe lệnh tiếp theo sau khi hoàn thành cho đến khi bạn dừng hoặc đóng Glider. Chọn mục tiêu và nhập “click here 10 times” hoặc “keep clicking here”. Trong lúc Glider nhấp, bạn có thể ra lệnh mới hoặc dùng “pause”, “resume” hay “stop”. Nếu bắt đầu bằng giọng nói, Glider vẫn lắng nghe khi nhấp. Nhấp vào micrô để ngừng nghe. Các phần bổ trợ bên thứ ba trỏ đến kho mã GitHub, Gitee, GitLab, Codeberg, Bitbucket hoặc GitCode sẽ hiển thị nút Star cạnh các nút thao tác để mở liên kết kho mã. Trong cài đặt Glider, thêm các gói .app vào “Ứng dụng bị chặn” để ngăn Glider chụp màn hình, mở hoặc điều khiển chúng (so khớp Bundle ID không phân biệt hoa thường).",
        detail: "Mã nguồn · Giấy phép · Nhập từ máy",
      },
      recommendedTools: {
        title: 'Ứng dụng đề xuất',
        description:
          'Khám phá OpenScreen để ghi và biên tập video, DockDoor để xem trước cửa sổ và đổi ứng dụng, Zshell làm không gian làm việc terminal gốc cho macOS, CC Switch để cấu hình công cụ lập trình AI và chuyển proxy, cùng Magpie để tổng hợp tài khoản AI và định tuyến cục bộ. Đây là ứng dụng bên thứ ba được cài riêng.',
        detail: 'Khám phá công cụ máy tính · Ứng dụng bên thứ ba · Cài đặt riêng',
      },
      commandPalette: {
        title: 'Bảng lệnh',
        description:
          "Tìm mô-đun trên đảo, công tắc, cài đặt và công cụ bằng bàn phím để mở ngay mục tương ứng hoặc đổi trạng thái công tắc. Hỗ trợ tìm kiếm bằng mọi ngôn ngữ được hỗ trợ cũng như pinyin tiếng Trung đầy đủ và chữ cái đầu. Bật Phím tắt của Apple trong Khác để chạy các phím tắt có sẵn trên máy Mac, hoặc gửi lời nhắc tới hồ sơ đăng nhập AI CLI đã nhập và xem phản hồi ngay trong bảng lệnh. Bảng lệnh được bật theo mặc định. Quản lý công tắc tại Cài đặt → Tính năng → Cửa sổ. Cấu hình phím tắt và Phím tắt của Apple tại Cài đặt → Thông tin → Khác, trang cuối trong nhóm Thông tin. Các lựa chọn và phím tắt đã lưu được giữ nguyên. mở mặc định bằng ⇧⌘S hoặc phím tắt toàn hệ thống tùy chỉnh. Bảng lệnh dùng kiểu kính mờ hoặc Liquid Glass theo cài đặt của đảo, với phần trên màu đen và phần dưới trong mờ.",
        detail: 'Tìm đa ngôn ngữ và pinyin · Phím tắt Apple và AI CLI · Mặc định ⇧⌘S',
      },
    },
  },
  ai: {
    eyebrow: "CÔNG VIỆC AI",
    title: "Theo dõi tác vụ AI, <span>mức dùng và hạn mức.</span>",
    lede: "Xem tác vụ theo ứng dụng, mức dùng mô hình theo ngày và hạn mức còn lại của tài khoản.",
    summaryMono: "TÁC VỤ / MỨC DÙNG / HẠN MỨC",
    summaryLede: "Tác vụ AI, mức dùng và hạn mức ở cùng một nơi.",
    toolsHeading: 'Công cụ AI được hỗ trợ',
    toolsLede: "Phát hiện tác vụ từ CLI, ứng dụng máy tính và IDE được hỗ trợ.",
    toolsAriaLabel: 'Công cụ AI được hỗ trợ',
    boundariesHeading: "Quyền riêng tư",
    privacyPoints: [
      "Trạng thái tác vụ và mức dùng được lưu trên Mac",
      "Không đọc nội dung câu lệnh hay trả lời",
      "Không tải cuộc trò chuyện lên",
    ],
    bridgeHeading: 'Kết nối tác vụ của bạn',
    bridgeLede: "Dùng zislactl để hiển thị tập lệnh và tác vụ dựng trong thanh trạng thái.",
    zislactlTaskTitle: 'Build và phát hành',
    copyZislactlAriaLabel: 'Sao chép lệnh zislactl',
  },
  flow: {
    eyebrow: 'NHỊP TƯƠNG TÁC',
    title: 'Di chuyển lên, <span>xem rồi bỏ qua.</span>',
    lede: 'Không bao giờ chiếm tiêu điểm và tự thu lại sau khi bạn xem xong.',
    ariaLabel: 'Nhịp tương tác trên cùng',
    summaryMono: 'THANH TRẠNG THÁI / 3 BƯỚC',
    summaryLede: 'Mở rộng khi cần và thu lại khi bạn đọc xong.',
    summaryNote: 'Được kích hoạt theo vị trí con trỏ, không chiếm chỗ khi trống và không lấy tiêu điểm.',
    steps: {
      trigger: { phase: 'Kích hoạt', title: 'Di chuyển con trỏ đến giữa phía trên', desc: "Dùng được trên màn hình có notch và màn hình ngoài." },
      review: { phase: 'Xem', title: 'Liếc nhanh trạng thái hiện tại', desc: 'Phương tiện, tệp, AI, lịch và công cụ hệ thống ở cùng một nơi.' },
      dismiss: { phase: 'Đóng', title: 'Quay lại công việc', desc: 'Đưa con trỏ ra ngoài và thanh sẽ thu lại; mở rộng không kích hoạt ứng dụng hay lấy tiêu điểm.' },
    },
  },
  help: {
    "title": "Bắt đầu dùng zisla",
    "lede": "Chọn việc cần làm rồi xem lối vào, các bước, quyền và nơi lưu. Các tính năng này dựa trên mã nguồn hiện tại, bao gồm cả phần chưa phát hành. Hãy xem ghi chú của phiên bản đã cài để biết tính năng nào khả dụng.",
    "labels": {
      "entry": "Lối vào",
      "shortcuts": "Phím tắt",
      "permissions": "Quyền",
      "output": "Kết quả và lưu trữ"
    },
    "guides": {
      "command-palette": {
        "title": "Bảng lệnh",
        "summary": "Tìm mô-đun trên đảo, công tắc, cài đặt và công cụ bằng bàn phím.",
        "entry": "Bảng lệnh được bật theo mặc định. Quản lý công tắc tại Cài đặt → Tính năng → Cửa sổ. Cấu hình phím tắt và Phím tắt của Apple tại Cài đặt → Thông tin → Khác, trang cuối trong nhóm Thông tin. Các lựa chọn và phím tắt đã lưu được giữ nguyên.",
        "steps": [
          "Mở bảng lệnh và nhập tên hoặc một phần tên. Chọn kết quả để mở mục tương ứng hoặc đổi trạng thái công tắc. Tìm kiếm bằng bất kỳ ngôn ngữ nào được hỗ trợ hoặc dùng pinyin tiếng Trung như baochiliangping, bao chi liang ping hay chữ cái đầu bclp. Nhấp vào × để xóa nội dung tìm kiếm và hiện lại danh sách đầy đủ. Nút × vẫn hiển thị khi ô tìm kiếm trống. Sau khi xóa, tiêu điểm vẫn ở ô tìm kiếm.",
          "Bảng lệnh dùng kiểu kính mờ hoặc Liquid Glass theo cài đặt của đảo, với phần trên màu đen và phần dưới trong mờ. Để chụp bảng lệnh đang mở, nhấn phím tắt chụp màn hình của Zisla và kéo để chọn vùng chứa bảng lệnh.",
          "Tại Cài đặt → Thông tin → Khác, bật Phím tắt của Apple để hiện các phím tắt có sẵn trên máy Mac này. Chọn một mục để chạy.",
          "Chọn hồ sơ đăng nhập AI CLI đã nhập, nhập lời nhắc rồi chọn Chạy. CLI phải sẵn sàng và tính năng theo dõi tiến độ và mức sử dụng AI phải được bật."
        ],
        "shortcuts": "Phím tắt mặc định là ⇧⌘S. Bạn có thể ghi phím tắt toàn hệ thống khác, chẳng hạn ⌘K. Nhấn lại phím tắt này hoặc nhấn Esc để đóng Bảng lệnh. Dùng ↑ và ↓ để di chuyển và Return để chọn.",
        "permissions": "Phím tắt Apple và AI CLI đã cấu hình áp dụng quyền và yêu cầu đăng nhập riêng.",
        "output": "macOS chạy phím tắt đã chọn. Phản hồi của CLI xuất hiện trong bảng lệnh."
      },
      "clipboard": {
        "title": "Dùng lại nội dung đã sao chép",
        "summary": "Tìm trong lịch sử hoặc chọn hành động sau khi sao chép.",
        "entry": "Đảo → Bảng nhớ tạm; Cài đặt → Thao tác nhanh.",
        "steps": [
          "Bật lịch sử hoặc thao tác nhanh rồi sao chép văn bản hay liên kết mẫu.",
          "Mở bảng nhớ tạm, lọc hoặc tìm kiếm rồi nhấp đúp vào nội dung của mục để sao chép. Khi tải thêm lịch sử, thanh cuộn nằm trên danh sách mà không chừa cột trống. Khi chuyển trang, danh sách trở về đầu. Khi xóa một mục, mục đó mờ dần; khi bật Giảm chuyển động, mục đó biến mất ngay.",
          "Sao chép ảnh mẫu có chữ rõ, chờ nhận dạng cục bộ trong nền rồi tìm một từ trong ảnh để tìm lại ảnh gốc.",
          "Nhấp chuột phải vào ảnh để nhận dạng hoặc sao chép chữ; có thể hủy khi đang nhận dạng. Nhận dạng trong nền không tự sao chép chữ.",
          "Dán vào ứng dụng đích; với nội dung mới sao chép, chọn bước tiếp theo trong cửa sổ nhanh.",
          "Chọn công cụ tìm kiếm trong Cài đặt → Thao tác nhanh → Công cụ tìm kiếm. Nếu vùng của macOS là Trung Quốc đại lục, công cụ mặc định là Tìm kiếm Yuanbao. Các vùng khác dùng Google. Bản cập nhật giữ nguyên lựa chọn đã lưu.",
          "Trong Cài đặt → Thao tác nhanh, bật «Khớp Ghi chú nhanh và bảng nhớ tạm» và chọn «Thứ tự ưu tiên khớp» (Ưu tiên Ghi chú nhanh hoặc Ưu tiên bảng nhớ tạm). Sao chép từ khóa sẽ hiện mục khớp đầu tiên (trừ văn bản trùng hệt); xác nhận để sao chép nội dung vào bảng nhớ tạm và tự dán.",
          "Sau khi sao chép lệnh shell, chọn “Chạy ở tiền cảnh” để chạy trong Terminal hoặc iTerm, hoặc “Chạy trong nền” để chạy ẩn. Chỉ sao chép sẽ không thực thi lệnh. Chạy ở tiền cảnh có thể yêu cầu quyền Tự động hóa."
        ],
        "shortcuts": "Command+1…9 rồi Command+0 theo thứ tự hành động. Cấu hình mới có thêm Command+N cho hành động đầu; Command+Delete đóng cửa sổ. Giữ nguyên phím đã lưu hoặc xóa.",
        "permissions": "Lịch sử và nhận dạng chạy cục bộ. Phím bổ trợ/chuột cần Giám sát đầu vào; cử chỉ sao chép tùy chọn cần Trợ năng. Dịch dùng dịch vụ đã chọn.",
        "output": "Lịch sử trong dữ liệu ứng dụng cục bộ. Lưu văn bản/ảnh theo Cài đặt → Nơi lưu → Thao tác nhanh; mặc định mới ~/Downloads/quick."
      },
      "clipboard-paste-queue": {
        "title": "Dán theo thứ tự",
        "summary": "Thu thập văn bản, ảnh và tệp, kể cả nội dung sao chép lặp lại, rồi dán từng mục theo thứ tự đã sao chép. Tính năng này mặc định tắt. Khi dừng thu thập và sau mỗi lần dán, Đảo động hiển thị bản xem trước của mục tiếp theo và số mục còn lại.",
        "entry": "Bật Dán theo thứ tự trong Cài đặt → Tính năng → Đa phương tiện và tệp. Tùy chỉnh phím tắt trong Cài đặt → Thông tin → Khác.",
        "steps": [
          "Nhấn phím tắt “Bắt đầu hoặc dừng thu thập” một lần hoặc chọn “Bắt đầu thu thập” từ biểu tượng zisla trên thanh menu.",
          "Sao chép các mục theo thứ tự mong muốn rồi nhấn lại cùng phím tắt hoặc hoàn tất thu thập từ thanh menu. Đảo động báo khi bắt đầu, khi mỗi mục được thêm vào hàng đợi và khi dừng thu thập.",
          "Đặt tiêu điểm vào đích hỗ trợ dán và chọn “Dán mục tiếp theo” trên thanh menu hoặc nhấn phím tắt một lần cho mỗi mục. Dùng thanh menu hoặc phím tắt “Xóa hàng đợi” để xóa các mục còn lại."
        ],
        "shortcuts": "Phím tắt mặc định là ⌃⇧⌘D cho “Bắt đầu hoặc dừng thu thập”, ⌃⇧⌘P cho “Dán mục tiếp theo” và ⌃⇧⌘R cho “Xóa hàng đợi”. Mỗi phím tắt cần Control, Shift, Command cùng một phím chữ chưa dùng và có thể xóa bất cứ lúc nào. Phím tắt không hợp lệ, bị xung đột hoặc không thể bật sẽ tự động bị xóa và báo lỗi trên Đảo động. Command+V vẫn là phím tắt dán của hệ thống.",
        "permissions": "Cần quyền Trợ năng của macOS để dán. Command+V dán vào ô nhập hiện tại, bao gồm ô mật khẩu và trình soạn thảo tùy chỉnh. Khi thu thập, tính năng bỏ qua ứng dụng nguồn bị loại trừ trong Thao tác nhanh và các bản sao được đánh dấu riêng tư hoặc tạm thời.",
        "output": "Thao tác nhanh cho nội dung đã sao chép tạm dừng trong lúc thu thập và hoạt động trở lại ở lần sao chép đầu tiên sau khi thu thập xong. Hàng đợi nằm trong bộ nhớ và bị xóa khi tắt tính năng. Nếu đích hoặc bảng nhớ tạm thay đổi trước khi gửi yêu cầu, hoặc không gửi được, mục vẫn ở đó để thử lại. Bản sao mới hơn được giữ lại. Không thể khôi phục bản sao bị ghi đè giữa hai lần kiểm tra bảng nhớ tạm."
      },
      "capture": {
        "title": "Chụp và chỉnh sửa màn hình",
        "summary": "Chỉnh sửa ảnh chụp hoặc bản ghi rồi xuất kết quả.",
        "entry": "Thanh menu → Chụp/Ghi màn hình; Cài đặt → Ghi màn hình → Studio.",
        "steps": [
          "Chụp vùng hoặc cửa sổ; sửa, sao chép, lưu hoặc cất lên kệ. Mũi tên mặc định dùng kiểu “Thuôn dần”. Bộ chọn kiểu hiển thị “Thuôn dần” bên trái và “Đường thẳng” bên phải. Kết quả nhận dạng văn bản có khoảng cách bên dưới biểu tượng và ở hai bên, đồng thời tự xuống dòng khi dòng quá dài. Hộp thoại có giới hạn chiều cao; kết quả dài có thể cuộn lên xuống bên trong. Sao chép giữ nguyên toàn bộ văn bản. Biểu tượng kết quả có các góc bo tròn. Mép cuộn trong kết quả nhận dạng văn bản và phần cài đặt mờ dần; khi cuộn đến đầu hoặc cuối, dòng đầu hoặc dòng cuối sẽ hiển thị rõ nét. Danh sách thư, danh sách ghi chú và trình sửa ghi chú trong Đảo Động cũng dùng hiệu ứng mép cuộn mềm tương tự. Văn bản làm mờ cũng nhạt dần vào nền một cách mượt mà, không có đường phân cách rõ hoặc mép cắt đột ngột. Vùng chuyển tiếp trong trình sửa ghi chú được mở rộng và cũng áp dụng cho phần trên của mỗi trang Đảo Động cùng cả hai ngăn cài đặt. Cửa sổ kết quả nhận dạng văn bản mở ở giữa vùng khả dụng của màn hình hiện tại. Tính năng chụp khớp cửa sổ cũng bao gồm cửa sổ Cài đặt của zisla.",
          "Tùy chọn “Cho phép chỉnh sửa lại ảnh chụp đã lưu tạm” được bật mặc định. Chọn “Tiếp tục chỉnh sửa” trên thẻ ảnh chụp ở kệ. “Áp dụng chỉnh sửa” cập nhật đúng mục đó và giữ cửa sổ chỉnh sửa mở. Khi bật tùy chọn, ảnh gốc và chú thích được lưu trên máy Mac này. Xóa ảnh chụp đã lưu tạm cũng xóa cả ảnh gốc lẫn chú thích. Thao tác sao chép và xuất sử dụng PNG đã chỉnh sửa. Khi tắt tùy chọn, ảnh mới chỉ lưu ở dạng PNG. Ảnh gốc đã lưu vẫn được giữ lại. Dùng “Chọn màu” để lấy mẫu màu và sao chép mã HEX. Đảo động hiện thông báo “Đã sao chép vào clipboard” sau khi sao chép ảnh hoặc màu.",
          "Chọn màn hình, cửa sổ hoặc vùng và chỉ bật nguồn âm thanh/camera cần thiết. Bật “Ghi Đảo động Zisla” trong cài đặt ghi hình hoặc thanh quay để đưa Đảo động vào bản ghi toàn màn hình hoặc vùng chọn.",
          "Mở máy nhắc chữ trên thanh ghi rồi nhập hoặc dán kịch bản. Kéo tay nắm phía trên để di chuyển hoặc kéo cạnh để đổi kích thước. Di con trỏ lên bảng để chỉnh tốc độ, cỡ chữ, giãn dòng, độ đục của chữ và nền, căn giữa hoặc lật chữ theo chiều ngang. Mặc định bảng không được ghi lại. Để đưa bảng vào lần ghi màn hình hoặc vùng này, chọn “Ghi hình máy nhắc chữ” trước khi bắt đầu.",
          "Dừng ghi, sửa và xem trước trong studio rồi xuất định dạng đã chọn.",
          "Sau khi ghim ảnh, bắt đầu chụp màn hình lần nữa rồi đưa con trỏ lên ảnh đã ghim để vùng chọn tự khớp với cửa sổ ảnh.",
          "Trong trình sửa ảnh chụp màn hình hoặc hình ảnh, chọn Hình chữ nhật hoặc Bút tô sáng. Nhấn Control+C để bật hoặc tắt Chọn vùng thông minh. Di chuột để xem trước văn bản, liên kết hoặc vùng chữ nhật được nhận diện trên máy Mac này. Nhấp vào kết quả. Kéo từ dòng này sang dòng khác để vùng chọn bám theo chỗ xuống dòng. Khi không chọn một đoạn văn bản, bạn vẫn có thể tự kéo khung chữ nhật. Trong tùy chọn Hình chữ nhật, Bán kính góc nằm cùng hàng với màu và độ dày nét. Góc mặc định là góc vuông. Hình dạng được giữ khi xuất PNG và khi lưu để sửa tiếp. Sau khi chọn văn bản bằng Chọn vùng thông minh, kéo hai tay nắm ở đầu và cuối để điều chỉnh phạm vi; các tay nắm sẽ tự căn theo ranh giới văn bản. Hình chữ nhật và hình elip mặc định có viền đỏ và nền trong suốt. Chọn viền hoặc màu tô, sau đó dùng màu có sẵn, bảng màu hoặc ống hút màu. Bạn cũng có thể kéo tay nắm ngay trên hình chữ nhật đang chọn để chỉnh bán kính góc. Bạn có thể xoay hình elip bằng tay nắm xoay. Khi chọn mũi tên, thanh trượt độ dày hiển thị độ dày nét hiện tại và áp dụng thay đổi ngay.",
          "Mở Làm mờ trên thanh công cụ của trình sửa ảnh chụp màn hình, rồi chọn Che thông tin thông minh. Quá trình quét bắt đầu ngay khi chọn. Nếu không tìm thấy nội dung phù hợp, tùy chọn Che thông tin thông minh vẫn được chọn và ảnh chụp màn hình không thay đổi. Lọc kết quả trong Danh mục ở bên phải. Bạn có thể di chuyển hoặc xóa riêng từng vùng. Chọn email, số điện thoại, địa chỉ IP, địa chỉ web, thẻ thanh toán hoặc khóa truy cập. Chọn Làm mờ hoặc Khảm rồi chỉnh cường độ. Quét văn bản nhanh chỉ chạy trên máy Mac này khi bạn khởi động. Nhận diện văn bản có thể bỏ sót nội dung; hãy kiểm tra từng vùng trước khi chia sẻ. Sao chép và xuất dùng ảnh đã áp dụng hiệu ứng. Khi bật lưu ảnh để chỉnh sửa lại, ảnh gốc và chú thích vẫn nằm trên máy Mac này. Khảm thay vùng được che bằng các khối tổng hợp mờ đục thay vì lấy mẫu điểm ảnh gốc."
        ],
        "shortcuts": "Control+1 chụp; Control+2 chụp dài. Control+Shift+1/2/3 ghi màn hình/cửa sổ/vùng; Control+Shift+6 mở studio. Có thể đổi trong cài đặt. Khi chọn vùng chụp màn hình, trỏ vào một màu và nhấn C để sao chép giá trị HEX; bảng màu hiển thị phím tắt này. Sau khi sao chép, “Đã sao chép” tạm thay gợi ý, sau đó gợi ý xuất hiện trở lại. Trong dòng thời gian của studio, Delete/Forward Delete/Command+Delete xóa các clip đã chọn; Command+A chọn tất cả, Command+C sao chép, Command+X cắt, Command+V dán, Command+Z hoàn tác và Command+Shift+Z làm lại. Command+S lưu dự án. Khi ô văn bản có tiêu điểm, các phím tắt chỉnh sửa tác động lên văn bản. Giữ Command rồi nhấp để chuyển trạng thái chọn clip.",
        "permissions": "Cần quyền Ghi màn hình. Micro và camera cần quyền riêng, kể cả xem trước camera.",
        "output": "Mặc định mới: ~/Downloads/picture cho ảnh, ~/Downloads/video cho bản ghi/dự án. Đổi thư mục riêng biệt. Một số định dạng cần FFmpeg. Xuất MP4 vẫn hoàn tất khi âm thanh kết thúc trước video, giữ nguyên toàn bộ thời lượng đã chỉnh sửa và các khoảng im lặng."
      },
      "shelf": {
        "title": "Chuyển tiếp tệp qua kệ",
        "summary": "Chuẩn bị tệp cho ứng dụng khác mà không sao chép bản gốc.",
        "entry": "Đảo → Kệ; kéo vào vùng kích hoạt trên cùng.",
        "steps": [
          "Kéo tệp mẫu lên trên hoặc lắc khi kéo nếu đã bật cử chỉ.",
          "Mở kệ và chọn nhóm hoặc mục cần thiết.",
          "Kéo tới đích, hiện trong Finder hoặc chia sẻ; ảnh chụp cất trên kệ có thể lưu PNG.",
          "Chọn tệp hoặc thư mục và nén thành ZIP trong menu chuột phải; tệp ZIP trở lại kệ.",
          "Chọn ảnh trên kệ rồi đổi kích thước hoặc định dạng; chạy công cụ ảnh và kết quả thành công trở lại kệ.",
          "Chọn ảnh, video hoặc âm thanh và nhập vào thư viện studio ghi hình; dự án và dòng thời gian hiện tại được giữ nguyên.",
          "Chuyển qua mạng nội bộ được bật mặc định. Bạn có thể tắt trong Cài đặt → Thông tin → Khác → Kệ tạm. Trên kệ, bấm chuột phải vào tệp, thư mục hoặc ảnh chụp đã lưu, hoặc mở Tác vụ sau khi chọn nhiều mục. Chọn Chuyển qua mạng nội bộ, nhập thời hạn liên kết từ 1 đến 60 phút (mặc định 10 phút), rồi bấm Bắt đầu chia sẻ. Cửa sổ chia sẻ mở ở giữa màn hình có con trỏ và vẫn ở giữa khi kích thước nội dung thay đổi.",
          "Bấm Sao chép liên kết để chia sẻ địa chỉ. Trên iPhone, thiết bị Android hoặc PC Windows cùng mạng nội bộ đáng tin cậy, quét mã QR hoặc mở liên kết đã sao chép trong trình duyệt, rồi bấm Tải xuống. Thư mục hoặc nhiều mục được tải dưới dạng ZIP.",
          "Bạn có thể dùng lại liên kết đến khi hết hạn. Nếu một trong hai thiết bị ngắt kết nối mạng nội bộ, bạn sẽ không truy cập được liên kết. Trước khi hết hạn, liên kết có thể hoạt động lại nếu cả hai thiết bị kết nối lại cùng mạng và máy Mac giữ nguyên địa chỉ. Nhấp nút đóng trên thanh tiêu đề, nhấn Esc hoặc tắt tính năng để thu hồi liên kết. Tệp được gửi qua HTTP không mã hóa.",
          "Bấm “Xóa hết kệ tạm” trên thanh công cụ rồi xác nhận để xóa mọi mục. Tệp gốc vẫn còn trong Finder.",
          "Cấu hình thả tệp được bật mặc định. Thiết lập trong Cài đặt → Thông tin → Khác → Kệ tạm. Đặt tên và chọn sao chép vào thư mục, di chuyển vào thư mục, Thùng rác, ZIP, chuyển đổi ảnh, đổi kích thước ảnh, chuyển đổi âm thanh hoặc Chuyển qua mạng nội bộ. Chọn thư mục đích cho thao tác xuất tệp. Thả tệp vào cấu hình trên kệ hoặc cửa sổ mở khi lắc con trỏ, hoặc chọn tệp trên kệ rồi bấm cấu hình. Di chuyển và Thùng rác chỉ nhận tệp gốc. Thao tác chuyển vào Thùng rác yêu cầu xác nhận. Tham chiếu trên kệ sẽ được xóa sau khi di chuyển thành công. Ảnh được thu nhỏ theo tỷ lệ tới cạnh dài nhất đã chọn, ảnh nhỏ giữ nguyên kích thước và kết quả được lưu dưới dạng PNG. Âm thanh được chuyển sang định dạng đã chọn, mặc định là M4A. Chuyển qua mạng nội bộ mở cửa sổ chia sẻ. Bấm Bắt đầu chia sẻ để tạo liên kết. Tệp có sẵn ở đích được giữ nguyên và tên tệp mới được đánh số. Chuyển đổi và đổi kích thước ảnh cần libvips trong mục thành phần phụ thuộc. Chuyển đổi âm thanh cần FFmpeg và ffprobe."
        ],
        "shortcuts": "Kéo bằng con trỏ. Bật lắc để thả riêng trong cài đặt; không cần phím tắt cố định.",
        "permissions": "Bộ chọn tệp và dấu trang an toàn cho quyền truy cập tệp đã chọn. Chụp cần quyền Ghi màn hình.",
        "output": "Tham chiếu trên kệ và ảnh chụp đã lưu tạm được lưu cục bộ. Kết quả cấu hình dùng thư mục đích đã chọn. Di chuyển thay đổi vị trí tệp gốc, còn Thùng rác chuyển tệp gốc vào Thùng rác. Tệp ZIP từ menu ngữ cảnh và kết quả thành công của Công cụ ảnh trở lại kệ. Phương tiện đã nhập được thêm vào thư viện dự án ghi hình."
      },
      "weather": {
        "title": "Xem thông tin thời tiết đầy đủ nhất",
        "summary": "Kiểm tra thời tiết vị trí hiện tại hoặc địa điểm đã lưu và bổ sung dữ liệu còn thiếu.",
        "entry": "Đảo → Lịch trình; Cài đặt → Thời tiết.",
        "steps": [
          "Bật Thời tiết trong Cài đặt → Tính năng; tìm và lưu các địa điểm khác trong cài đặt thời tiết.",
          "Mở Lịch trình hoặc làm mới thời tiết. Khi thiếu thông tin, các nguồn khác bổ sung dựa trên kết quả đầy đủ nhất.",
          "Nếu nguồn bổ sung không khả dụng, giữ thông tin hiện có và ẩn chỉ số chưa lấy được.",
          "Kiểm tra nguồn đóng góp qua các liên kết dưới danh sách thời tiết; cảnh báo chính thức được lấy riêng."
        ],
        "shortcuts": "Dùng nút làm mới trong Lịch trình; không có phím tắt toàn hệ thống cố định.",
        "permissions": "Vị trí hiện tại cần quyền định vị; địa điểm thêm thủ công không cần. Thời tiết và cảnh báo dùng mạng.",
        "output": "Thời tiết được giữ trong bộ nhớ, địa điểm đã lưu được giữ cục bộ. Dữ liệu chưa đầy đủ vẫn hiển thị khi không thể bổ sung; dự báo cũ hơn một giờ bị ẩn."
      },
      "meeting": {
        "title": "Tham gia cuộc họp và giữ ghi chú",
        "summary": "Gắn cuộc họp trong lịch với ghi chú ngữ cảnh.",
        "entry": "Đảo → Lịch; bật lịch và ghi chú ngữ cảnh trong Cài đặt.",
        "steps": [
          "Tạo hoặc mở sự kiện có liên kết họp hỗ trợ và thời gian bắt đầu/kết thúc hợp lệ.",
          "Nhấn Tham gia; đếm ngược xuất hiện trước 10 phút.",
          "Tạo, lưu hoặc liên kết ghi chú từ sự kiện rồi mở lại qua lịch hoặc kệ."
        ],
        "shortcuts": "Tham gia và ghi chú dùng nút. Ở vị trí khác, giữ phím đã cấu hình và lắc; mặc định Command.",
        "permissions": "Cần quyền lịch. Ghi chú cửa sổ có thể cần Trợ năng; ảnh đính kèm cần Ghi màn hình.",
        "output": "Ghi chú họp ở dữ liệu kệ cục bộ. Ghi chú nhanh là chức năng riêng dùng Apple Notes."
      },
      "ai": {
        "title": "Kết nối AI và xem hạn mức",
        "summary": "Theo dõi tác vụ, mức dùng đã ghi và hạn mức tài khoản.",
        "entry": "Cài đặt → AI; đảo → Theo dõi AI.",
        "steps": [
          "Cài đặt → AI → Giám sát hoạt động và mức dùng chỉ hiển thị tác nhân đã phát hiện và đọc đường dẫn cục bộ có sẵn của chúng. Công tắc nhà cung cấp điều khiển việc thu thập hoạt động và token; hạn mức tài khoản được đặt riêng. Tắt giám sát AI sẽ dừng tác vụ nền của chức năng này.",
          "Bạn vẫn có thể bật tắt hạn mức khi thiếu thông tin xác thực. Trạng thái nhà cung cấp cho biết có cần đăng nhập hoặc dùng tài khoản liên kết để tính phí không. Cài ứng dụng hoặc CLI trước khi bật theo dõi. Lưu Cookie trang web trước khi bật hạn mức tương ứng. Theo dõi và hiển thị Gemini cùng Claude/GPT trong Antigravity vẫn tách biệt. Với Gemini App, lưu Cookie từ gemini.google.com/usage của bất kỳ tài khoản Google nào muốn theo dõi; Gemini CLI độc lập. Delta và Zed dùng chung ngân sách cho các mô hình do Zed lưu trữ. Trong mục “Zed / Delta”, hãy lưu Cookie từ dashboard.zed.dev cho tài khoản bạn dùng trong Delta. Cookie mới thay thế Cookie cũ và xác định tài khoản được theo dõi cho cả Zed và Delta. Khi tắt giám sát hạn mức, phần Cài đặt vẫn hiển thị trạng thái đăng nhập đã phát hiện. GPT và Codex dùng proxy trong Cài đặt → Mạng khi proxy được bật. Cursor hiển thị thành Grok Build và giữ nguyên cài đặt hiện có. Cài đặt hoặc cập nhật Antigravity CLI (agy) riêng với Gemini CLI. Xem hạn mức của agy trong mục Antigravity. Copilot CLI và Qoder có thể dùng phiên đăng nhập trên máy. Nhấp vào biểu tượng chìa khóa để cấp quyền truy cập cho tài khoản hoặc khu vực đã chọn. Antigravity.app được ưu tiên hơn Gemini.app khi cả hai cùng chạy và chỉ quay về Gemini.app hoặc CLI agy khi Antigravity.app không khả dụng. Hạn mức tháng bên thứ ba của Google AI Ultra đã đăng nhập hiển thị riêng là OpenCode · Gemini, Pi · Gemini, Hermes Agent · Gemini, omp · Gemini, OpenClaw · Gemini và fx · Gemini (biểu tượng chìa khóa để cấp quyền Keychain cho fx); Amp · Gemini chưa có endpoint cục bộ được xác minh. Các cuộc trò chuyện Antigravity đang chạy (conversation_summaries.db, gộp tác nhân con đang hoạt động về phiên gốc) và phiên OpenCode v2 (session_v2) được theo dõi trực tiếp từ cơ sở dữ liệu SQLite cục bộ chỉ đọc.",
          "Xem thời điểm lấy mẫu/đặt lại và cảnh báo; mở lịch sử hoặc xuất .xlsx. Bạn có thể chọn riêng “Quốc tế” và “Trung Quốc” trên cùng một hàng của Qoder. Tiêu đề, ô nhập và các nút thao tác cho thông tin đăng nhập của từng trang web nằm trên một hàng. Khi cuộn, các hàng đã mở rộng thu nhỏ một chút ở cạnh trên và phóng to một chút ở cạnh dưới. Bật “Giảm chuyển động” để tắt hiệu ứng này.",
          "Mục theo dõi AI hiển thị các bot Rakazo Desktop đang chạy. Zisla nhập lịch sử token đã lưu từ bản cài đặt gốc trên máy vào Pi kể cả khi đóng ứng dụng. Grok Build nhập các lượt hoàn tất từ ~/.grok/sessions. Ngày và mô hình gốc được giữ nguyên, không tính trùng khi quét lại.",
          "Thẻ trạng thái gửi qua zislactl hiển thị trực tiếp trên Trang chủ của đảo, kèm thao tác nhanh tùy chọn. Dùng card-update để cập nhật thẻ có cùng ID, card-list để liệt kê thẻ còn hiệu lực và card-remove để xóa thẻ. Thẻ hiển thị đến khi hết hạn hoặc bị xóa.",
          "Trong Cài đặt → AI → CLI và Skills, bật tự động cập nhật cho các CLI đã cài có hỗ trợ kiểm tra phiên bản khi cần. Trong Skills, chọn đích đồng bộ và “Liên kết tượng trưng” hoặc “Sao chép tệp”; dùng “Đồng bộ Skills Ngay” để cập nhật các bản sao. Cấu hình mới tắt tự động cập nhật CLI và các đích đồng bộ. Các công tắc cho đích đồng bộ và Skills đã tìm thấy nằm ở cuối mỗi hàng.",
          "Đích đồng bộ Skills bao gồm thư mục người dùng mặc định của mọi Agent được quản lý và mặc định đều tắt. GLM Coding dùng chung Claude Code (~/.claude/skills). Grok dùng ~/.grok/skills; OpenCode dùng ~/.config/opencode/skills; Pi dùng ~/.pi/agent/skills.",
          "“Cảnh báo hạn mức thấp” là thông báo tạm thời và tự động đóng. Để hạn mức luôn hiển thị, hãy bật “Thông tin hạn mức luôn hiển thị” trong Cài đặt → AI. Tùy chọn này có trên đảo ở vị trí tùy chỉnh, cũng như Chế độ phần khuyết hoặc Vị trí camera khi bật “Đảo nổi khi thu gọn”. Chế độ hiển thị liên tục vẫn bật khi tác vụ AI kết thúc.",
          "Tùy chọn “Phê duyệt và trả lời nhanh AI trong đảo” (Cài đặt → AI) tắt theo mặc định. Khi bật, dòng tác vụ AI đang chờ (`blocked`) hiển thị nút Cho phép, Từ chối và trả lời nhanh để xếp phản hồi có cấu trúc cục bộ cho hook `zislactl` mà không đọc prompt hay nội dung trả lời. Dùng response-poll với --consume để đọc quyết định, response-wait --id <id> --timeout <1-3600> trong hook và response-clear để dọn các mục cũ."
        ],
        "shortcuts": "Dùng bảng theo dõi hoặc Cài đặt, không cần phím toàn cục cố định. zislactl nhận tham số theo tài liệu.",
        "permissions": "Phát hiện cục bộ đọc trạng thái có cấu trúc. Hạn mức truy vấn nhà cung cấp; sửa bằng AI tùy chọn dùng mô hình hoặc CLI đã chọn.",
        "output": "Tác vụ/mức dùng: ~/Library/Application Support/zisla/ai-state.sqlite. Hạn mức lấy từ nhà cung cấp, không ước tính bằng token; dữ liệu thiếu vẫn không khả dụng."
      },
      "orbit": {
        "title": "Orbit · Trợ lý màn hình (tên tạm)",
        "summary": "Tạo bot với hội thoại dài hạn, bộ nhớ bền vững, ảnh đại diện ảnh/GIF, giọng nói, tệp đính kèm, lịch chạy và điều khiển Mac tự động.",
        "entry": "Bật Orbit trong Cài đặt → Phần bổ trợ (mặc định tắt), rồi mở trang Orbit trên Đảo động hoặc qua Bảng lệnh.",
        "steps": [
          "Mở trình chỉnh sửa bot. Tệp official.json đi kèm cung cấp mẫu chính thức ngoại tuyến để xem trước nguồn, ảnh đại diện và chỉ dẫn trước khi lưu.",
          "Thêm đường dẫn tương đối hoặc liên kết HTTPS trực tiếp tới tệp .md trong ~/Library/Application Support/zisla/Orbit/bots/third-party.json rồi bấm Làm mới trong trình chỉnh sửa. Tệp .md từ xa chỉ tải khi được chọn và không theo chuyển hướng.",
          "Tùy chỉnh tên, chỉ dẫn, Bộ nhớ dài hạn và ảnh đại diện sẵn có hoặc ảnh/GIF tùy chỉnh. Ảnh đại diện chuyển động khi làm việc, ngủ khi lưu trữ và tôn trọng Giảm chuyển động; bộ nhớ được gửi kèm mỗi tin nhắn và có thể cập nhật qua `update_memory`.",
          "Điền “Tác vụ theo lịch” và thời gian, chọn “Hằng ngày” để lặp hằng ngày và giữ Zisla chạy. Lưu trữ sẽ tạm dừng lịch.",
          "Dùng nút + để “Thêm tệp đính kèm” (ảnh, PDF hoặc văn bản UTF-8), “Ảnh chụp ứng dụng” (ảnh cửa sổ trước và văn bản Trợ năng), “Chọn ảnh chụp” (bộ chọn bắt dính kiểu Glider), mở “Trò chuyện bằng giọng nói” (tự gửi sau khi ngừng nói) hoặc “Ghi chú cuộc họp” (bản chép lời giữ ở bản nháp).",
          "Chọn mô hình bên dưới ô nhập. Dùng dấu + bên trái để đính kèm tệp, “Ảnh chụp ứng dụng” và “Chọn ảnh chụp” (bộ chọn bắt dính kiểu Glider), và micrô cạnh nút Gửi để đọc chính tả (⌘D). Phím tắt Ảnh chụp ứng dụng mặc định: nhấn ba lần U cho Luma và nhấn ba lần R cho Orbit. Ghi lại trong cài đặt Luma hoặc Orbit (một phím thường đơn nhấn ba lần, một phím bổ trợ đơn nhấn đúp, còn tổ hợp phím kích hoạt ngay khi nhấn; phím tắt một phím cần quyền Giám sát đầu vào và các phím đã nhấn vẫn được nhập vào ứng dụng phía trước). Ảnh chụp cần quyền Ghi màn hình và văn bản Trợ năng (AX) cần quyền Trợ năng. Ô nhập mở rộng từ 1 đến 5 dòng, sau đó bạn có thể cuộn bên trong ô.",
          "Khi cần điều khiển máy Mac, bot tự động gọi `operate_mac` theo chế độ quyền của mình: dùng Glider nếu đã bật và cấu hình, hoặc dùng Computer Use tích hợp bằng mô hình của bot khi Glider tắt.",
          "Mô hình và điều khiển: Luma và Orbit chạy hoàn toàn bằng Swift HTTP tự xây dựng, hỗ trợ mô hình cục bộ cùng 4 giao thức từ xa (Tương thích OpenAI, OpenAI Responses, Tương thích Anthropic, Tương thích Gemini). Trình chỉnh sửa kiểu Magpie hỗ trợ dò giao thức, mô hình thử, kiểm tra từng mô hình, danh sách nhiều mô hình, biểu tượng tùy chỉnh/tải về, hiện/ẩn khóa API và nhận diện cửa sổ ngữ cảnh; mỗi cuộc trò chuyện chỉnh được mức suy luận (hoặc tắt), ngữ cảnh và 3 chế độ quyền. Trong “Cổng cục bộ”, chọn CC Switch (cổng 15721) hoặc magpie (cổng 3425), làm mới danh sách hoặc nhập tên mô hình; Zisla không sao chép thông tin xác thực."
        ],
        "shortcuts": "⌘D bật/tắt Nhập bằng giọng nói; ⌘N Bot mới; ⌘Return gửi; Esc dừng tạo.",
        "permissions": "Giọng nói cần quyền micrô và nhận dạng giọng nói. “Ảnh chụp ứng dụng”, “Chọn ảnh chụp”, Glider và Computer Use tích hợp (`operate_mac`) cần quyền Ghi màn hình và Trợ năng; các phím tắt ảnh chụp ứng dụng dùng một phím đơn còn cần quyền Giám sát đầu vào. Tin nhắn, bộ nhớ và tệp đính kèm được gửi tới mô hình đã chọn.",
        "output": "Bot, lịch sử trò chuyện, ảnh đại diện và bộ nhớ được lưu cục bộ bằng SQLite tại ~/Library/Application Support/zisla/Orbit/bots.sqlite, tách biệt với Luma/sessions.sqlite. Mẫu tùy chỉnh nằm tại ~/Library/Application Support/zisla/Orbit/bots/third-party.json. Orbit không có lưu trữ; Cài đặt → Orbit cấu hình phím tắt Ảnh chụp ứng dụng và xóa nhóm sẽ đưa bot về Chưa phân nhóm."
      },
      "media-tools": {
        "title": "Xử lý ảnh, âm thanh và PDF",
        "summary": "Dùng công cụ cục bộ độc lập với tệp mẫu.",
        "entry": "Cài đặt → Công cụ ảnh / Âm thanh / PDF.",
        "steps": [
          "Thêm ảnh, chọn thao tác và tùy chọn, chạy rồi xuất kết quả hoặc ZIP.",
          "Chọn ảnh trên kệ rồi đổi kích thước hoặc định dạng; chạy công cụ ảnh và kết quả thành công trở lại kệ.",
          "Cài FFmpeg và ffprobe trong thành phần, thêm âm thanh, chọn cắt hay trộn rồi chọn tệp hoặc thư mục xuất. Khi cuộn danh sách thao tác, nhãn và biểu tượng thu nhỏ ở gần đầu danh sách và phóng to ở gần cuối.",
          "Thêm PDF theo thứ tự, chạy và lưu. Chuyển Office cần LibreOffice hoặc OpenOffice cục bộ."
        ],
        "shortcuts": "Nút công cụ; không có phím toàn cục cố định.",
        "permissions": "Bộ chọn cho quyền truy cập tệp và thư mục đã chọn. Xử lý cục bộ; cài thành phần sẽ tải xuống.",
        "output": "Mặc định mới: ảnh ~/Downloads/picture, PDF ~/Downloads/pdf, cài riêng. Âm thanh dùng hộp thoại xuất."
      },
      "daily-briefing": {
        "title": "Tạo tổng kết hằng ngày",
        "summary": "Xem trước thống kê rồi xuất PNG.",
        "entry": "Cài đặt → Tổng kết hằng ngày.",
        "steps": [
          "Chọn mẫu và thống kê.",
          "Mở xem trước, kiểm tra dữ liệu có sẵn và chọn thư mục xuất.",
          "Xuất hôm nay hoặc bật xuất hằng ngày và giờ chạy."
        ],
        "shortcuts": "Nút Xem trước và Xuất; không có phím cố định.",
        "permissions": "Bật các thống kê liên quan. Lịch sử Thời gian sử dụng có thể cần Toàn quyền truy cập ổ đĩa; hạn mức truy vấn nhà cung cấp.",
        "output": "PNG trong thư mục tổng kết; mặc định mới ~/Downloads/daily. Dữ liệu thiếu không là số 0 đo được."
      },
      "desktop": {
        "title": "Xem cửa sổ và ghi chú ngữ cảnh",
        "summary": "Chuyển cửa sổ rồi để ghi chú tại vị trí đó.",
        "entry": "Cài đặt → Xem trước cửa sổ / Ghi chú ngữ cảnh; Dock, Command+Tab và kệ.",
        "steps": [
          "Bật xem trước và quyền, trỏ vào app Dock hoặc dùng Command+Tab rồi nhấn thẻ.",
          "Tại trang, cửa sổ hoặc màn hình mẫu, giữ phím cấu hình và lắc; viết rồi lưu.",
          "Quay lại vị trí hoặc mở từ kệ; có thể thêm nhắc định kỳ hoặc ảnh cửa sổ."
        ],
        "shortcuts": "Command+Tab chuyển app. Ghi chú mặc định giữ Command, có thể thay đổi.",
        "permissions": "Xem trước cần Trợ năng và Ghi màn hình. Nhận cửa sổ dùng Trợ năng; ảnh đính kèm Ghi màn hình.",
        "output": "Ghi chú và ảnh trong dữ liệu kệ cục bộ dưới ~/Library/Application Support/zisla."
      },
      "timed-idle-sleep": {
        "title": "Hẹn giờ giữ Mac và màn hình bật",
        "summary": "Giữ màn hình sáng và ngăn máy Mac ngủ khi không hoạt động hoặc khi đóng nắp trong thời gian bạn chọn.",
        "entry": "Cài đặt → Tính năng → Công cụ và theo dõi",
        "steps": [
          "Bật “Hộp công cụ” để dùng “Hẹn giờ giữ Mac và màn hình bật”; không có công tắc riêng.",
          "Mở Hộp công cụ và bấm “Hẹn giờ giữ Mac và màn hình bật”. Đặt thời lượng rồi bấm “Bắt đầu”. Thời lượng mặc định là 30 phút.",
          "Xem thời gian còn lại trong Hộp công cụ. Sau khi tắt “Giữ Sáng”, bộ hẹn giờ vẫn giữ màn hình sáng và ngăn máy Mac ngủ khi không hoạt động hoặc khi đóng nắp. Bấm × để kết thúc sớm hoặc chờ hết giờ."
        ],
        "shortcuts": "Nhấn Return trong một ô thời lượng để bắt đầu.",
        "permissions": "Cấp quyền quản trị viên nếu được hỏi. Màn hình tích hợp có thể tắt khi đóng nắp.",
        "output": "Bộ hẹn giờ khôi phục cài đặt chế độ ngủ mà nó đã thay đổi khi hết giờ, khi bạn hủy, khi tắt tính năng hoặc khi thoát zisla nếu “Giữ Sáng” đang tắt. Các yêu cầu nguồn điện khác vẫn có hiệu lực khi ứng dụng đang chạy. “Giữ Sáng” có thể khiến cài đặt chế độ ngủ của hệ thống vẫn tắt sau khi thoát."
      },
      "desktop-pins": {
        "title": "Ghim trên màn hình nền",
        "summary": "Giữ các mục từ kệ tạm, lịch sử clipboard, ghi chú nhanh và lịch trên màn hình nền.",
        "entry": "Cài đặt → Tính năng → Cửa sổ → Ghim trên màn hình nền",
        "steps": [
          "Bấm chuột phải vào một mục trong “Kệ tạm”, “Lịch sử clipboard”, “Ghi chú nhanh” hoặc “Sự kiện Lịch”, rồi chọn “Ghim lên màn hình nền”.",
          "Kéo thẻ từ phần đầu. Kéo tay nắm ở góc dưới bên phải hoặc cạnh thẻ để đổi kích thước. Hình ảnh giữ nguyên tỷ lệ gốc. Kéo bản xem trước của tệp đã ghim sang Finder hoặc ứng dụng khác. Chọn văn bản trong thẻ rồi nhấn Command+C để sao chép. Bấm vào một thẻ để làm nổi bật thẻ đó. Bấm vào chỗ trống trên màn hình nền để làm nổi bật mọi thẻ. Khi độ trong suốt được bật, các thẻ dùng Liquid Glass trên macOS 26 trở lên và kính mờ trên các phiên bản cũ hơn khi bạn quay lại cửa sổ ứng dụng. Bản xem trước rút gọn hiển thị phần đầu và cuối văn bản. Bấm vào thẻ rồi cuộn bên trong thẻ để đọc toàn bộ văn bản dài. Chọn “Chỉnh sửa” để sửa toàn bộ nội dung.",
          "Chọn “Luôn ở trên cùng” để giữ thẻ trước các cửa sổ ứng dụng. Chọn “Bỏ ghim lên đầu” để đưa thẻ về màn hình nền. Chọn “Đóng” để gỡ thẻ. Tắt “Ghim trên màn hình nền” để ẩn tất cả thẻ. Bật lại để hiện các thẻ đã lưu."
        ],
        "shortcuts": "Khi sửa văn bản trên thẻ, nhấn Command+S hoặc Command+Return để lưu hoặc Esc để hủy. Nhấn Command+C để sao chép và Command+V để dán. Nhấn Command+Z để hoàn tác và Command+Shift+Z để làm lại. Nhấn Command+W để đóng thẻ.",
        "permissions": "Dùng quyền hiện có của Ghi chú, Lịch và Lời nhắc.",
        "output": "Khi lưu thay đổi trên thẻ clipboard, thẻ được cập nhật và một mục mới được thêm vào lịch sử. Thay đổi với văn bản trên kệ tạm, ghi chú nhanh và lịch được lưu vào mục gốc. Hình ảnh, video và tệp khác chỉ đọc."
      },
      "playback": {
        "title": "Chọn phát và trộn âm lượng app",
        "summary": "Chọn đầu ra và điều chỉnh app đang phát.",
        "entry": "Vùng media → Thiết bị đầu ra; Cài đặt → Nguồn media; đảo → Bộ trộn.",
        "steps": [
          "Phát âm thanh mẫu và chọn đầu ra có sẵn.",
          "Chọn nguồn tự động hoặc trình phát ưu tiên, đặt khoảng tua (5, 10, 15, 30, 60 giây hoặc tắt; mặc định 15 giây) rồi thử các nút phát và tua.",
          "Trên macOS 14.4+, mở bộ trộn, cho phép Ghi âm thanh hệ thống rồi chỉnh hoặc tắt tiếng một app."
        ],
        "shortcuts": "Nút và thanh trượt; không có phím cố định.",
        "permissions": "Bộ trộn cần macOS 14.4+ và Ghi âm thanh hệ thống. Thiết bị tùy kết nối; Bluetooth có thể cần quyền.",
        "output": "Đầu ra là lựa chọn hệ thống. Âm lượng app được nhớ cục bộ; không xuất tệp."
      },
      "system-av": {
        "title": "Điều khiển âm thanh và video hệ thống",
        "summary": "Chỉnh âm lượng đầu ra và độ sáng bằng hai nút điều khiển cạnh nhau trong bộ trộn trên đảo, hoặc tắt tiếng micrô mặc định. Thông báo sử dụng camera và micrô xuất hiện trên đảo khi thu gọn. Khi ứng dụng khác dùng micrô lúc micrô đang tắt tiếng, đảo sẽ hiển thị trạng thái tắt tiếng trong chốc lát. Mỗi ứng dụng hiển thị biểu tượng, tên, thanh âm lượng và nút tắt tiếng trên một hàng. Màn hình ngoài đặt âm lượng bên trái và độ sáng bên phải trên cùng hàng.",
        "entry": "Cài đặt → Cài đặt âm thanh và video hệ thống",
        "steps": [
          "Các công tắc được bật mặc định. Dùng «Cài đặt → Tính năng → Bộ trộn âm lượng ứng dụng» để bật hoặc tắt toàn bộ tính năng. Quản lý riêng từng điều khiển trên trang này, kể cả âm lượng ứng dụng.",
          "Bật DDC/CI trong menu của màn hình ngoài. Bộ trộn chỉ hiển thị điều khiển độ sáng và âm lượng loa mà màn hình và kết nối hỗ trợ.",
          "Trong «Kiểu hiển thị», chọn «Thu gọn» hoặc «Mở rộng nhỏ» cho chỉ báo âm lượng và độ sáng. Đèn nền bàn phím và Caps Lock có công tắc riêng. macOS xử lý phím nếu đảo không thể hiện chỉ báo. Khi điều chỉnh đèn nền bàn phím, đảo hiển thị độ sáng. Bàn phím phải hỗ trợ đọc mức đèn nền. Khi chuyển Caps Lock, đảo hiển thị trạng thái bật hoặc tắt. Chỉ báo âm lượng và độ sáng tuân theo mức ưu tiên «Gợi ý tạm thời». Chúng tạm thay thế nội dung thu gọn có mức ưu tiên thấp hơn trên màn hình đích và khôi phục nội dung đó khi kết thúc. Hỗ trợ cả Chế độ phần khuyết và Chế độ Dynamic Island."
        ],
        "shortcuts": "Nhấn Control–Option–Command–X để bật hoặc tắt tiếng micrô. Bạn có thể ghi phím tắt mới trong cùng mục. Các phím tắt đã lưu được giữ nguyên.",
        "permissions": "Để thay HUD âm lượng và độ sáng, cần quyền Giám sát đầu vào và Trợ năng. Chỉ báo bàn phím dùng quyền Giám sát đầu vào. Bộ trộn theo ứng dụng dùng quyền Ghi âm thanh hệ thống. Xem trạng thái quyền và mở Cài đặt hệ thống từ Cài đặt → Quyền.",
        "output": "Thông báo chỉ đọc trạng thái hoạt động. Micrô đỏ có gạch chéo xác nhận đầu vào mặc định đã tắt tiếng. Khi mở bộ trộn và bật điều khiển tắt tiếng micrô, quyền micrô đã cấp cho phép hiển thị thang âm lượng ngang sáng theo độ lớn giọng nói, với các vạch chưa đạt vẫn màu xám. Thu âm dừng khi đóng trang, tắt điều khiển, tắt tiếng micrô, khóa màn hình hoặc thu hồi quyền. Âm thanh không được lưu. Thang âm lượng lấp đầy chiều rộng còn trống của hàng bằng các vạch mảnh. Dùng biểu tượng micrô để bật hoặc tắt tiếng. Thông báo sử dụng micrô chỉ hiển thị biểu tượng màu trắng bên trái và “Đang sử dụng” bên phải, không có nút đóng. Trạng thái hoạt động bị gián đoạn trong chốc lát sẽ không làm thông báo xuất hiện lại. Khi đảo đang mở rộng, xác nhận tắt hoặc bật tiếng micrô xuất hiện bên trong đảo. Chỉ báo micrô hiển thị trạng thái đầu vào: tắt khi bị tắt tiếng và bật khi được bật tiếng trở lại."
      }
    },
    "workflowsTitle": "Minh họa quy trình ngắn",
    "workflows": {
      "copy-next": {
        "title": "Tìm, sao chép và dùng lại",
        "steps": [
          "Tìm từ mẫu “brew” trong lịch sử.",
          "Sao chép mục khớp.",
          "Dán vào ứng dụng đích. Đoạn phim minh họa tìm và sao chép; nội dung mới có thao tác nhanh riêng."
        ]
      },
      "drop-output": {
        "title": "Thả tệp và chuẩn bị đầu ra",
        "steps": [
          "Kéo ảnh mẫu từ Finder lên kệ phía trên.",
          "Mở kệ và chọn ảnh.",
          "Kéo tới đích hoặc lưu ảnh chụp thành PNG. Đoạn phim minh họa đưa tệp lên kệ."
        ]
      },
      "meeting-note": {
        "title": "Từ cuộc họp đến ghi chú",
        "steps": [
          "Mở cuộc họp có liên kết tham gia.",
          "Chọn ghi chú họp mới hoặc liên kết ghi chú sẵn có.",
          "Lưu rồi mở qua sự kiện hoặc kệ. Đoạn phim minh họa tạo và liên kết."
        ]
      }
    },
    "excerptLabel": "Phát đoạn phim",
    "guideLinkLabel": "Đọc hướng dẫn",
    "videoNotice": "Các đoạn từ video giới thiệu hiện có dùng dữ liệu minh họa. Chữ trong video là tiếng Anh; các bước ở đây theo ngôn ngữ bạn chọn. Video đầy đủ 2:40 và ghi công âm nhạc ở dưới.",
    "preferencesTitle": "Tùy chọn hữu ích",
    "preferences": [
      "Trong Cài đặt → Thông báo và chăm sóc, bật «Hiện đảo khi không có hoạt động» để hiện đảo với vật liệu thu gọn đã chọn ở chế độ phần khuyết hoặc vị trí camera khi không có hoạt động. Tắt tùy chọn để ẩn đảo ở trạng thái này. Đảo ở vị trí tùy chỉnh vẫn hiển thị. Khi các màn hình dùng chế độ khác nhau, mục cài đặt sẽ nêu tên màn hình được áp dụng.",
      "Trong Cài đặt → Thú cưng, bạn có thể xem trước thú cưng có sẵn và thú cưng đã nhập. “Thú cưng cố định” luôn hiển thị con bạn chọn. Theo mặc định, “Luân phiên ngẫu nhiên” chọn từ tất cả thú cưng vào nửa đêm theo giờ địa phương. Mở “Danh sách chọn ngẫu nhiên” để thu hẹp danh sách. Chọn “Tùy chỉnh” trong “Khoảng thời gian đổi” để đặt từ 1 giây đến 99:59:59. Giá trị ban đầu là 1 giờ. Xem trước khung hình đầu tiên trước khi nhập thú cưng. Thú cưng luôn hiện trong lưới 6 cột, với thú cưng đã nhập ở đầu và cuộn dọc bên trong vùng cao 300 điểm. Nhập thú cưng từ phía trên vùng này và xóa thú cưng đã nhập ngay trên thẻ của chúng. Thẻ được chọn dùng cùng bề mặt Liquid Glass trung tính như cài đặt giao diện. Thanh cuộn bên trong luôn hiển thị, còn mép trên và dưới dùng cùng hiệu ứng mờ dần và co giãn như trang cài đặt. Khi xoay vòng ngẫu nhiên, Khoảng thời gian đổi nằm ngay dưới Chế độ thú cưng, tiếp theo là lựa chọn phía. Khi xoay vòng ngẫu nhiên, Chọn Tất cả đổi thành Bỏ chọn Tất cả sau khi chọn mọi thú cưng. Xóa hết lựa chọn sẽ ẩn thú cưng cho đến khi bạn chọn lại.",
      "Bật lắc khi kéo để hiện kệ. Ghi chú ngữ cảnh dùng phím giữ riêng.",
      "Chọn thiết bị âm thanh đầu ra ở vùng media và nguồn tự động hoặc trình phát ưu tiên trong Cài đặt. Tùy chọn này không gán thiết bị riêng cho từng ứng dụng.",
      "Âm phím và thống kê gõ bật độc lập, dùng Giám sát đầu vào. Bộ trộn ứng dụng cần macOS 14.4+ và quyền Ghi âm thanh hệ thống.",
      "Tổng kết hằng ngày có 8 mẫu, xem trước và xuất PNG thủ công hoặc mỗi ngày vào thư mục riêng.",
      "Trong Cài đặt → Thông tin hệ thống, bật “Riêng biệt”, “Gộp” (hai hàng) hoặc cả hai. “Biểu tượng trạng thái gộp” gộp pin, Wi-Fi và một chỉ số trực tiếp; nhấp để mở giám sát hệ thống. Đảo ở vị trí tùy chỉnh cũng có thể hiển thị các biểu tượng này.",
      "Trong Cài đặt → Mạng, bật proxy http, https, socks5 hoặc socks5h cho lệnh và kiểm tra cập nhật CLI AI, quản lý thành phần phụ thuộc và công cụ đề xuất, cùng tải nội dung đa phương tiện. Trạng thái kết nối kiểm tra máy chủ và cổng proxy. Khi bật, proxy này cũng dùng cho truy vấn hạn mức GPT và Codex.",
      "Khi mở Cài đặt, một thanh cuộn mảnh xuất hiện nếu nội dung thanh bên vượt quá vùng hiển thị. Thanh cuộn sẽ ẩn khi toàn bộ nội dung vừa với vùng này. Chọn Thoát ở cuối thanh bên Cài đặt. Số liệu gõ phím và hoạt động bản tin hằng ngày đang chờ sẽ được lưu trước khi đóng. Nếu lưu thất bại, ứng dụng vẫn mở để bạn thử lại.",
      "Giám sát hoạt động AI giải phóng bộ nhớ tạm sau mỗi lượt chạy bộ phát hiện, kể cả khi thất bại. Tắt hoạt ảnh nắp sẽ dừng thăm dò cảm biến; phát hiện phương tiện và bộ trộn ứng dụng dùng chung giám sát phát. Pin phụ kiện, danh mục ứng dụng và lịch được làm mới mỗi 180 giây theo thời điểm so le. Lời nhắc theo khoảng đã chọn, mặc định 45 phút, và phản hồi sự kiện đánh thức cùng khóa màn hình.",
      "Dọn dẹp bỏ qua mục đã xác nhận không còn và thử lại một lần thao tác chuyển vào Thùng rác bị ngắt sau kiểm tra an toàn. Lỗi truy cập vẫn được hiển thị.",
      "Dọn dẹp loại trừ mục được bảo vệ khỏi xóa, tệp liên lạc như socket và thư mục không thể truy cập của tài khoản khác. Quyền truy cập toàn bộ ổ đĩa không gỡ các hạn chế này. Không làm rỗng đệ quy thư mục được bảo vệ; lỗi truy cập thực tế vẫn hiển thị.",
      "Nếu quá trình dọn dẹp gặp lỗi truy cập, ứng dụng kiểm tra trạng thái Quyền truy cập toàn bộ ổ đĩa hiện tại trước khi hiển thị trợ lý cấp quyền. Quyền đã cấp sẽ không bị yêu cầu lại; lỗi tệp vẫn xuất hiện trong kết quả dọn dẹp.",
      "Trước khi thoát, ứng dụng lưu số liệu gõ phím và hoạt động bản tin hằng ngày mà không chờ thao tác dừng phần cứng bộ trộn bị kẹt. Tắt bộ trộn khi zisla vẫn mở vẫn khôi phục phát âm thanh trước khi kết thúc thao tác.",
      "Nhấp đúp vào nội dung của một mục trong lịch sử bảng nhớ tạm để sao chép; dấu kiểm hiện nhanh trên dòng đó. Bàn di chuột Force Touch cũng có thể tạo phản hồi xúc giác nhẹ. Thêm hoặc bỏ yêu thích sẽ hiện xác nhận ngắn ở phía trên, kể cả khi mục yêu thích cuối cùng biến mất. Ghi chú nhanh dùng hiệu ứng chọn kính di chuyển giống thanh bên Cài đặt. Nút thao tác phẳng hiện nền và thu nhỏ khi nhấn; phần trăm âm lượng không tắt tiếng trong bộ trộn dùng chữ có độ tương phản cao hơn. Bộ lọc bảng nhớ tạm nằm giữa thanh tiêu đề. Trong chế độ Liquid Glass, thao tác kéo có hiệu ứng khúc xạ màu giống Cài đặt. Trang hiện ngay khi đảo mở rộng, còn chuyển mô-đun vẫn giữ hiệu ứng trượt và mờ dần. Trên bảng pin, dải màu chuyển động nhẹ nhàng theo hướng truyền điện. Khi bật Giảm chuyển động, dòng đứng yên nhưng số liệu vẫn cập nhật và nút giữ nền nhấn mà không đổi kích thước. Nếu tra tên địa điểm thất bại sau khi lấy vị trí, thời tiết giữ tọa độ; hủy vẫn dừng yêu cầu."
    ]
  },
  download: {
    eyebrow: 'SẴN SÀNG KHI BẠN SẴN SÀNG',
    title: 'Tải zisla',
    copy: 'Dành cho Mac Apple Silicon. Phiên bản, kiến trúc khác và checksum có trên trang phát hành. Sau khi cài đặt, Sparkle xác minh chữ ký trước rồi tải, cài và khởi động lại thủ công hoặc tự động theo cài đặt; bản cập nhật giữ nguyên các quyền đã cấp. Cài đặt → Phản hồi và Cập nhật tập hợp phản hồi, liên kết GitHub và Gitee, chính sách cập nhật, thông tin phiên bản và thao tác cập nhật. Dòng thời gian ghi chú trên trang này hiển thị 3 phiên bản mỗi trang, với nội dung theo ngôn ngữ đã chọn trong cả 17 ngôn ngữ. Khi cập nhật xong, ứng dụng chỉ hiện thông báo ngắn; mở trang này để đọc ghi chú, cửa sổ ghi chú không còn tự mở khi khởi động. Bấm × để hủy tải xuống. Khi bản cập nhật đã sẵn sàng, chọn “Khởi động lại để hoàn tất cập nhật”. Chọn “Kiểm tra Cập nhật” trong điều khiển gọn trên trang này, rồi chọn “Tải bản cập nhật” nếu tìm thấy phiên bản mới; việc kiểm tra, tiến trình tải và khởi động lại đều ở trang này, không mở cửa sổ cập nhật riêng.',
    primaryCta: 'Tải xuống',
    primaryCtaAriaLabel: 'Tải zisla',
    releaseCta: 'Xem bản phát hành',
    releaseCtaAriaLabel: 'Xem chi tiết bản phát hành trên GitHub',
    brewMono: 'HOMEBREW / MỘT LỆNH',
    brewNote: 'Sparkle tự cập nhật zisla, nên brew upgrade chỉ thay thế ứng dụng khi bản đã cài thực sự cũ hơn bản trong tap — từ Homebrew 5.1.6, lệnh này đọc chính phiên bản ghi trong ứng dụng. Việc nêu rõ cask, như brew upgrade --cask zisla, lại dựa vào bản ghi cài đặt của Homebrew và có thể đưa bạn về bản trong tap sau một lần cập nhật qua Sparkle. Tap chỉ phục vụ bản chính thức. Đây là tap của bên thứ ba và ứng dụng chưa được Apple công chứng, nên lần mở đầu tiên cần chọn "Vẫn mở" trong Cài đặt hệ thống → Quyền riêng tư & Bảo mật.',
    copyBrewCommandAriaLabel: 'Sao chép lệnh cài đặt Homebrew',
    notes: {
      system: { term: 'Hệ thống', value: 'macOS 14 trở lên · Cấu hình được hỗ trợ: Mac Apple Silicon' },
      install: { term: 'Cài đặt', value: 'Gắn DMG rồi kéo vào Applications' },
      package: { term: 'Gói', value: 'Apple Silicon (arm64) · DMG' },
      architectures: { term: 'Kiến trúc khác', value: 'Trang phát hành' },
      mirror: { term: 'Bản sao', value: 'Gitee Releases' },
    },
  },
  changelog: {
    releaseNotes: {
      'v0.1.28': [
        "Mở máy nhắc chữ luôn nổi từ thanh ghi hình. Di chuyển hoặc đổi kích thước, chỉnh tốc độ cuộn, cỡ chữ, giãn dòng và độ mờ, hoặc lật ngang văn bản. Ghi máy nhắc chữ mặc định tắt.",
        "Che thông tin thông minh tìm loại văn bản nhạy cảm đã chọn ngay trên Mac này rồi phủ bằng hiệu ứng mờ hoặc khảm với cường độ tùy chỉnh. Kiểm tra dấu che trước khi chia sẻ ảnh chụp.",
        "Dynamic Island xem trước mục tiếp theo trong hàng đợi dán và hiển thị số mục còn lại. Lịch sử bảng nhớ tạm dùng thanh cuộn phủ, trở về đầu khi đổi trang và tạo chuyển động khi xóa một mục.",
        "Theo dõi hạn mức Delta qua ngân sách dùng chung với Zed. Lưu Cookie tài khoản từ dashboard.zed.dev tại Zed / Delta; thay Cookie sẽ đổi tài khoản theo dõi cho cả hai ứng dụng.",
        "Bộ chọn dùng điều khiển Liquid Glass gọn và kéo được. Sao chép hiển thị dấu kiểm và phản hồi xúc giác trên bàn di chuột hỗ trợ; thao tác yêu thích hiển thị xác nhận. Vùng kính chọn di chuyển giữa ghi chú, còn nút và luồng điện tuân theo Giảm chuyển động.",
        "Công cụ ảnh và âm thanh hiển thị chuyển động theo thao tác đã chọn. Phóng to ảnh so sánh để xem chi tiết và cuộn danh sách thao tác âm thanh mà không cắt mục cuối.",
        "Mục tạm của bảng nhớ tạm có tên rõ hơn và giữ riêng các bản sao Unicode khác byte. Tiêu đề Ghi chú nhanh được chọn luôn trắng. Shelf sửa lỗi văng ứng dụng và thư mục trùng sau khi tải lại dấu trang.",
        "Xuất bản ghi dừng ở cuối nội dung và đáp ứng hủy. Tải xuống giữ tệp đầu ra khi ghép luồng. Cải thiện xử lý thời gian nội dung, phương án vị trí thời tiết dự phòng và chẩn đoán đã dịch.",
        "Theo dõi khi nhàn rỗi, bộ nhớ đệm biểu tượng và cập nhật đếm ngược giảm việc chạy nền. Bản tin hằng ngày giữ thời gian màn hình lồng nhau; thống kê gõ và tệp phiên AI ghi dở giữ hành vi thử lại.",
        "Trang web tạm dừng hạt ngoài màn hình và tuân theo Giảm chuyển động. Điều hướng trợ giúp theo hướng dẫn đang hiển thị, còn phần giới thiệu tạm dừng được vẽ lại sau khi đổi kích thước.",
      ],
      'v0.1.27': [
        'Nhấn ⇧⌘S để tìm mô-đun, cài đặt và công cụ. Bảng lệnh cũng có thể chạy Phím tắt của Apple và gửi câu hỏi đến CLI AI đã thiết lập.',
        'Chia sẻ tệp trên kệ trong cùng mạng qua mã QR hoặc liên kết có hiệu lực từ 1 đến 60 phút. Kéo tệp vào mẫu thao tác để di chuyển, nén hoặc chuyển đổi.',
        'Dán văn bản, hình ảnh và tệp theo thứ tự sao chép, kể cả mục trùng lặp. Tác vụ nhanh tìm từ khóa đã sao chép trong ghi chú nhanh và lịch sử bảng nhớ tạm.',
        'Chọn chất liệu đảo thu gọn cho từng màn hình. Ở vị trí tai thỏ hoặc camera, bạn có thể ẩn đảo khi rảnh hoặc hiển thị tiến trình tải và hạn mức ở hai bên. Kiểu mô phỏng vật thật có bộ hẹn giờ cơ học.',
        'Tiếp tục sửa ảnh chụp trên kệ hoặc căn vùng chụp theo ảnh đã ghim. Dùng mũi tên có độ dày thay đổi hoặc nhấn Control+C với hình chữ nhật hay bút đánh dấu để chọn nhiều dòng. Công cụ lấy màu hiển thị phím tắt sao chép.',
        'Lặp hình mờ dạng chữ hoặc ảnh trên toàn bộ ảnh và PDF. Liên kết nội bộ PDF giữ nguyên đích. Bạn có thể đưa đảo vào bản ghi màn hình hoặc vùng chọn.',
        'Chỉnh âm lượng, độ sáng hoặc tắt tiếng micrô mặc định trong bộ trộn. Giữ máy Mac thức trong thời gian đã chọn. Trình phát hiển thị đầy đủ nghệ sĩ và lời bài hát đồng bộ.',
        'Cài phần bổ trợ cục bộ từ thư mục hoặc ZIP. Dùng zislactl để đăng thẻ trạng thái kèm thao tác lên Trang chủ. Đồng bộ Skills với mọi tác nhân được quản lý.',
        'Chọn có luôn hiển thị hạn mức hay không. Trình giám sát AI khôi phục dữ liệu sử dụng Rakazo và Grok Build, đồng thời dành thêm chỗ cho danh sách tác vụ.',
        'Lần đầu mở ứng dụng, bầu trời chuyển từ sáng sang đêm. Lời nhắc thay đổi theo thời điểm. Bạn có thể xem lịch sử phiên bản đa ngôn ngữ và nhận thông báo ngắn sau khi cập nhật.',
        'Đảo mở và đóng mượt hơn. Ứng dụng giảm số lần kiểm tra nền và dung lượng bộ nhớ sử dụng. Nhà phát triển có thể ghi số liệu CPU, bộ nhớ, ổ đĩa, mạng và luồng dưới dạng JSONL.',
      ],
      'v0.1.26': [
        'Ghim mục trên kệ, lịch sử clipboard, ghi chú nhanh và sự kiện lịch lên màn hình nền. Di chuyển, đổi kích thước thẻ, sửa văn bản được hỗ trợ hoặc giữ thẻ ở trên các cửa sổ ứng dụng.',
        'Tìm ảnh clipboard theo chữ mà máy Mac nhận dạng tại chỗ. Nén các mục đã chọn trên kệ thành ZIP, đổi kích thước hoặc định dạng ảnh, hoặc gửi tệp đa phương tiện đến studio ghi hình.',
        'Chọn chế độ và vị trí đảo cho từng màn hình hoặc ẩn đảo trên màn hình đó. Dùng Command+Mũi tên trái hoặc Command+Mũi tên phải để chuyển tuần tự qua các mô-đun đang hiển thị. Hiệu ứng chuyển mờ xuất hiện khi tùy chọn Giảm chuyển động tắt. Trong ghi chú nhanh, Command+Mũi tên lên chuyển từ ghi chú đầu sang ghi chú cuối, còn Command+Mũi tên xuống chuyển từ ghi chú cuối về ghi chú đầu.',
        'Chạy nhiều bộ đếm ngược có tên cùng với Pomodoro và tạm dừng, tiếp tục hoặc hủy từng bộ đếm. Khi đảo thu gọn, mặt trời báo màn hình vẫn sáng, còn biểu tượng laptop báo máy không tự ngủ khi không sử dụng.',
        'Xem trước thú cưng, rồi giữ một con hoặc chọn một nhóm để thay ngẫu nhiên vào nửa đêm theo giờ địa phương hoặc theo khoảng thời gian tùy chỉnh.',
        'Theo dõi riêng hạn mức Gemini và Claude/GPT trong Antigravity. Hạn mức trò chuyện của Gemini App tách biệt với Gemini CLI. Lịch sử token khôi phục dữ liệu sử dụng từ Antigravity, nhật ký Gemini CLI trên máy và phiên Codex đã lưu trữ.',
        'Thao tác nhanh thêm Tìm kiếm Yuanbao. Với cấu hình mới, nếu vùng macOS là Trung Quốc đại lục thì Tìm kiếm Yuanbao là mặc định. Các vùng khác dùng Google. Bản cập nhật giữ nguyên công cụ tìm kiếm đã lưu.',
        'Dự báo thời tiết lấy dữ liệu còn thiếu từ các nguồn khác và hiện giờ cập nhật cạnh nút làm mới. Mail vẫn dùng được khi làm mới trong nền. Đảo vẫn phản hồi khi tạm dừng QQ Music.',
        'Thẻ tải xuống bỏ qua sự kiện cũ và tệp hệ thống tạm thời. Đảo mở rộng trong không gian toàn màn hình đang hoạt động. Dọn ổ đĩa tìm thêm bản sao lưu tác vụ của tác nhân và các bản trùng lặp ẩn. Thống kê gõ phím xử lý ít hơn sau mỗi lần nhấn.',
        'Trang web có hướng dẫn từng bước bằng 17 ngôn ngữ và video giới thiệu hai phút đã được cập nhật.',
      ],
      'v0.1.25': [
        'Bắt đầu dọn tệp không cần thiết từ tiện ích bằng cài đặt hiện có. Tiến độ và kết quả hiển thị trên đảo; thông báo kết quả AI vẫn dễ đọc trước khi thông tin dọn dẹp xuất hiện trở lại.',
        'Nội dung ảnh chụp màn hình được ghim thay đổi kích thước theo khung khi dùng thanh công cụ, trackpad hoặc kéo góc, kể cả ảnh HDR.',
        'Danh sách thời tiết hiển thị một thời điểm cập nhật chung và gộp nguồn dữ liệu không trùng lặp.',
        'Thống kê gõ phím khôi phục thanh cuộn dọc và giữ bảng thống kê trong vùng hiển thị.',
        'Công cụ âm thanh vừa với vùng hiển thị của cài đặt, với danh sách thao tác và bảng chỉnh sửa cuộn riêng biệt.',
        'Bộ trộn âm lượng ứng dụng ẩn nguồn âm thanh không hoạt động, giữ các điều khiển âm lượng và tắt tiếng đã lưu, đồng thời cho phép thử lại khi phát hiện âm thanh thất bại.',
      ],
      'v0.1.24': [
        'Lịch sử clipboard có thể tìm kiếm và nhóm mục theo ứng dụng nguồn. Tác vụ nhanh nhận diện các lệnh chứa here-document.',
        'Dọn dẹp hệ thống có thể chạy ở chế độ nền với tiến độ và kết quả trên đảo. Dọn dẹp ổ đĩa tìm các bản cài đặt ứng dụng trùng lặp và tệp còn sót sau cập nhật.',
        'Vị trí lưu có thể khôi phục tất cả thư mục đầu ra về mặc định. Các nhóm cài đặt và thứ tự trang được sắp xếp lại.',
        'Ghi HDR trên thiết bị được hỗ trợ. Khôi phục nhận dạng văn bản, dịch và bản xem trước HDR của ảnh chụp; vùng chụp tự khớp với cửa sổ bao gồm cả cửa sổ cài đặt.',
        'Ghi chú nhanh hỗ trợ di chuyển bằng Command và phím mũi tên. Văn bản được dán giữ kiểu chữ gốc của phần nội dung.',
        'Cài đặt hạn mức AI hỗ trợ các khu vực riêng biệt. Lịch sử sử dụng hằng ngày và màu hạn mức còn lại nhất quán giữa thẻ mở rộng và thông báo thu gọn. Hủy lượt Kimi sẽ xóa lỗi; quá trình làm mới gói đăng ký được hủy trước khi đọc thông tin xác thực.',
        'Bản xem trước cửa sổ lọc cửa sổ đã đóng và trùng lặp, giữ đúng danh tính cửa sổ khi dùng phương thức dự phòng và ẩn trong khi menu ngữ cảnh Dock đang mở.',
        'Theo dõi nội dung đa phương tiện làm mới nguồn cũ và kết thúc trạng thái âm thanh khi không còn mẫu âm thanh. Lưu âm lượng từng ứng dụng; hiệu ứng tăng giảm âm lượng theo thời gian của mẫu đã giải mã. Âm thanh bàn phím và thống kê xử lý tình trạng không có phát lại và dữ liệu trống.',
        'Thay đổi quyền cập nhật sau khi được cấp quyền truy cập, kèm trợ giúp kéo ứng dụng trong quá trình thiết lập. Lỗi của công cụ được đề xuất vẫn dễ đọc.',
      ],
      'v0.1.23': [
        'Công cụ ảnh thêm chín thao tác cục bộ: nén, chuyển năm định dạng, đổi kích thước và cắt, so định dạng nhỏ nhất, xoay và lật, hình mờ, khảm và làm mờ, nhận dạng chữ và bảng, xóa nền. Hỗ trợ xuất hàng loạt và ZIP, cùng thư mục riêng cho công cụ PDF và ảnh.',
        'Công cụ âm thanh thêm 27 thao tác cục bộ để chuyển đổi, chỉnh sửa, chia, nối, trộn, trích âm thanh, chuẩn hóa LUFS, hiệu ứng, kênh và thẻ. Cần FFmpeg và ffprobe; chọn tệp hoặc thư mục xuất.',
        'Giám sát tài khoản AI hiển thị vòng hạn mức còn lại, thời điểm đặt lại và cảnh báo hạn mức thấp trong các bố cục đảo, gồm cửa sổ 5h/7d và ngân sách Cursor bằng USD khi có dữ liệu. Báo cáo hằng ngày có thể kèm hạn mức thực tế và thời điểm lấy mẫu.',
        'Chọn ngày trong biểu đồ sử dụng AI hoặc bản đồ nhiệt để xem token đầu vào, đầu ra và tổng theo nhà cung cấp và mô hình. Xem, xuất toàn bộ lịch sử thành .xlsx hoặc xóa trong Cài đặt. Trang chủ nhóm việc AI đang chạy theo ứng dụng và hiển thị kết quả xuất báo cáo trên đảo.',
        'Sự kiện lịch có liên kết họp hiển thị đếm ngược từ 10 phút trước khi bắt đầu và cho phép tham gia một nhấp. Tạo ghi chú họp hoặc liên kết và bỏ liên kết ghi chú ngữ cảnh. Mail thêm đánh dấu toàn bộ hộp thư đến là đã đọc.',
        'Kệ thêm tìm kiếm, bộ lọc và chọn nhiều mục để sao chép, chia sẻ hoặc gửi tới Ghi chú nhanh. Chuyển ảnh sang PDF, nhận chữ trong ảnh rồi ghi vào ghi chú và mở video được chọn trong studio ghi hình.',
        'Chọn chế độ nguồn tự động riêng khi cắm điện và dùng pin, tùy chọn giữ chế độ tiết kiệm khi pin còn 20% hoặc thấp hơn. Sạc ngay lên 100% khi macOS có thao tác đó. Cài đặt cho phép xem lịch sử hệ thống, xuất .xlsx và xóa.',
        'Bố cục Pomodoro gọn ngang và dọc thêm tiến trình, tạm dừng, tiếp tục và đặt lại. Di chuột lên điều khiển giữ đảo thu gọn, kể cả bố cục dọc hiển thị thêm thông tin.',
        'Ảnh chụp dài thêm cuộn tự động chậm cho cửa sổ đã chọn. Có thể chụp HDR trên thiết bị hỗ trợ; chỉnh sửa giữ thiết lập dựng ảnh và xuất.',
        'Thao tác nhanh có thể sửa ứng dụng không mở sau khi kiểm tra tính toàn vẹn, chữ ký và chính sách bảo mật macOS. Đổi thứ tự thao tác theo loại, xem ví dụ mới và dùng ký hiệu tiền tệ khu vực hay mã có tiền tố. Tra cứu chuyến bay, tàu và bưu kiện được ưu tiên.',
        'Cài đặt tách Bố cục Dynamic Island, Báo cáo hằng ngày, Thông báo và Quan tâm, và Quy trình thành các trang riêng. Đổi ưu tiên trạng thái gọn và chọn cập nhật thành phần đã cài mỗi ngày. Dọn bản ghi chuyển sang Giám sát Hệ thống và Dọn dẹp, vẫn giữ bản chép lời.',
        'Tải qua trình duyệt dùng tên tệp đích thực khi có dữ liệu. Dựng hình lúc nhàn rỗi, quét AI, tải lịch sử hệ thống và phát trong studio dùng ít tài nguyên hơn. Điều chỉnh logo AI gọn, thẻ hạn mức và hoạt ảnh kết quả, cùng sửa cuộn thời tiết, thả vào kệ, ghi Mail và bảo toàn lịch sử clipboard.',
        'Trang chủ thêm video giới thiệu chức năng 160 giây phát khi nhấp và liên kết video gốc. Trang vẫn dùng được khi không có WebGL; ứng dụng đề xuất thêm không gian làm việc terminal Zshell.',
      ],
      'v0.1.22': [
        'Studio thêm làm mịn da, độ sáng, chỉnh khuôn mặt và cơ thể, thiết lập giọng nói có thể điều chỉnh và tùy chọn nghe micrô. Điều chỉnh hiệu ứng trước khi ghi và khi biên tập.',
        'Vệt con trỏ mượt cho phép chọn màu. Studio phát kết quả biên tập với các rãnh, hiệu ứng và âm thanh.',
        'Cài đặt → Vị trí lưu tách tải xuống, ảnh chụp, bản ghi, Thao tác nhanh và báo cáo hằng ngày. Cập nhật giữ vị trí cũ rồi cho phép đổi từng thư mục riêng.',
        'Dọn rác hệ thống tùy chọn chuyển mục vào Thùng rác mỗi 7, 15 hoặc 30 ngày. Chọn mục đáng tin hoặc mọi mục có thể xử lý, kể cả mục cần xem lại; mặc định tắt. Dọn ổ đĩa thêm xem lại thư mục làm việc AI không gắn với phiên được giữ, bảo vệ phiên đã giữ và thư mục mới.',
        'Lịch sử clipboard có thể tự xóa mục cũ hơn 7, 15 hoặc 30 ngày và giữ mục yêu thích. Mặc định tắt tự xóa.',
        'Ghi chú nhanh xem trước tệp viết tay và cho phép sửa chữ trước hoặc sau qua ứng dụng Ghi chú, giữ nguyên tệp đính kèm gốc.',
        'Theo dõi AI ẩn hạn mức đăng ký còn lại, giữ sử dụng hằng ngày và cải thiện cuộn đồ thị cùng nhãn tháng. Cài đặt pin tập trung trong Trạng thái hệ thống.',
        'Quiet.md được thêm vào ứng dụng đề xuất cho ghi chú cục bộ, có thể cài và quản lý trong Cài đặt.',
        'Bilibili tải đúng phần video được chọn và hỗ trợ thêm dạng liên kết. Xóa lịch nhắm đúng lần lặp được chọn. Ảnh ghim vẫn hiện giữa các lần chụp, với nhãn công cụ rõ hơn và chỉ báo kích thước ổn định hơn.',
      ],
      'v0.1.21': [
        'Theo dõi hệ thống mặc định giữ toàn bộ lịch sử từng phút, cả dữ liệu cũ lẫn mới, cho đến khi bạn xóa thủ công. Biểu đồ theo bất kỳ khoảng thời gian nào và xuất .xlsx vẫn có sẵn.',
        'Tệp tải xuống, bản ghi và ảnh chụp dùng chung một vị trí lưu. Hộp thoại lưu ảnh mở trong thư mục tải xuống hiện tại; cài đặt vị trí lưu riêng bị trùng của bản ghi đã được bỏ.',
        'Vị trí hiển thị chỉ báo trạng thái và mục tìm kiếm chỉ xuất hiện với bố cục viên nang có vị trí tùy chỉnh. Hàng này được ẩn trong bố cục tai thỏ hoặc viên nang tại camera khi chỉ dùng được thanh menu.',
        'Đếm ngược của Thao tác nhanh dùng thanh tiến trình ở dưới trong bố cục tai thỏ. Bố cục viên nang vẫn hiển thị tiến trình quanh toàn bộ đường viền.',
      ],
      'v0.1.20': [
        'Chọn từ tám mẫu, chọn dữ liệu sử dụng, nhập liệu, hệ thống và hoạt động zisla rồi xem trước. Xuất PNG thủ công hoặc vào giờ hằng ngày đã chọn. Lịch sử Thời gian sử dụng chỉ dùng khi được bật và có sẵn; dữ liệu thiếu không hiển thị thành số 0 đã đo.',
        'Đặt khoảng nhắc nghỉ, uống nước, vận động và nghỉ mắt. Thông điệp phù hợp thời điểm trong ngày. Nghỉ tự nhiên, khóa và ngủ đặt lại bộ đếm. Hoàn tất tập trung và thao tác ghi chú có thể hiển thị phản hồi ngắn. Bật hoặc tắt trong Cài đặt. Lưu ghi chú có thể sửa cho trang web, cửa sổ ứng dụng hoặc màn hình nền và thấy khi quay lại. Đính kèm ảnh cửa sổ, quản lý trên kệ và đặt nhắc lặp lại từ một giờ đến ba ngày hoặc tắt nhắc.',
        'Dùng vị trí camera hoặc chọn vị trí ở cạnh màn hình. Vị trí tùy chỉnh được nhớ khi đổi chế độ. Bố cục gọn ngang và dọc thay đổi chiều dài theo biểu tượng trạng thái, tác vụ AI, tải xuống và phương tiện, có tùy chọn hiển thị thêm thông tin. Chọn dạng sóng hoặc quầng sáng bìa; tiến trình phát cũng xuất hiện ở bố cục gọn và đảo nổi.',
        'Chọn từ danh mục động vật và nhân vật mở rộng, hoặc nhập ảnh, ảnh động hay video được hỗ trợ rồi đặt tên. Đặt thú cưng ở hai bên đảo và xóa thú cưng đã nhập trong Cài đặt. Hoạt ảnh tối đa 30 giây, tệp tối đa 100 MB.',
        'Ghi màn hình, cửa sổ hoặc vùng với âm thanh hệ thống, micrô và camera tùy chọn. Biên tập video, âm thanh, ảnh và chữ trên nhiều rãnh, thêm hoạt ảnh, thu phóng và phụ đề rồi xem trước rõ nét. Chọn tỷ lệ gốc, 16:9, 9:16, 1:1 hoặc 4:3. Xuất video, GIF, Live Photo hoặc âm thanh; một số định dạng cần FFmpeg. Đề xuất AI tùy chọn được xem trước rồi mới áp dụng.',
        'Chụp, ghim hoặc ghép ảnh cuộn bằng phím tắt tùy chỉnh. Tô sáng vùng, trích phần ảnh, bo góc và giữ chú thích khi xuất. Nhận dạng và sao chép chữ, dịch rồi sao chép kết quả hoặc xuất bảng sang .xlsx. Lưu ảnh trên kệ. Cài đặt kiểm tra xung đột với nhập giọng nói và Thao tác nhanh.',
        'Bổ sung phát hiện tác vụ Cursor cùng số liệu sử dụng và hạn mức đăng ký có thể đọc được của Cursor và Muse Code. Tác vụ Cursor vẫn hiển thị khi công cụ chạy lâu. Địa chỉ IP có thao tác tra cứu và mở liên kết riêng. Chuyển đổi nhận biết đơn vị tiền tệ nhỏ; danh mục gồm Emoji 18.0.',
        'Điều chỉnh âm lượng và tắt tiếng riêng cho từng ứng dụng đang phát âm thanh. Cần macOS 14.4 trở lên và quyền ghi âm thanh hệ thống. Có trong Cài đặt, ngoài danh sách mô-đun của đảo. Xem trạng thái tại Cài đặt → Quyền, bắt đầu yêu cầu được hỗ trợ hoặc mở trang hệ thống tương ứng. Màn hình chào lần đầu dùng cùng danh sách và chỉ rõ quyền phải đặt thủ công. Tổng nhập giọng nói, thời gian đọc chính tả, tốc độ và thời gian tiết kiệm cũng có trên bảng bàn phím. Cấu hình mới bật âm thanh và thống kê; có thể tắt riêng. Chọn tệp khi soạn thư để đính kèm vào thư. Đọc ghi chú phiên bản trước khi cài đặt và sau khi khởi động lại.',
      ],
    },
    eyebrow: 'Nhật ký thay đổi',
    title: 'Những thay đổi trong mỗi bản phát hành zisla: tính năng mới, cải tiến và sửa lỗi.',
    lede: 'Những thay đổi trong mỗi bản phát hành zisla: tính năng mới, cải tiến và sửa lỗi.',
    ariaLabel: 'lịch sử phát hành zisla',
    releaseCountLabel: 'bản phát hành',
    latestLabel: 'mới nhất',
    shippedLabel: 'đã phát hành',
    latestBadge: 'Mới nhất',
    noteLabel: 'bản phát hành',
    pagerAriaLabel: 'Trang nhật ký thay đổi',
    pageLabel: 'Trang {page}',
    prevPageLabel: 'Trước',
    nextPageLabel: 'Sau',
  },
  faq: {
    eyebrow: 'MỘT VÀI CÂU TRẢ LỜI RÕ RÀNG',
    title: 'Câu hỏi thường gặp.',
    lede: 'Quyền, riêng tư và khả năng tương thích.',
    items: {
      audience: { question: 'zisla dành cho ai?', answer: 'Dành cho người dùng Mac muốn xem AI, phương tiện, tệp và lịch ở một nơi. Màn hình không có notch cũng được hỗ trợ.' },
      aiPrivacy: { question: 'zisla có đọc cuộc trò chuyện AI của tôi không?', answer: 'Không. Theo dõi AI chỉ đọc trạng thái tác vụ, không đọc văn bản prompt hay câu trả lời.' },
      copyAssistant: { question: 'Thao tác nhanh có mở hoặc tải lên nội dung tôi sao chép không?', answer: 'Không. Nhận dạng và xem trước diễn ra trên Mac, bước tiếp theo chỉ chạy sau khi bạn xác nhận.' },
      permissions: {
        question: 'zisla cần những quyền hệ thống nào?',
        answer: '<p>Cài đặt → Quyền tập hợp trạng thái, yêu cầu và liên kết tới Cài đặt hệ thống. Một số quyền cần cấu hình thủ công. Bạn chọn yêu cầu cần bắt đầu; màn hình chào lần đầu cũng có các điều khiển này.</p><p>Ghi màn hình và âm thanh hệ thống, micrô và camera dùng cho chụp, ghi, bộ trộn và gương tùy tính năng. Nhập giọng nói còn dùng nhận dạng lời nói. Lịch, Nhắc nhở, Vị trí, Bluetooth và Tự động hóa dùng cho chức năng liên quan. Thêm thành phố thời tiết thủ công không cần vị trí.</p><p>Cấu hình mới bật âm thanh bàn phím và thống kê, có thể tắt riêng. Sự kiện phím toàn cục cần giám sát đầu vào. Thống kê chỉ lưu số lượng, mã phím, thời gian và tên ứng dụng, không lưu nội dung đã gõ. Trợ năng hỗ trợ chèn văn bản, cử chỉ, vệ sinh và điều khiển cửa sổ.</p><p>Quyền truy cập toàn bộ ổ đĩa có thể cần cho chỉ mục thư cục bộ và lịch sử Thời gian sử dụng của báo cáo hằng ngày. Trình chọn tệp cấp quyền vào thư mục đã chọn. Tắt tính năng trong zisla hoặc thu hồi quyền ở Cài đặt hệ thống → Quyền riêng tư &amp; Bảo mật.</p>',
      },
      localVoice: {
        question: 'Làm thế nào để dùng mô hình cục bộ chỉnh sửa bản chép lời?',
        answer: `
      <p>Hỗ trợ Ollama, LM Studio và các dịch vụ cục bộ khác tương thích với OpenAI.</p>
      <ol>
        <li>Tải xuống hoặc nạp mô hình mong muốn trong ứng dụng mô hình cục bộ, rồi khởi động dịch vụ.</li>
        <li>Mở Cài đặt → Giọng nói → Mô hình Cục bộ, thêm và bật cấu hình, chọn Ollama hoặc LM Studio rồi nhập URL dịch vụ. Với dịch vụ khác tương thích OpenAI, cũng chọn LM Studio. Để trống API Key nếu dịch vụ không yêu cầu xác thực.</li>
        <li>Chọn một mô hình được tự động tìm thấy, rồi chọn cấu hình đó trong Mô hình Tổ chức Giọng nói → Sử dụng Mô hình.</li>
      </ol>
      <p>zisla đề xuất mô hình Gemma 4 QAT dựa trên chip và tổng dung lượng RAM. Mô hình được đề xuất không được tự động tải xuống hay nạp.</p>
    `.trim(),
      },
      network: { question: 'zisla có kết nối mạng không?', answer: 'Thời tiết, kiểm tra cập nhật có chữ ký, lượt tải bạn khởi động và làm sạch giọng nói từ xa tùy chọn dùng mạng khi cần. Tính năng tìm lời và nghệ sĩ gửi tên bài hát và nghệ sĩ đến LRCLIB, NetEase Cloud Music, Kuwo Music, Kugou Music và QQ Music khi cần. Nhận dạng liên kết clipboard chạy cục bộ. Mô hình cục bộ chỉnh sửa văn bản sau khi chép lời; nhận dạng giọng nói của Apple vẫn có thể dùng mạng, tùy vào ngôn ngữ và khả năng hỗ trợ của hệ thống. Khi bật theo dõi hạn mức tài khoản AI, ứng dụng cũng truy vấn dịch vụ của các nhà cung cấp đã chọn.' },
      multiDisplay: { question: 'zisla có hỗ trợ nhiều màn hình không?', answer: 'Có: nhiều màn hình, Spaces và ứng dụng toàn màn hình thông thường; mở rộng không lấy tiêu điểm. Khi trình duyệt ở chế độ toàn màn hình, hãy di con trỏ lên đảo để mở rộng đảo ngay trên màn hình nền hiện tại. Khi kết nối nhiều màn hình, Cài đặt → Chung → Chế độ màn hình cho phép chọn chế độ Dynamic Island (vị trí camera hoặc tùy chỉnh), chế độ phần khuyết hoặc ẩn riêng từng màn hình. Với một màn hình, mục này được ẩn và dùng giao diện chung; kết nối lại sẽ khôi phục cấu hình đã lưu của từng màn hình. Việc mở rộng, thao tác nhanh, ghi âm và thông báo tạm thời chỉ thay thế đảo trên màn hình tương ứng. Bạn có thể chọn riêng màn hình hiển thị thông báo hoạt động. Chọn riêng màu đen, kính mờ hoặc Liquid Glass cho đảo thu gọn trên mỗi màn hình có hiển thị đảo. Màn hình chưa chọn vật liệu riêng sẽ dùng vật liệu chung.' },
      intel: { question: 'Có thể dùng trên Mac Intel không?', answer: 'Có thể có bản dựng cho Intel nhưng không đảm bảo tương thích. Cấu hình được hỗ trợ hiện tại là Apple Silicon.' },
      storage: { question: 'zisla lưu dữ liệu ở đâu?', answer: 'Dữ liệu cục bộ nằm tại ~/Library/Application Support/zisla/. Thống kê gõ được lưu riêng tại ~/Library/Application Support/zisla/typing-stats.sqlite3. Ghi chú nhanh dùng ứng dụng Ghi chú hệ thống. Cài đặt → Vị trí lưu cung cấp thư mục riêng cho tải xuống, công cụ PDF, công cụ ảnh, ảnh chụp, bản ghi, Thao tác nhanh và báo cáo hằng ngày. Cập nhật giữ các vị trí đã chọn; sau đó mỗi thư mục có thể đổi độc lập. Khôi phục tất cả thư mục lưu về mặc định chỉ bằng một thao tác.' },
    },
  },
  developers: {
    eyebrow: 'MÃ NGUỒN MỞ THEO MẶC ĐỊNH',
    title: 'Tài nguyên cho nhà phát triển.',
    lede: 'Giấy phép PolyForm Noncommercial 1.0.0 — chỉ dùng cho mục đích phi thương mại, dùng nguyên trạng hoặc build từ mã nguồn.',
    docs: {
      macos: { title: 'Hướng dẫn phát triển macOS', description: 'Tính năng, build, kiểm thử và ghi CPU/CPI, bộ nhớ, mạng, đĩa, luồng ra JSONL cho bản gỡ lỗi/chính thức' },
      architecture: { title: 'Kiến trúc và hiệu năng', description: 'Kích hoạt trên cùng, cửa sổ và thiết kế hiệu năng' },
      cli: { title: 'Tích hợp CLI', description: 'Lệnh và trường của zislactl' },
      releasing: { title: 'Ký và phát hành', description: 'Ký, công chứng và quy trình phát hành' },
      contributing: { title: 'Hướng dẫn đóng góp', description: 'Môi trường, nhánh, commit và yêu cầu pull request' },
    },
    quickStartMono: 'BẮT ĐẦU NHANH / MÃ NGUỒN',
    quickStartHeading: 'Chạy từ mã nguồn hoặc kết nối tác vụ của bạn.',
    copyRunCommandAriaLabel: 'Sao chép lệnh chạy từ mã nguồn',
    githubRepoLabel: 'Kho GitHub',
    giteeRepoLabel: 'Kho Gitee',
    checksumLabel: 'SHA-256',
    performancePoints: [
      'Hỗ trợ nhiều màn hình, Spaces và ứng dụng toàn màn hình thông thường; mở rộng không kích hoạt ứng dụng hay lấy tiêu điểm',
      "Dùng nền không trong suốt khi bật Giảm độ trong suốt",
      'Liquid Glass trên macOS 26+, tự động dùng vật liệu nguyên bản trên macOS 14 và 15',
    ],
  },
  film: {
    title: "Video giới thiệu",
    videoAriaLabel: "Video giới thiệu zisla",
    openVideoLabel: "Mở video",
    playbackError: "Không thể phát video.",
    musicLabel: "Nhạc",
    excerptLabel: "Trích đoạn",
  },
  footer: {
    brandHomeAriaLabel: 'Quay lại trang chủ zisla',
    previewChannelLabel: 'Kênh Preview',
    tagline: 'Mã nguồn mở, nguyên bản và nằm trong tầm kiểm soát của bạn.',
  },
  pageLoadError: { message: "Không thể tải trang này. Hãy tải lại để thử lại.", reloadLabel: "Tải lại" },
  common: { copyCommandTitle: 'Sao chép lệnh', copiedAriaLabel: 'Đã sao chép' },
  toast: { runCommandCopied: 'Đã sao chép lệnh chạy mã nguồn', zislactlCopied: 'Đã sao chép lệnh zislactl', brewCommandCopied: 'Đã sao chép lệnh cài đặt Homebrew' },
});
