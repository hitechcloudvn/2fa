# Bảo mật

Tài liệu này mô tả ứng dụng bảo vệ dữ liệu ra sao và **không** bảo vệ được trước điều gì. Báo lỗi bảo mật qua mục Security của kho mã trên GitHub, xin đừng mở issue công khai.

Mã nguồn do nhóm phát triển tự rà soát. Chưa có bên thứ ba nào kiểm định độc lập.

## Dữ liệu trên máy

- Kho là một tệp mã hoá AES-256-GCM bằng khoá ngẫu nhiên 256 bit.
- Không đặt mật khẩu: khoá nằm trong kho khoá của hệ điều hành (Keystore, Keychain, Credential Manager, libsecret).
- Đặt mật khẩu: khoá được bọc bằng khoá suy từ mật khẩu qua Argon2id (64 MiB, 2 vòng), và bản trong kho khoá của hệ điều hành bị gỡ đi.
- Tên tài khoản, nhãn, ghi chú, mật khẩu đồng bộ và nhật ký đều nằm trong phần mã hoá. Tuỳ chọn hiển thị nằm ngoài.

- **iPhone cài từ tệp IPA tự ký:** các ứng dụng ký cùng một chứng chỉ có thể dùng chung vùng Keychain. Khoá của kho nằm trong ngăn mang tên gói nên không bị ghi đè nhầm, nhưng ứng dụng xấu ký cùng chứng chỉ vẫn đọc được. Đặt mật khẩu ứng dụng để khoá không nằm ở đó.

## Tên tài khoản hiện ngoài ứng dụng

- **Màn hình chính của điện thoại:** chỉ khi bạn bật **Lấy mã từ màn hình chính**. Tên và mã số nội bộ của tối đa tám tài khoản nằm ngoài kho mã hoá, trong vùng riêng của ứng dụng, và vẫn hiện khi ứng dụng đang khoá. Khoá bí mật và mã không nằm ở đó: chạm vào là mở ứng dụng và phải mở khoá. Tắt đi là xoá ngay.
- **Khay Windows, Linux và thanh menu Mac:** chỉ có tên khi ứng dụng đang mở khoá.
- Tài khoản ẩn không hiện ở cả hai nơi.
- **Ảnh chia sẻ sang trên Android** luôn qua bước xem lại rồi mới thêm.

## Tệp sao lưu và kho đồng bộ

Dùng chung định dạng `.htc2fa`: AES-256-GCM, khoá suy từ mật khẩu sao lưu qua Argon2id với muối ngẫu nhiên: 64 MiB, 3 vòng cho tệp sao lưu và tệp xuất (bản trước 1.6.0 là 2 vòng), 64 MiB, 2 vòng cho tệp trong kho đồng bộ. Nơi lưu trữ chỉ thấy dữ liệu đã mã hoá, cỡ tệp và lúc thay đổi.

Đồng bộ qua máy chủ kết nối hoặc trạm trên máy tính thì bọc thêm một lớp bằng khoá nhóm ngẫu nhiên 256 bit, chỉ các máy đã ghép mới có. Nhờ vậy người giữ máy chủ hoặc nghe lén mạng không có gì để dò mật khẩu sao lưu, kể cả khi mật khẩu yếu.

## Ghép hai máy

```mermaid
sequenceDiagram
    participant A as Máy mời
    participant H as Hộp thư (Wi-Fi, Bluetooth hoặc máy chủ)
    participant B as Máy mới
    A->>A: Tạo cặp khoá X25519 và ML-KEM-768 dùng một lần
    A-->>B: Mã QR: khoá công khai, khoá chung, địa chỉ
    B->>H: Khoá công khai của B và tên máy (mã hoá)
    H->>A: Chuyển tiếp
    Note over A,B: Hai máy cùng tính ra sáu chữ số
    A->>H: Người dùng đồng ý, gửi dữ liệu (mã hoá)
    H->>B: Chuyển tiếp
    B->>H: Người dùng đồng ý, gửi lại dữ liệu (mã hoá)
```

