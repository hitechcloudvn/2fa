# Giới thiệu HiTechCloud 2FA

HiTechCloud 2FA là ứng dụng tạo mã xác thực hai lớp. Mã xác thực hai lớp (gọi tắt là 2FA) là dãy số ngắn bạn nhập sau mật khẩu khi đăng nhập, để người biết mật khẩu của bạn vẫn không vào được.

Ứng dụng chạy trên Android, iPhone, iPad, Windows, macOS và Linux. Trên máy tính có thêm tiện ích trình duyệt để điền mã vào trang web. Bản HarmonyOS đã có mã nguồn nhưng chưa từng được biên dịch.

Tài liệu này viết cho phiên bản **1.6.0**.

| Danh sách mã | Lưới ô, nền tối | Vuốt thẻ để chép mã kế tiếp |
| --- | --- | --- |
| ![Danh sách mã trên điện thoại](../images/danh-sach.png) | ![Lưới ô trên nền tối](../images/luoi.png) | ![Vuốt thẻ trên điện thoại](../images/vuot.png) |

## Ứng dụng giải quyết việc gì

| Việc hay gặp | Cách ứng dụng xử lý |
| --- | --- |
| Mất điện thoại là mất hết mã | Tự ghi bản sao lưu có mật khẩu. Đồng bộ sang máy khác nếu bạn bật |
| Đổi máy phải thiết lập lại từng dịch vụ | Quét một mã QR là máy mới có đủ tài khoản |
| Đang ngồi máy tính phải với lấy điện thoại | Có bản cho Windows, macOS, Linux và tiện ích điền mã trong trình duyệt |
| Mã nằm rải ở nhiều ứng dụng | Nhập được từ Google Authenticator, Aegis, 2FAS, Bitwarden, KeePass và nhiều ứng dụng khác |
| Không muốn gửi khoá cho nhà cung cấp | Không cần tài khoản. Mã tạo ngay trên máy, mọi thứ gửi đi đều đã mã hoá |

## Dành cho ai

- **Người dùng cá nhân** có nhiều tài khoản cần 2FA và dùng cả điện thoại lẫn máy tính.
- **Gia đình và nhóm nhỏ** muốn đồng bộ trong mạng nội bộ, không đưa dữ liệu ra Internet.
- **Người quản trị hệ thống** muốn tự dựng máy chủ đồng bộ hoặc tự dựng ứng dụng từ mã nguồn.
- **Lập trình viên** làm dịch vụ có 2FA, cần công cụ xem và tạo mã QR để thử.

## Ứng dụng làm được gì

### Tạo mã

- Mã theo thời gian (TOTP) và theo bộ đếm (HOTP), kèm ba loại riêng: Steam Guard, mOTP, Yandex.
- Ba thuật toán băm SHA-1, SHA-256, SHA-512.
- Chạy không cần mạng.

### Thêm và chuyển tài khoản

- Quét mã QR bằng camera, chọn ảnh, dán từ bộ nhớ tạm, tìm mã đang hiện trên màn hình máy tính, hoặc gõ khoá.
- Nhập tệp của hơn mười ứng dụng khác, cả tệp có mật khẩu của Aegis, 2FAS, Ente, Bitwarden, Stratum, andOTP và KeePass.
- Xuất sang Google Authenticator, Aegis, 2FAS, Bitwarden, Stratum, andOTP, tệp CSV, ảnh mã QR hoặc trang in.

### Dùng hằng ngày

- Ba kiểu danh sách: thẻ, danh sách gọn, lưới ô.
- Tìm không cần gõ dấu. Trên máy tính, Ctrl K tìm được cả tài khoản, trang và cài đặt.
- Vuốt thẻ để chép mã kế tiếp hoặc sửa. Bạn đổi được việc của từng chiều.
- Nhãn có màu và biểu tượng, gom nhóm theo nhãn hoặc theo dịch vụ.
- 634 dịch vụ có biểu tượng riêng. Danh bạ mở thẳng trang bật 2FA của 205 dịch vụ.
- 16 ngôn ngữ.

### Giữ mã không mất

