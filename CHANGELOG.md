# Các phiên bản

## 1.4.0

### Mỗi hệ điều hành một tệp cài

- **Windows:** `hitechcloud-2fa-windows-setup.exe`. Bấm đúp là cài, có lối tắt và mục gỡ cài đặt, không cần quyền quản trị. Không còn tệp ZIP nhiều tệp lẻ.
- **macOS:** `hitechcloud-2fa-macos.dmg`, kéo vào Applications.
- **Linux:** `hitechcloud-2fa-linux-x64.deb`.
- **Android:** `hitechcloud-2fa-android.apk`, một tệp cho mọi máy, cài đè lên bản cũ được.
- **iOS:** `hitechcloud-2fa-ios-unsigned.ipa`, đã chỉnh lại cho kiểu cài bằng chứng chỉ mua ngoài. Xem [cách ký và cài](https://github.com/hitechcloudvn/2fa/blob/v1.4.0/docs/HUONG-DAN.md#cài-tệp-ipa-lên-iphone).
- Bản Windows và Linux kèm sẵn tiện ích trình duyệt, không phải tải riêng.

### Mới

- **Chạy nền** ở khay hệ thống của Windows và trên thanh menu của Mac: đóng cửa sổ mà tiện ích trình duyệt vẫn lấy được mã. Windows có thêm **Ctrl Shift F2** để mở từ bất cứ đâu và **khởi động cùng máy**.
- **Cập nhật ngay trong ứng dụng** trên Windows: tải, đối chiếu mã kiểm tra, cài rồi tự mở lại. Hệ điều hành khác thì mở thẳng tới tệp cài.
- **Quét mã trên màn hình** (Windows): tìm mã QR đang hiện trong trình duyệt hoặc cửa sổ khác.
- **Thêm tài khoản từ tiện ích trình duyệt:** trang đang hiện mã QR thì bấm một lần là sang ứng dụng.
- **Kéo thả** ảnh mã QR hoặc tệp sao lưu vào cửa sổ trên máy tính.
- **Đối chiếu mã:** gõ một mã để biết nó thuộc tài khoản nào và đồng hồ hai máy lệch nhau bao nhiêu.
- **Cụm từ dễ gõ** trong trang Tạo mật khẩu.
- **Biểu tượng từ ảnh của bạn**, đồng bộ và sao lưu cùng tài khoản.
- **iPhone, iPad:** bản sao lưu tự động nằm trong ứng dụng **Tệp**, lấy ra được cả khi chứng chỉ ký hết hạn và ứng dụng không mở được nữa.
- Windows mở được liên kết `otpauth://`. Mở ứng dụng lần hai thì cửa sổ đang có hiện lên.

### Bảo mật

- **Khoá cùng máy tính:** Windows và Mac khoá ứng dụng ngay khi bạn khoá màn hình hoặc máy ngủ. Bật sẵn.

### Đã sửa

- iPhone, iPad: bản nhân bản, hoặc ứng dụng khác ký cùng chứng chỉ, có thể ghi đè hay xoá khoá của kho trong Keychain. Mỗi bản cài nay có ngăn riêng.
- Bản Windows không mở được trên máy chưa có thư viện Visual C++. Bộ cài mới đã kèm đủ.

## 1.3.0

### Mới

- **Tiện ích trình duyệt** cho Chrome, Edge, Brave, Opera và Firefox: điền mã vào trang web chỉ bằng một lần bấm, lấy thẳng từ ứng dụng trên máy tính. Khoá bí mật không rời ứng dụng. Xem [cách cài và dùng](https://github.com/hitechcloudvn/2fa/blob/v1.3.0/docs/TIEN-ICH-TRINH-DUYET.md).
- **Cho mượn mã** trong 5 đến 60 phút, bắt đầu ngay hoặc từ giờ bạn chọn. Người nhận có danh sách mã của khoảng đó, không có khoá.
- **Bật 2FA ở đâu:** danh bạ 65 dịch vụ, chạm là mở đúng trang cài đặt, đánh dấu dịch vụ đã có trong ứng dụng.
- **Xem có bản mới** ngay trong Cài đặt, chỉ hỏi khi bạn bấm.
- **Gom nhóm danh sách** theo nhãn hoặc theo dịch vụ.
- **Cỡ mã** lớn và rất lớn.
- **Gộp các mục trùng** từ trang Kiểm tra bảo mật, giữ đủ nhãn, ghi chú và mã dự phòng.
- Ghim hoặc ẩn nhiều tài khoản cùng lúc. Ctrl 1 đến 9 (⌘ trên Mac) chép mã theo thứ tự trong danh sách.
- Android: lối tắt quét mã và tạo mật khẩu khi nhấn giữ biểu tượng, ô mở nhanh trong bảng cài đặt nhanh.
- Máy tính: có thể chờ tới 60 phút mới tự khoá.

### Bảo mật

- Cổng nội bộ cho tiện ích chỉ mở khi đã kết nối một trình duyệt, từ chối mọi trang web, mã hoá bằng khoá riêng cho từng trình duyệt. Có thể bật hỏi trước mỗi lần gửi mã.
- Nhật ký ghi thêm lần kết nối trình duyệt và lần cho mượn mã.

## 1.2.1

Bản đầu tiên có tệp cài trên trang Releases, gồm toàn bộ tính năng của [1.1.0 và 1.2.0](https://github.com/hitechcloudvn/2fa/blob/v1.2.1/CHANGELOG.md):

- **Kết nối thiết bị** bằng mã QR hoặc mã gõ tay, **luôn đồng bộ các máy**, gửi riêng vài tài khoản.
- Chia mảnh khôi phục, tài khoản ẩn, tạo mật khẩu, mã dự phòng, kiểm tra bảo mật, nhật ký, 16 ngôn ngữ.
- Các bản vá bảo mật của 1.1.0 và 1.2.0.

### Thay đổi so với 1.2.0

- Thêm giấy phép [MIT + NO CLAUDE (MITNC-1.0)](https://github.com/hitechcloudvn/2fa/blob/v1.2.1/LICENSE), hiện cả trong Cài đặt của ứng dụng.
- Sửa khâu phát hành: tệp cài được gắn vào trang Releases.

## 1.2.0

Kết nối các máy bằng mã QR hoặc mã gõ tay, và đồng bộ tức thì. Gồm cả toàn bộ thay đổi của 1.1.0, bản chưa từng công bố riêng.

### Mới

- **Kết nối thiết bị.** Máy mới lấy dữ liệu từ máy đã cài bằng cách quét QR hoặc gõ mã 14 ký tự. Chạy qua Wi-Fi, hoặc qua Internet khi có máy chủ kết nối.
- **Luôn đồng bộ các máy.** Sửa ở một máy, máy khác đổi theo ngay. Máy tính có thể tự làm trạm đồng bộ trong mạng nội bộ, không cần máy chủ nào.
- **Gửi vài tài khoản** sang máy khác mà không gộp dữ liệu.
- **Máy chủ kết nối** mã nguồn công khai, một tệp chạy hoặc một ảnh Docker, để tự dựng.
- **Chia mảnh khôi phục.** Chia mật khẩu sao lưu cho nhiều người hoặc nhiều nơi cất giữ.
- **Tài khoản ẩn**, phải mở khoá thêm một lần mới xem được.
- **Tạo mật khẩu** ngẫu nhiên ngay trên máy.

### Bảo mật

- Ghép máy mã hoá đầu cuối bằng khoá dùng một lần, hai máy so sáu chữ số trước khi đồng ý.
- Kho đồng bộ giữa các máy đã ghép có thêm một lớp khoá nhóm ngẫu nhiên, máy chủ không dò được mật khẩu sao lưu.
- Tuỳ chọn xoá dữ liệu trên máy sau 10 lần nhập sai mật khẩu.
- Nhật ký ghi thêm các máy đã kết nối và lần chia mảnh.

### Giao diện

- Mã kế tiếp hiện cạnh tên, thẻ không còn đổi chiều cao.
- Thanh chọn nhiều gọn hơn.

## 1.1.0

Bản vá bảo mật sau đợt tự rà soát mã nguồn, kèm nhiều tính năng mới.

### Bảo mật

- Xuất tệp sao lưu, bật tắt hoặc đổi nơi đồng bộ, đổi thư mục sao lưu và xoá hẳn đều phải xác nhận lại người dùng.
- Ứng dụng khoá giữa lúc đang sao lưu không còn ghi đè bản sao lưu bằng bản trống. Khoá giữa lúc đồng bộ thì dừng.
- Khi mở bằng khoá của máy, khoá giải mã chỉ được đọc ra sau khi xác thực xong.
- Đã đặt mật khẩu mà hệ điều hành không xoá được khoá cũ thì ứng dụng vẫn khoá.
- Tự khoá chạy cả khi đang mở hộp chọn tệp hoặc trang đăng nhập, và không bị qua mặt bằng cách chỉnh lùi đồng hồ.
- Sai mật khẩu từ 5 lần phải chờ 30 giây đến 15 phút, tắt mở ứng dụng không xoá được. Mật khẩu ứng dụng mới cần ít nhất 8 ký tự.
- Mã chép ra được đánh dấu nhạy cảm: không hiện nội dung, không vào lịch sử, không đồng bộ sang máy khác (Android, iOS, macOS, Windows).
- Từ chối tệp nhập và máy chủ đồng bộ cố làm treo ứng dụng bằng tham số hoặc dữ liệu quá lớn.
- Trên máy tính chỉ mở được một cửa sổ, tránh hai cửa sổ ghi đè dữ liệu của nhau.
- HTTP thường chỉ được dùng với đúng địa chỉ mạng nội bộ.
- iOS không đưa kho dữ liệu vào bản sao lưu của máy.

### Mới

- Mã dự phòng cho từng tài khoản, đánh dấu mã đã dùng.
- Trang kiểm tra bảo mật và nhật ký bảo mật.
- Quay lại bản sao lưu của một ngày trước đó ngay trong ứng dụng.
- Chọn nhiều tài khoản để gắn nhãn, chuyển sang máy khác hoặc bỏ vào thùng rác. Trang quản lý nhãn.
- Phóng to mã hết màn hình. Danh sách gọn. Chọn cách chia nhóm số. Thu nhỏ ứng dụng sau khi chép (Android).
- Mã Yandex Key. Tệp Aegis có mã Yandex cũng nhập được.
- Bản in giấy có mã QR, khoá và mã dự phòng.
- Địa chỉ điền sẵn cho các dịch vụ WebDAV và S3 thường dùng.
- Thêm 14 ngôn ngữ, tổng cộng 16.
- Tìm kiếm không cần gõ dấu, nhấn Enter để chép mã đầu tiên.

### Giao diện

- Thiết kế lại thẻ mã, màn hình chào, màn hình khoá. Vòng đếm mượt hơn, chữ số trượt khi đổi mã.
- Năm màu nhấn, nền đen tuyền cho màn hình OLED.
- Tôn trọng thiết lập giảm chuyển động của máy.

### Sửa lỗi

- Tệp kho hỏng hoặc kho khoá của máy lỗi thì báo rõ và cho thử lại, thay vì quay vòng mãi.
- Xuất mã mOTP ra danh sách `otpauth` không còn mất mã PIN.
- Đổi mật khẩu sao lưu bị ngắt giữa chừng không còn làm máy mất khả năng đồng bộ.

## 1.0.0

Bản đầu tiên.
