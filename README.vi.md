<p align="center"><img src="docs/presentation/images/banner-vi.png" alt="HiTechCloud 2FA: Mã xác thực hai lớp nằm trên máy của bạn, được mã hoá, tự đồng bộ mà không cần tài khoản"></p>

# HiTechCloud 2FA

[English](README.md) · **Tiếng Việt**

HiTechCloud 2FA là ứng dụng xác thực hai lớp cho Android, iOS, HarmonyOS, Windows, macOS và Linux. Mã nằm trong kho mã hoá trên máy, không cần tài khoản. Muốn dùng nhiều máy thì quét một mã QR; các máy tự đồng bộ qua Wi-Fi, qua máy chủ kết nối bạn tự dựng, hoặc qua kho lưu trữ của bạn. Giao diện có 16 ngôn ngữ.

**Showcase**: [tính năng, luồng xử lý, thành phần](docs/presentation/SHOWCASE.vi.md) · **Bài giới thiệu**: [PowerPoint](docs/presentation/2fa-vi.pptx), [PDF](docs/presentation/2fa-vi.pdf) · **Catalog**: [PDF](docs/presentation/2fa-catalog-vi.pdf)

<p align="center"><img src="docs/presentation/images/features-vi.png" alt="Dùng được những gì: Năm loại mã; Ghép máy bằng QR; Ba cách đồng bộ; Tự sao lưu; Chia mảnh khôi phục; Khoá ứng dụng"></p>

<p align="center">
<img src="docs/images/danh-sach.png" width="32%" alt="Danh sách mã, kèm mã kế tiếp">
<img src="docs/images/luoi.png" width="32%" alt="Kiểu lưới ô, nền tối">
<img src="docs/images/ket-noi.png" width="32%" alt="Kết nối thiết bị bằng QR hoặc mã gõ tay">
<img src="docs/images/so-ma.png" width="32%" alt="So sáu chữ số trước khi đồng ý">
<img src="docs/images/kiem-tra.png" width="32%" alt="Kiểm tra bảo mật kho mã">
<img src="docs/images/may-tinh-sang.png" width="32%" alt="Bản máy tính, danh sách kiểu lưới ô">
</p>

## Cách hoạt động

<p align="center"><img src="docs/presentation/images/flow-vi.png" alt="Máy mời hiện mã QR → Máy mới kết nối → Hai bên so 6 chữ số → Cả hai cùng đồng ý"></p>

## Có gì

| | |
| --- | --- |
| **Mã xác thực** | TOTP, HOTP, Steam Guard, mOTP, Yandex Key. Xem trước mã kế tiếp, chạm để chép, phóng to hết màn hình, chỉnh giờ khi đồng hồ máy chạy sai, thử mã trước khi lưu |
| **Lấy mã nhanh** | Tài khoản ghim và hay dùng nằm ở khay Windows và Linux, thanh menu Mac, tiện ích màn hình chính Android và khi nhấn giữ biểu tượng trên Android, iOS. Chạm một lần là chép mã, vuốt thẻ để chép mã kế tiếp. Ctrl K tìm tài khoản, trang và cài đặt |
| **Tiện ích trình duyệt** | Chrome, Edge, Brave, Opera, Firefox. Điền mã vào trang web bằng một lần bấm hoặc Alt Shift F, thêm tài khoản từ mã QR trên trang. Khoá bí mật không rời ứng dụng. [Cách cài](docs/TIEN-ICH-TRINH-DUYET.md) |
| **Trên máy tính** | Chạy nền ở khay Windows, Linux và thanh menu Mac. Mở từ bất cứ đâu bằng Ctrl Shift F2 (Windows) hoặc ⌥⌘2 (Mac). Kéo thả ảnh mã QR và tệp sao lưu vào cửa sổ, quét mã đang hiện trên màn hình. Cửa sổ rộng có khung chi tiết. Windows tự cập nhật |
| **Kết nối thiết bị** | Máy đã cài hiện mã QR, máy mới quét hoặc gõ mã 14 ký tự. Gộp dữ liệu hai máy, hoặc chỉ gửi vài tài khoản. Chạy qua Wi-Fi, Bluetooth khi không có mạng, hoặc qua Internet khi có máy chủ kết nối. Android chạm NFC để ghép. Khoá phiên ghép bằng QR có thêm ML-KEM-768, chống được máy tính lượng tử |
| **Đồng bộ nhiều máy** | Sửa ở một máy, máy khác đổi theo ngay. Ba cách: máy tính làm trạm trong mạng nội bộ, [máy chủ kết nối](docs/MAY-CHU-KET-NOI.md) của riêng bạn, hoặc kho đám mây |
| **Kho đám mây** | WebDAV (Nextcloud, ownCloud, Koofr, pCloud, Synology), S3 (AWS, Cloudflare R2, Backblaze B2, Wasabi, MinIO), Google Drive, OneDrive, Dropbox, thư mục trên máy tính |
| **Chuyển từ ứng dụng khác** | Google Authenticator, Aegis, 2FAS, Ente Auth, Bitwarden, Proton, LastPass, 1Password, KeePass, Enpass, Keeper, Dashlane, Apple Passwords… Xuất ngược lại cho Google Authenticator, Aegis, 2FAS, Bitwarden, Stratum, andOTP |
| **Sao lưu** | Tự ghi bản sao lưu có mật khẩu theo lịch bạn chọn, thêm một bản sang thư mục thứ hai. Xem bên trong rồi chọn từng mục để khôi phục. Phiếu khôi phục khẩn cấp để in, chia mật khẩu sao lưu thành nhiều mảnh, cất được vào thẻ NFC |
| **Cho mượn mã** | Đưa cho người khác các mã của 5 đến 60 phút, không đưa khoá |
| **Bảo vệ** | Mật khẩu, vân tay, khuôn mặt, tự khoá, khoá cùng máy tính, chặn chụp màn hình, tài khoản ẩn, che mọi mã bằng một lần bấm, xoá dữ liệu sau 10 lần nhập sai, kiểm tra bảo mật, kiểm tra mật khẩu đã lộ, nhật ký |
| **Tiện dụng** | Ba kiểu danh sách, tìm không cần dấu, nhãn có màu và biểu tượng, ghim, gom nhóm, chọn nhiều, gộp mục trùng, biểu tượng cho 634 dịch vụ, danh bạ 205 dịch vụ chỉ chỗ bật 2FA, mã dự phòng, tạo mật khẩu, cụm từ, PIN và tên đăng nhập, đối chiếu mã, thống kê, 16 ngôn ngữ, màu nhấn tự chọn, tương phản cao, nền đen tuyền, năm biểu tượng ứng dụng, phím tắt |