- Sao lưu tự động có mật khẩu, giữ 10 bản gần nhất, đổi được từ 5 đến 60 bản.
- Đồng bộ qua Google Drive, OneDrive, Dropbox, WebDAV, S3, thư mục trên máy tính, máy tính trong nhà hoặc máy chủ tự dựng.
- Ghép hai máy qua Wi-Fi, Internet, Bluetooth hoặc chạm NFC.
- Chia mật khẩu sao lưu thành nhiều mảnh, cần đủ số mảnh mới ghép lại được.
- Phiếu khôi phục khẩn cấp để in ra giấy.

### Bảo vệ

- Kho dữ liệu mã hoá AES-256-GCM.
- Khoá ứng dụng bằng mật khẩu, vân tay, khuôn mặt hoặc mã PIN của máy.
- Che mã khi có người nhìn, tự xoá mã khỏi bộ nhớ tạm, ẩn tài khoản riêng.
- Không quảng cáo, không thống kê, không báo lỗi tự động.

## So với cách chỉ dùng một điện thoại

| | Một điện thoại, không sao lưu | HiTechCloud 2FA đã bật sao lưu và ghép máy |
| --- | --- | --- |
| Mất điện thoại | Thiết lập lại từng dịch vụ | Lấy lại từ máy kia hoặc từ tệp sao lưu |
| Đăng nhập trên máy tính | Đọc số trên điện thoại rồi gõ | Chép mã trên máy tính hoặc để trình duyệt điền |
| Nhờ người khác đăng nhập giúp | Đọc mã qua điện thoại, hoặc đưa luôn khoá | Cho mượn mã trong 5 đến 60 phút |

Việc sao lưu và ghép máy đều phải do bạn bật. Mới cài xong thì ứng dụng chỉ giữ mã trên máy đó.

## Giới hạn cần biết trước

- **Chưa có bên thứ ba kiểm định bảo mật.** Mã nguồn do nhóm phát triển tự rà soát.
- **Bluetooth và NFC mới kiểm thử bằng thiết bị giả lập**, chưa thử hết trên máy thật.
- **Phần chống máy tính lượng tử (ML-KEM-768)** do nhóm tự viết bằng Dart, đã đối chiếu với bộ số mẫu của NIST, chưa được kiểm định độc lập.
- **Bản Windows và macOS chưa có chữ ký số**, nên hệ điều hành cảnh báo khi mở lần đầu. Tệp cho iPhone chưa ký, bạn phải ký bằng chứng chỉ Apple trước khi cài.
- **Bản HarmonyOS** chưa từng được biên dịch hay chạy trên máy thật.
- **iPhone không dùng được NFC** trong ứng dụng. Máy Linux quét được mã của máy khác qua Bluetooth, nhưng máy khác không tìm thấy nó.
- **Google Drive, OneDrive, Dropbox** chỉ dùng được khi bản dựng có mã đăng ký với nhà cung cấp. Không có thì ứng dụng ghi "Chưa khả dụng trong bản này".
- **Chưa có** trên các chợ ứng dụng và chợ tiện ích. Chưa có passkey và ứng dụng đồng hồ.
- **Quên mật khẩu sao lưu thì không ai lấy lại được**, kể cả HiTechCloud.

## Tải về

Tệp cài nằm ở [trang phát hành trên GitHub](https://github.com/hitechcloudvn/2fa/releases). Cách cài từng hệ điều hành ở [Hướng dẫn sử dụng](HUONG-DAN-SU-DUNG.md#cài-đặt).

## Giấy phép

MITNC-1.0. Giấy phép này giống MIT, cho dùng, sửa, phân phối và bán lại khi giữ nguyên thông báo bản quyền, trừ bên bị loại trừ ghi trong tệp [LICENSE](../../LICENSE). Đây là mã nguồn công khai, không phải mã nguồn mở theo định nghĩa của OSI.

## Đọc tiếp

- [Hướng dẫn sử dụng](HUONG-DAN-SU-DUNG.md): cài đặt, từng màn hình, xử lý trục trặc.
- [Tài liệu kỹ thuật](KY-THUAT.md): kiến trúc, bảo mật, dựng và phát hành.
- Liên hệ: [hitechcloud.vn](https://hitechcloud.vn), [support.hitechcloud.vn](https://support.hitechcloud.vn).