- Khoá phiên suy từ X25519 và khoá chung qua HKDF-SHA256, mỗi chiều một khoá, dữ liệu mã hoá AES-256-GCM.
- **Chống máy tính lượng tử:** hai máy từ 1.6.0 trộn thêm khoá ML-KEM-768 (FIPS 203) vào khoá phiên. Mã QR mang dấu băm của khoá ML-KEM nên không tráo được. Kẻ ghi lại đường truyền phải phá được **cả** X25519 lẫn ML-KEM. Gõ mã tay thì hai máy vẫn trộn ML-KEM, nhưng khoá công khai lấy từ hộp thư nên chỉ an toàn bằng mã gõ tay, xem dưới. Máy kia dùng bản cũ thì chỉ có X25519 và khoá chung, màn hình ghép nói rõ điều đó. Phần ML-KEM do nhóm tự viết bằng Dart, đối chiếu với bộ số mẫu của NIST, chưa có bên thứ ba kiểm định và không chống được đo thời gian trên chính máy.
- Khoá công khai của máy mời nằm trong mã QR nên người đứng giữa không thay được.
- Sáu chữ số tính từ khoá phiên. Ai chụp trộm mã QR rồi kết nối trước thì hai màn hình sẽ khác nhau.
- Mỗi lời mời nhận đúng một máy và hết hạn sau 5 phút. Gói tin bị xoá khỏi hộp thư ngay khi đọc.
- Cả hai máy đều đòi mở khoá lại trước khi ghép, và đều phải bấm đồng ý.
- Máy nhận chỉ chấp nhận cấu hình đồng bộ dùng HTTPS, hoặc HTTP với địa chỉ mạng nội bộ.

**Mã gõ tay** có 10 ký tự bí mật, tức 50 bit, cộng 4 ký tự chỉ địa chỉ trong mạng nội bộ. Mã đi qua Argon2id (64 MiB, 2 vòng) để ra khoá chung, nên không dò kịp trong 5 phút. Mã QR an toàn hơn vì mang thẳng khoá công khai của máy mời: người vừa biết mã gõ tay vừa điều khiển được đường mạng có thể đứng giữa. Nên ưu tiên quét QR, và không đọc mã qua điện thoại cho người lạ.

### Bluetooth và NFC

- Bluetooth chỉ là đường vận chuyển, dùng khi không có mạng. Nội dung đi qua vẫn mã hoá đầu cuối như trên, nên không dựa vào mã hoá của Bluetooth. Máy chỉ phát sóng khi trang ghép đang mở.
- Chạm NFC chỉ đưa lời mời sang máy kia thay cho quét QR. Máy kia hỏi trước khi kết nối, và hai bên vẫn so sáu số. Trang web không mở được lời mời loại này.
- **Thẻ NFC không mã hoá:** ai chạm vào thẻ cũng đọc được. Vì vậy ứng dụng chỉ ghi mảnh khôi phục, là thứ vô dụng khi đứng một mình.

## Chia mảnh khôi phục

Shamir trên GF(256), hệ số ngẫu nhiên cho từng byte. Thiếu một mảnh thì không biết thêm gì về mật khẩu. Mật khẩu được độn theo khối 32 byte trước khi chia, nên mảnh chỉ để lộ độ dài làm tròn theo khối. Mỗi mảnh có mã kiểm tra để phát hiện gõ sai.

## Tiện ích trình duyệt

- Ứng dụng mở cổng trên `127.0.0.1`, máy khác không gọi vào được. Yêu cầu có `Origin` là trang web hoặc `Host` lạ bị từ chối.
- Kết nối bằng mã 80 bit, dùng một lần, hết hạn sau 5 phút hoặc sau 20 lần sai. Hai bên suy khoá tạm bằng HKDF-SHA256 rồi ứng dụng trao khoá riêng 256 bit cho trình duyệt đó.
- Mọi câu hỏi và trả lời mã hoá AES-256-GCM, có số dùng một lần và giờ gửi để chặn phát lại.
- Trình duyệt nhận tên tài khoản và từng mã, không có lệnh nào trả về khoá bí mật.
- Alt Shift F và mục chuột phải chỉ điền khi địa chỉ trang khớp đúng một tài khoản. Trang lạ thì mở bảng để bạn đọc địa chỉ.
- Khoá của trình duyệt nằm trong hồ sơ trình duyệt, không có thêm lớp bảo vệ. Ai đọc được hồ sơ đó và chạy được chương trình trên máy thì xin được mã khi ứng dụng đang mở khoá. Bật **Hỏi trước khi gửi mã** để chặn.