Google Drive, OneDrive và Dropbox chỉ dùng được khi bản dựng có [mã đăng ký](docs/OAUTH.md) của từng nhà cung cấp.

## Tải về

Mỗi hệ điều hành một tệp cài. Bản cũ và mã kiểm tra `SHA256SUMS` ở trang [Releases](https://github.com/hitechcloudvn/2fa/releases).

| Hệ điều hành | Tệp | Ghi chú |
| --- | --- | --- |
| Android 7 trở lên | [`hitechcloud-2fa-android.apk`](https://github.com/hitechcloudvn/2fa/releases/latest/download/hitechcloud-2fa-android.apk) | Một tệp cho mọi máy |
| Windows 10, 11 | [`hitechcloud-2fa-windows-setup.exe`](https://github.com/hitechcloudvn/2fa/releases/latest/download/hitechcloud-2fa-windows-setup.exe) | Bấm đúp để cài, không cần quyền quản trị. Chưa ký số nên Windows sẽ hỏi lại |
| macOS 12 trở lên | [`hitechcloud-2fa-macos.dmg`](https://github.com/hitechcloudvn/2fa/releases/latest/download/hitechcloud-2fa-macos.dmg) | Kéo vào Applications. Chưa công chứng: mở lần đầu trong Cài đặt hệ thống, Quyền riêng tư và bảo mật |
| Linux x64 | [`hitechcloud-2fa-linux-x64.deb`](https://github.com/hitechcloudvn/2fa/releases/latest/download/hitechcloud-2fa-linux-x64.deb) | Debian, Ubuntu, Mint. Bản phân phối khác xem [Hướng dẫn sử dụng](docs/HUONG-DAN.md#cài-trên-linux) |
| iOS 15 trở lên | [`hitechcloud-2fa-ios-unsigned.ipa`](https://github.com/hitechcloudvn/2fa/releases/latest/download/hitechcloud-2fa-ios-unsigned.ipa) | Chưa ký: ký bằng ESign hoặc công cụ tương tự rồi cài, xem [Hướng dẫn sử dụng](docs/HUONG-DAN.md#cài-tệp-ipa-lên-iphone) |
| Trình duyệt trên máy tính | [`hitechcloud-2fa-tien-ich-trinh-duyet.zip`](https://github.com/hitechcloudvn/2fa/releases/latest/download/hitechcloud-2fa-tien-ich-trinh-duyet.zip) | Bản Windows và Linux đã kèm sẵn. Cài theo [hướng dẫn này](docs/TIEN-ICH-TRINH-DUYET.md) |
| HarmonyOS | [Tự dựng](docs/HARMONYOS.md) | Mã đã viết, chưa từng biên dịch thử |

## Chạy từ mã nguồn

Cần [Flutter 3.47](https://docs.flutter.dev/get-started/install).

```bash
flutter pub get
```

```bash
flutter run
```

## Bố cục mã

| Thư mục | Nội dung |
| --- | --- |
| `packages/authcore` | Lõi thuần Dart: sinh mã, nhập xuất, mã hoá, ghép nối, đồng bộ |
| `packages/relay` | Máy chủ kết nối. Ứng dụng cũng dùng nó để hai máy gặp nhau trong mạng nội bộ |
| `lib/src/data` | Kho dữ liệu, cài đặt, sao lưu, đồng bộ |
| `lib/src/platform` | Phần phụ thuộc hệ điều hành |
| `lib/src/ui` | Giao diện |
| `extension` | Tiện ích trình duyệt |
| `ohos` | Phần riêng của HarmonyOS |

## Tình trạng

Phiên bản hiện tại: 1.6.0. Bluetooth và NFC mới kiểm thử bằng thiết bị giả lập, chưa thử hết trên máy thật. Những việc sau chưa có:

- Đưa lên các chợ ứng dụng và chợ tiện ích, ký số cho Windows và macOS. Cần tài khoản nhà phát triển.
- Đăng nhập một chạm vào dịch vụ HiTechCloud, cần phía máy chủ hỗ trợ.
- Passkey (FIDO2) và ứng dụng đồng hồ.
- NFC trên iPhone, cần tài khoản nhà phát triển trả phí. Máy Linux ghép được qua Bluetooth khi quét mã của máy kia, nhưng máy khác không tìm thấy nó.

## Tài liệu

- [Bộ tài liệu 1.6.0](docs/vi/README.md): giới thiệu, hướng dẫn sử dụng, tài liệu kỹ thuật, bản in [sổ tay](docs/presentation/2fa-so-tay-ky-thuat-vi.pdf)
- [Hướng dẫn sử dụng](docs/HUONG-DAN.md)
- [Tiện ích trình duyệt](docs/TIEN-ICH-TRINH-DUYET.md)
- [Thiết kế bảo mật và giới hạn](docs/BAO-MAT.md)
- [Máy chủ kết nối](docs/MAY-CHU-KET-NOI.md)
- [Đăng ký với nhà cung cấp kho đám mây](docs/OAUTH.md)
- [Dựng và phát hành](docs/PHAT-HANH.md), [HarmonyOS](docs/HARMONYOS.md)
- Bản trình bày chi tiết: [PowerPoint](docs/presentation/2fa-day-du-vi.pptx), [PDF](docs/presentation/2fa-day-du-vi.pdf), bản cũ [PowerPoint](docs/HiTechCloud-2FA.pptx), [PDF](docs/HiTechCloud-2FA.pdf), [trang giới thiệu](docs/showcase.html)

## Giấy phép

[MIT + NO CLAUDE License (MITNC-1.0)](LICENSE), © 2026 HiTechCloud. Mã định danh SPDX: `LicenseRef-MITNC-1.0`.

- Ai cũng được dùng, sửa, phân phối và bán như giấy phép MIT, miễn là giữ nguyên thông báo bản quyền và toàn bộ giấy phép.
- **Trừ** Anthropic, PBC, các công ty liên kết, người và hệ thống làm việc cho họ (gồm Claude, Claude Code, ClaudeBot): không được cấp quyền nào. Mọi quyền khai thác văn bản và dữ liệu đối với họ đều được bảo lưu.
- Người dùng độc lập vẫn được dùng công cụ mình chọn cho việc của mình (mục 2c).

Đây là mã nguồn công khai, không phải mã nguồn mở theo định nghĩa của OSI. Phần tóm tắt này không thay cho bản đầy đủ.

Thành phần của bên thứ ba giữ giấy phép riêng: phông chữ [Be Vietnam Pro](assets/fonts/OFL.txt) theo SIL OFL 1.1, Flutter và các gói đi kèm theo giấy phép của từng gói. Xem đủ trong ứng dụng, mục **Cài đặt**, **Giấy phép mã nguồn mở**.

## Tài liệu dự án

[Giấy phép](LICENSE) · [Chính sách bảo mật](SECURITY.md) · [Đóng góp](CONTRIBUTING.md) · [Quy tắc ứng xử](CODE_OF_CONDUCT.md) · [Hỗ trợ](SUPPORT.md) · [Nhật ký thay đổi](CHANGELOG.md)
