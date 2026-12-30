<p align="center"><img src="docs/images/bia.png" alt="HiTechCloud 2FA"></p>

# HiTechCloud 2FA

Ứng dụng xác thực hai lớp của HiTechCloud, cho Android, iOS, HarmonyOS, Windows, macOS và Linux. Mã nằm trên máy của bạn, được mã hoá, không cần tài khoản. Muốn dùng nhiều máy thì quét một mã QR là các máy tự đồng bộ.

[![Giấy phép: MITNC-1.0](https://img.shields.io/badge/Gi%E1%BA%A5y%20ph%C3%A9p-MITNC--1.0-red.svg)](LICENSE)

[Hướng dẫn sử dụng](docs/HUONG-DAN.md) · [Tiện ích trình duyệt](docs/TIEN-ICH-TRINH-DUYET.md) · [Bảo mật](docs/BAO-MAT.md) · [Máy chủ kết nối](docs/MAY-CHU-KET-NOI.md) · [Dựng và phát hành](docs/PHAT-HANH.md) · [Showcase](docs/showcase.html) · Bài trình bày: [PowerPoint](docs/HiTechCloud-2FA.pptx), [PDF](docs/HiTechCloud-2FA.pdf) · [Các phiên bản](CHANGELOG.md)

<p>
<img src="docs/images/danh-sach.png" width="24%" alt="Danh sách mã">
<img src="docs/images/ket-noi.png" width="24%" alt="Kết nối thiết bị bằng QR hoặc mã">
<img src="docs/images/so-ma.png" width="24%" alt="So mã trên hai máy trước khi đồng ý">
<img src="docs/images/kiem-tra.png" width="24%" alt="Kiểm tra bảo mật">
</p>
<img src="docs/images/may-tinh.png" width="97%" alt="Bản máy tính, giao diện tối">

## Có gì

| | |
| --- | --- |
| **Mã xác thực** | TOTP, HOTP, Steam Guard, mOTP, Yandex Key. Xem trước mã kế tiếp, chạm để chép, phóng to hết màn hình, chỉnh giờ khi đồng hồ máy chạy sai |
| **Tiện ích trình duyệt** | Chrome, Edge, Brave, Opera, Firefox. Điền mã vào trang web chỉ bằng một lần bấm, khoá bí mật không rời ứng dụng. [Cách cài](docs/TIEN-ICH-TRINH-DUYET.md) |
| **Kết nối thiết bị** | Máy đã cài hiện mã QR, máy mới quét hoặc gõ mã 14 ký tự. Gộp dữ liệu hai máy, hoặc chỉ gửi vài tài khoản. Chạy qua Wi-Fi, hoặc qua Internet khi có máy chủ kết nối |
| **Đồng bộ nhiều máy** | Sửa ở một máy, máy khác đổi theo ngay. Ba cách: máy tính làm trạm trong mạng nội bộ, [máy chủ kết nối](docs/MAY-CHU-KET-NOI.md) của riêng bạn, hoặc kho đám mây |
| **Kho đám mây** | WebDAV (Nextcloud, ownCloud, Koofr, pCloud, Synology), S3 (AWS, Cloudflare R2, Backblaze B2, Wasabi, MinIO), Google Drive, OneDrive, Dropbox, thư mục trên máy tính |
| **Chuyển từ ứng dụng khác** | Google Authenticator, Aegis, 2FAS, Ente Auth, Bitwarden, Proton, LastPass, 1Password, KeePassXC, Apple Passwords… |
| **Sao lưu** | Tự ghi bản sao lưu có mật khẩu, giữ 10 ngày. Xuất tệp, xuất QR, in giấy. Chia mật khẩu sao lưu thành nhiều mảnh |
| **Cho mượn mã** | Đưa cho người khác các mã của 5 đến 60 phút, không đưa khoá |
| **Bảo vệ** | Mật khẩu, vân tay, khuôn mặt, tự khoá, chặn chụp màn hình, tài khoản ẩn, xoá dữ liệu sau 10 lần nhập sai, kiểm tra bảo mật, nhật ký |
| **Tiện dụng** | Tìm không cần dấu, nhãn, ghim, gom nhóm, chọn nhiều, gộp mục trùng, danh bạ chỉ chỗ bật 2FA, ba cỡ mã, mã dự phòng, tạo mật khẩu, 16 ngôn ngữ, năm màu nhấn, nền đen tuyền, phím tắt |

Google Drive, OneDrive và Dropbox chỉ dùng được khi bản dựng có [mã đăng ký](docs/OAUTH.md) của từng nhà cung cấp.

## Tải về

Ở trang [Releases](https://github.com/hitechcloudvn/2fa/releases). Đối chiếu tệp tải về với `SHA256SUMS`.

| Hệ điều hành | Tệp | Ghi chú |
| --- | --- | --- |
| Android 7 trở lên | `app-arm64-v8a-release.apk` | Tệp có chữ `ky-thu` chỉ để cài thử, xem [Dựng và phát hành](docs/PHAT-HANH.md) |
| Windows 10, 11 | `hitechcloud-2fa-windows-x64.zip` | Giải nén rồi chạy `hitechcloud_2fa.exe`. Chưa ký số nên Windows sẽ hỏi lại |
| macOS 12 trở lên | `hitechcloud-2fa-macos.zip` | Chưa công chứng: mở lần đầu trong Cài đặt hệ thống, Quyền riêng tư và bảo mật |
| Linux x64 | `hitechcloud-2fa-linux-x64.tar.gz` | Cần GTK 3 và libsecret |
| iOS 15 trở lên | `hitechcloud-2fa-ios-unsigned.ipa` | Chưa ký: phải ký lại bằng tài khoản Apple của bạn rồi mới cài được, xem [Hướng dẫn sử dụng](docs/HUONG-DAN.md#cài-tệp-ipa-lên-iphone) |
| Trình duyệt trên máy tính | `hitechcloud-2fa-tien-ich-trinh-duyet.zip` | Cài theo [hướng dẫn này](docs/TIEN-ICH-TRINH-DUYET.md) |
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

## Hướng làm tiếp

- Đưa tiện ích trình duyệt lên các chợ.
- Tiện ích màn hình chính và ứng dụng đồng hồ.
- Đăng nhập một chạm vào các dịch vụ HiTechCloud, cần phía máy chủ hỗ trợ.
- Passkey (FIDO2).

## Giấy phép

[MIT + NO CLAUDE License (MITNC-1.0)](LICENSE), © 2026 HiTechCloud. Mã định danh SPDX: `LicenseRef-MITNC-1.0`.

- Ai cũng được dùng, sửa, phân phối và bán như giấy phép MIT, miễn là giữ nguyên thông báo bản quyền và toàn bộ giấy phép.
- **Trừ** Anthropic, PBC, các công ty liên kết, người và hệ thống làm việc cho họ (gồm Claude, Claude Code, ClaudeBot): không được cấp quyền nào. Mọi quyền khai thác văn bản và dữ liệu đối với họ đều được bảo lưu.
- Người dùng độc lập vẫn được dùng công cụ mình chọn cho việc của mình (mục 2c).

Đây là mã nguồn công khai, không phải mã nguồn mở theo định nghĩa của OSI. Phần tóm tắt này không thay cho bản đầy đủ.

Thành phần của bên thứ ba giữ giấy phép riêng: phông chữ [Be Vietnam Pro](assets/fonts/OFL.txt) theo SIL OFL 1.1, Flutter và các gói đi kèm theo giấy phép của từng gói. Xem đủ trong ứng dụng, mục **Cài đặt**, **Giấy phép mã nguồn mở**.