- Thêm tài khoản từ trang web: tiện ích chụp phần đang hiện của trang khi bạn bấm, mã hoá rồi gửi cho ứng dụng. Ứng dụng tìm mã QR, bỏ ảnh đi, và hỏi bạn trước khi thêm.

## Máy tính: chạy nền và cập nhật

- Khoá màn hình hoặc cho máy ngủ thì ứng dụng khoá ngay, kể cả khi đang nằm ở khay. Tắt được trong Cài đặt, phải mở khoá lại mới tắt.
- Chạy nền không làm mất giờ tự khoá: hết giờ là khoá.
- Quét mã trên màn hình chỉ chụp khi bạn bấm, ảnh nằm trong bộ nhớ và bỏ đi ngay sau khi tìm. Trên Linux, hệ thống có thể ghi ảnh ra tệp, ứng dụng xoá tệp đó ngay khi đọc xong.
- Cập nhật trên Windows tải bộ cài và `SHA256SUMS` từ trang phát hành trên GitHub, sai mã kiểm tra thì xoá tệp và không chạy. Bộ cài chưa có chữ ký số, nên lớp bảo vệ ở đây là HTTPS và tài khoản GitHub của HiTechCloud: ai chiếm được trang phát hành thì thay được cả hai tệp.

## Cho mượn mã

Danh sách mã là chữ thường, ai có nó đều đăng nhập được trong khoảng thời gian đã chọn nếu biết cả mật khẩu của dịch vụ. Từ các mã đó không tính ngược ra khoá được.

## Mạng

Ứng dụng chỉ dùng mạng khi bạn ghép máy, bật đồng bộ, bấm chỉnh giờ, bấm xem và tải bản mới (hỏi GitHub, không kèm dữ liệu nào của bạn), hoặc bấm tra mật khẩu đã lộ. Lần tra đó chỉ gửi 5 ký tự đầu của mã băm SHA-1 tới Have I Been Pwned, không gửi mật khẩu. Không có thống kê, quảng cáo hay báo lỗi tự động.

| Cổng | Khi nào mở | Phục vụ gì |
| --- | --- | --- |
| 47262 đến 47271 | Lúc đang hiện mã ghép máy, tối đa 5 phút | Hộp thư tạm, chỉ nằm trong bộ nhớ |
| 47261 | Khi máy tính làm trạm đồng bộ và ứng dụng đang mở | Đúng một kho của bạn, đã mã hoá hai lớp. Không nhận gói ghép nối |
| 47280 đến 47284, chỉ trong máy | Khi đã kết nối tiện ích trình duyệt | Tên tài khoản và từng mã, đã mã hoá |

Trong mạng nội bộ, hai máy nói chuyện bằng HTTP nhưng nội dung đã mã hoá đầu cuối. Người cùng mạng nghe lén được mật mã truy cập của trạm: họ có thể phá hoặc ghi đè tệp trên trạm, làm đồng bộ báo lỗi, nhưng không đọc và không giả được dữ liệu. Dùng mạng không tin cậy thì nên chọn máy chủ kết nối qua HTTPS.

## Không bảo vệ được trước

- **Máy đã bị chiếm quyền root hoặc nhiễm mã độc.** Mở bằng vân tay là bước hỏi của ứng dụng, chưa gắn với phần cứng. Cần mức cao nhất thì đặt mật khẩu ứng dụng và tắt mở bằng khoá của máy.
- **Trang web giả lừa bạn gõ mã.** Đây là giới hạn của mọi mã sáu số. Dịch vụ nào có passkey thì nên dùng.
- **Mật khẩu sao lưu yếu** khi tệp sao lưu hoặc kho đám mây lọt ra ngoài.
- **Xoá kho từ xa.** Máy đã mất thì không xoá từ máy khác được.
- **Đếm số lần nhập sai** nằm trong tệp tuỳ chọn. Người chép được tệp ra ngoài sẽ không bị giới hạn này, khi đó chỉ còn Argon2id và độ mạnh của mật khẩu.
