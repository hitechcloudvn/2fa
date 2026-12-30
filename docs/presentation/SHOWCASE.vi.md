<p align="center"><img src="images/banner-vi.png" alt="HiTechCloud 2FA"></p>

# Showcase: HiTechCloud 2FA

[English](SHOWCASE.md) · **Tiếng Việt** · [Về README](../../README.vi.md)

Mã xác thực hai lớp nằm trên máy của bạn, được mã hoá, tự đồng bộ mà không cần tài khoản.

Tải về: [PowerPoint](2fa-vi.pptx) · [PDF](2fa-vi.pdf)

Bộ tài liệu 1.6.0: [catalog](2fa-catalog-vi.pdf) · bài trình bày đầy đủ [PowerPoint](2fa-day-du-vi.pptx), [PDF](2fa-day-du-vi.pdf) · [sổ tay kỹ thuật](2fa-so-tay-ky-thuat-vi.pdf) · [mục lục](../vi/README.md)

## Vì sao cần thêm một ứng dụng 2FA

| Trước đây | Với dự án này |
| --- | --- |
| Mất điện thoại là mất hết mã | Máy thứ hai đã ghép hoặc bản sao lưu mã hoá vẫn còn đủ |
| Đồng bộ thường phải gửi mã vào tài khoản của nhà cung cấp | Đồng bộ qua mạng nội bộ, máy chủ hoặc kho của bạn, luôn mã hoá |
| Chuyển từ ứng dụng khác sang phải nhập tay | Nhập được từ Google Authenticator, Aegis, 2FAS, Ente Auth, Bitwarden, KeePass… và xuất ngược lại được |

## Dùng được những gì

<img src="images/features-vi.png" alt="Năm loại mã; Ghép máy bằng QR; Ba cách đồng bộ; Tự sao lưu; Chia mảnh khôi phục; Khoá ứng dụng">

Có từ 1.6.0:

- Ghép máy qua Bluetooth khi không có mạng, chạm NFC trên Android
- Khoá phiên ghép máy có thêm ML-KEM-768, chống máy tính lượng tử
- Ba kiểu danh sách, nhãn có màu, màu nhấn tự chọn, tìm nhanh bằng Ctrl K
- Xuất sang 2FAS, Bitwarden, Stratum, andOTP; xem trước bản sao lưu; phiếu khôi phục khẩn cấp
- Biểu tượng cho 634 dịch vụ, danh bạ 205 dịch vụ

## Hình ảnh thực tế

**Danh sách mã, kèm mã kế tiếp**

<img src="../../docs/images/danh-sach.png" alt="Danh sách mã, kèm mã kế tiếp">

**Kiểu lưới ô, nền tối**

<img src="../../docs/images/luoi.png" alt="Kiểu lưới ô, nền tối">

**Kết nối thiết bị bằng QR hoặc mã gõ tay**

<img src="../../docs/images/ket-noi.png" alt="Kết nối thiết bị bằng QR hoặc mã gõ tay">

**So sáu chữ số trước khi đồng ý**

<img src="../../docs/images/so-ma.png" alt="So sáu chữ số trước khi đồng ý">

**Kiểm tra bảo mật kho mã**

<img src="../../docs/images/kiem-tra.png" alt="Kiểm tra bảo mật kho mã">

**Bản máy tính, giao diện tối**

<img src="../../docs/images/may-tinh.png" alt="Bản máy tính, giao diện tối">

## Hai máy ghép với nhau ra sao

<img src="images/flow-vi.png" alt="Máy mời hiện mã QR → Máy mới kết nối → Hai bên so 6 chữ số → Cả hai cùng đồng ý">

## Bố cục mã nguồn

| Thành phần | Nhiệm vụ |
| --- | --- |
| packages/authcore | Lõi thuần Dart: sinh mã, nhập xuất, mã hoá, ghép nối, đồng bộ |
| packages/relay | Máy chủ kết nối; ứng dụng cũng nhúng nó để hai máy gặp nhau trong mạng nội bộ |
| lib/src/data | Kho dữ liệu, cài đặt, sao lưu, đồng bộ |
| lib/src/platform | Phần phụ thuộc hệ điều hành |
| lib/src/ui | Các màn hình |
| ohos | Phần HarmonyOS, đã viết nhưng chưa từng biên dịch |

## Bắt đầu dùng

1. Tải bản dựng ở Releases và đối chiếu với SHA256SUMS
2. Quét mã QR để thêm tài khoản, hoặc nhập từ ứng dụng cũ
3. Đặt mật khẩu ứng dụng và bật sao lưu
4. Ghép máy thứ hai ở màn hình Thiết bị

```bash
# run from source (Flutter 3.47)
flutter pub get
flutter run

# tests: app, then core library
flutter test test
(cd packages/authcore && dart test)

# optional relay for syncing over the Internet
docker build -t hitechcloud-2fa-relay packages/relay
```

## Cần biết trước khi tin dùng

- **Chưa có kiểm định độc lập.** Mã nguồn do nhóm phát triển tự rà soát, chưa có bên thứ ba nào kiểm định.
- **Bản máy tính chưa ký số.** Windows sẽ hỏi lại khi mở; macOS phải cho phép trong Cài đặt hệ thống vì chưa công chứng.
- **iOS, HarmonyOS cần làm thêm.** Tệp iOS chưa ký, phải ký bằng tài khoản Apple của bạn. Mã HarmonyOS chưa từng biên dịch thử.
- **Bluetooth và NFC chưa thử hết trên máy thật.** Hai phần này mới kiểm thử bằng thiết bị giả lập. iPhone không dùng được NFC, máy khác không tìm thấy máy Linux qua Bluetooth.
- **ML-KEM do nhóm tự viết.** Đã đối chiếu với bộ số mẫu của NIST, chưa có kiểm định độc lập.
- **Kho đám mây cần mã đăng ký.** Google Drive, OneDrive, Dropbox chỉ dùng được khi bản dựng có mã của từng nhà cung cấp.
- **Mã sáu số vẫn bị lừa lấy được.** Trang giả có thể lừa bạn gõ mã. Dịch vụ nào có passkey thì nên dùng passkey.

## Xem trước bài giới thiệu

[<img src="images/deck-vi.png" alt="Xem trước bài giới thiệu">](2fa-vi.pdf)
