# Bảo mật

Tài liệu này mô tả ứng dụng bảo vệ dữ liệu ra sao và **không** bảo vệ được trước điều gì. Báo lỗi bảo mật qua mục Security của kho mã trên GitHub, xin đừng mở issue công khai.

Mã nguồn do nhóm phát triển tự rà soát. Chưa có bên thứ ba nào kiểm định độc lập.

## Dữ liệu trên máy

- Kho là một tệp mã hoá AES-256-GCM bằng khoá ngẫu nhiên 256 bit.
- Không đặt mật khẩu: khoá nằm trong kho khoá của hệ điều hành (Keystore, Keychain, Credential Manager, libsecret).
- Đặt mật khẩu: khoá được bọc bằng khoá suy từ mật khẩu qua Argon2id (64 MiB, 2 vòng), và bản trong kho khoá của hệ điều hành bị gỡ đi.
- Tên tài khoản, nhãn, ghi chú, mật khẩu đồng bộ và nhật ký đều nằm trong phần mã hoá. Tuỳ chọn hiển thị nằm ngoài.

## Tệp sao lưu và kho đồng bộ

Dùng chung định dạng `.htc2fa`: AES-256-GCM, khoá suy từ mật khẩu sao lưu qua Argon2id với muối ngẫu nhiên. Nơi lưu trữ chỉ thấy dữ liệu đã mã hoá, cỡ tệp và lúc thay đổi.

Đồng bộ qua máy chủ kết nối hoặc trạm trên máy tính thì bọc thêm một lớp bằng khoá nhóm ngẫu nhiên 256 bit, chỉ các máy đã ghép mới có. Nhờ vậy người giữ máy chủ hoặc nghe lén mạng không có gì để dò mật khẩu sao lưu, kể cả khi mật khẩu yếu.

## Ghép hai máy

```mermaid
sequenceDiagram
    participant A as Máy mời
    participant H as Hộp thư (Wi-Fi hoặc máy chủ)
    participant B as Máy mới
    A->>A: Tạo cặp khoá X25519 dùng một lần
    A-->>B: Mã QR: khoá công khai, khoá chung, địa chỉ
    B->>H: Khoá công khai của B và tên máy (mã hoá)
    H->>A: Chuyển tiếp
    Note over A,B: Hai máy cùng tính ra sáu chữ số
    A->>H: Người dùng đồng ý, gửi dữ liệu (mã hoá)
    H->>B: Chuyển tiếp
    B->>H: Người dùng đồng ý, gửi lại dữ liệu (mã hoá)
```

- Khoá phiên suy từ X25519 và khoá chung qua HKDF-SHA256, mỗi chiều một khoá, dữ liệu mã hoá AES-256-GCM.
- Khoá công khai của máy mời nằm trong mã QR nên người đứng giữa không thay được.
- Sáu chữ số tính từ khoá phiên. Ai chụp trộm mã QR rồi kết nối trước thì hai màn hình sẽ khác nhau.
- Mỗi lời mời nhận đúng một máy và hết hạn sau 5 phút. Gói tin bị xoá khỏi hộp thư ngay khi đọc.
- Cả hai máy đều đòi mở khoá lại trước khi ghép, và đều phải bấm đồng ý.
- Máy nhận chỉ chấp nhận cấu hình đồng bộ dùng HTTPS, hoặc HTTP với địa chỉ mạng nội bộ.

**Mã gõ tay** có 10 ký tự bí mật, tức 50 bit, cộng 4 ký tự chỉ địa chỉ trong mạng nội bộ. Mã đi qua Argon2id (64 MiB, 2 vòng) để ra khoá chung, nên không dò kịp trong 5 phút. Mã QR an toàn hơn vì mang thẳng khoá công khai của máy mời: người vừa biết mã gõ tay vừa điều khiển được đường mạng có thể đứng giữa. Nên ưu tiên quét QR, và không đọc mã qua điện thoại cho người lạ.

## Chia mảnh khôi phục

Shamir trên GF(256), hệ số ngẫu nhiên cho từng byte. Thiếu một mảnh thì không biết thêm gì về mật khẩu. Mật khẩu được độn theo khối 32 byte trước khi chia, nên mảnh chỉ để lộ độ dài làm tròn theo khối. Mỗi mảnh có mã kiểm tra để phát hiện gõ sai.

## Mạng

Ứng dụng chỉ dùng mạng khi bạn ghép máy, bật đồng bộ hoặc bấm chỉnh giờ. Không có thống kê, quảng cáo hay báo lỗi tự động.

| Cổng | Khi nào mở | Phục vụ gì |
| --- | --- | --- |
| 47262 đến 47271 | Lúc đang hiện mã ghép máy, tối đa 5 phút | Hộp thư tạm, chỉ nằm trong bộ nhớ |
| 47261 | Khi máy tính làm trạm đồng bộ và ứng dụng đang mở | Đúng một kho của bạn, đã mã hoá hai lớp |

Trong mạng nội bộ, hai máy nói chuyện bằng HTTP nhưng nội dung đã mã hoá đầu cuối. Người cùng mạng nghe lén được mật mã truy cập của trạm: họ có thể phá hoặc ghi đè tệp trên trạm, làm đồng bộ báo lỗi, nhưng không đọc và không giả được dữ liệu. Dùng mạng không tin cậy thì nên chọn máy chủ kết nối qua HTTPS.

## Không bảo vệ được trước

- **Máy đã bị chiếm quyền root hoặc nhiễm mã độc.** Mở bằng vân tay là bước hỏi của ứng dụng, chưa gắn với phần cứng. Cần mức cao nhất thì đặt mật khẩu ứng dụng và tắt mở bằng khoá của máy.
- **Trang web giả lừa bạn gõ mã.** Đây là giới hạn của mọi mã sáu số. Dịch vụ nào có passkey thì nên dùng.
- **Mật khẩu sao lưu yếu** khi tệp sao lưu hoặc kho đám mây lọt ra ngoài.
- **Xoá kho từ xa.** Máy đã mất thì không xoá từ máy khác được.
- **Đếm số lần nhập sai** nằm trong tệp tuỳ chọn. Người chép được tệp ra ngoài sẽ không bị giới hạn này, khi đó chỉ còn Argon2id và độ mạnh của mật khẩu.
