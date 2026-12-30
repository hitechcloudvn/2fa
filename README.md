# HiTechCloud 2FA

Ứng dụng xác thực hai lớp của HiTechCloud, cho Android, iOS, HarmonyOS, Windows, macOS và Linux. Mã nằm trên máy, được mã hoá, không cần tài khoản và không cần mạng.

<p>
<img src="docs/images/danh-sach.png" width="24%" alt="Danh sách mã">
<img src="docs/images/nhap.png" width="24%" alt="Nhập từ ứng dụng khác">
<img src="docs/images/xuat.png" width="24%" alt="Xuất và chuyển mã">
<img src="docs/images/cai-dat.png" width="24%" alt="Cài đặt">
</p>
<img src="docs/images/may-tinh.png" width="97%" alt="Bản máy tính, giao diện tối">

## Có gì

**Mã xác thực.** TOTP, HOTP, Steam Guard, mOTP và Yandex Key; SHA-1, SHA-256, SHA-512; 6 đến 8 chữ số. Xem trước mã kế tiếp, chạm để chép, tự xoá khỏi bộ nhớ tạm, phóng to hết màn hình, chọn cách chia nhóm số, chỉnh giờ khi đồng hồ của máy chạy sai.

**Thêm tài khoản.** Quét QR bằng camera, đọc QR từ ảnh hoặc từ ảnh chụp màn hình trong bộ nhớ tạm, gõ khoá, mở liên kết `otpauth://`.

**Sắp xếp.** Tìm kiếm không cần dấu, nhãn, ghim, chọn nhiều, kéo thả, thứ tự theo tên hoặc mức dùng, biểu tượng dịch vụ, thùng rác giữ 30 ngày.

**Mã dự phòng.** Cất mã dùng một lần của từng dịch vụ ngay cạnh tài khoản, chạm để chép và đánh dấu đã dùng.

**Bảo vệ.** Mật khẩu ứng dụng, vân tay, khuôn mặt hoặc mã PIN của máy, tự khoá, ẩn mã, chặn chụp màn hình trên Android và HarmonyOS. Trang kiểm tra bảo mật chỉ ra khoá yếu, tài khoản trùng, chỗ chưa sao lưu. Nhật ký ghi lại lần nhập sai mật khẩu và lần xuất mã.

**Sao lưu và đồng bộ.** Tự ghi bản sao lưu có mật khẩu, giữ 10 ngày, quay lại ngày nào cũng được. Đồng bộ nhiều máy qua Google Drive, OneDrive, Dropbox, WebDAV (Nextcloud, ownCloud, Koofr, pCloud, Synology…), S3 (AWS, Cloudflare R2, Backblaze B2, Wasabi, MinIO…) hoặc một thư mục trên máy tính.

16 ngôn ngữ: Việt, Anh, Trung giản thể và phồn thể, Nhật, Hàn, Thái, Indonesia, Hindi, Pháp, Đức, Tây Ban Nha, Bồ Đào Nha, Ý, Nga, Thổ Nhĩ Kỳ. Giao diện sáng, tối, đen tuyền, năm màu nhấn, danh sách gọn, bố cục riêng cho màn hình rộng, phím tắt trên máy tính.

## Chuyển từ ứng dụng khác

| Từ | Cách nhập |
| --- | --- |
| Google Authenticator | Quét mã QR "Chuyển mã", gồm cả lô nhiều mã QR |
| Aegis, 2FAS, Ente Auth, Bitwarden, andOTP | Tệp xuất, có hoặc không có mật khẩu |
| Proton, LastPass, Stratum, FreeOTP+, Raivo | Tệp xuất không mật khẩu |
| Apple Passwords, 1Password, KeePassXC | Tệp CSV, chỉ lấy cột mã 2FA |
| Ứng dụng khác | Danh sách `otpauth://` |
| Microsoft Authenticator, Authy | Hai ứng dụng này **không cho xuất mã**. Ứng dụng hướng dẫn thiết lập lại từng tài khoản |

Chiều ngược lại: xuất mã QR cho Google Authenticator, tệp Aegis JSON, danh sách `otpauth://`, bản HTML để in ra giấy.

Đăng nhập kiểu "chấp thuận thông báo" của Microsoft dùng giao thức riêng của Microsoft, ứng dụng này không hỗ trợ. Tài khoản Microsoft vẫn dùng được với mã 6 số.

## Gỡ cài đặt thì mã có mất không

Có, nếu chưa sao lưu. Vì vậy ứng dụng nhắc bật sao lưu ngay từ tài khoản đầu tiên.

- **Android:** bản sao lưu đã mã hoá đi theo bản sao lưu của hệ điều hành, nếu máy có bật. Cài lại, ứng dụng mời khôi phục và hỏi mật khẩu.
- **Mọi hệ điều hành:** xuất tệp `.htc2fa`, hoặc bật đồng bộ. Trên máy mới, chọn "Khôi phục từ tệp sao lưu" hoặc kết nối lại kho đồng bộ.

Mật khẩu sao lưu không khôi phục được. HiTechCloud không giữ bản sao nào.

## Dữ liệu được giữ thế nào

- Kho mã hoá bằng AES-256-GCM với khoá ngẫu nhiên 256 bit. Khoá này nằm trong kho khoá của hệ điều hành. Đặt mật khẩu ứng dụng thì khoá được bọc bằng mật khẩu, qua Argon2id (64 MiB).
- Mở bằng vân tay hoặc khuôn mặt là bước hỏi của ứng dụng, chưa gắn với phần cứng: người có quyền root trên máy có thể vượt qua. Cần mức cao nhất thì đặt mật khẩu ứng dụng và tắt mở bằng khoá của máy.
- Tệp sao lưu và tệp đồng bộ dùng cùng định dạng, mã hoá trên máy trước khi ghi hoặc gửi. Nơi lưu trữ chỉ thấy dữ liệu đã mã hoá.
- Hai máy cùng sửa thì gộp theo từng tài khoản, bản sửa sau thắng. Xoá ở máy này không bị máy khác đưa trở lại.
- Ứng dụng chỉ dùng mạng khi bạn bật đồng bộ hoặc bấm chỉnh giờ. Không có thống kê hay quảng cáo.

## Dựng

Cần [Flutter 3.47](https://docs.flutter.dev/get-started/install).

```bash
flutter pub get
```

```bash
flutter run
```

Bản phát hành:

| Hệ điều hành | Lệnh | Cần thêm |
| --- | --- | --- |
| Android | `flutter build apk --release` | Khoá ký, xem dưới |
| iOS | `flutter build ipa` | Máy Mac, tài khoản Apple Developer |
| macOS | `flutter build macos --release` | Máy Mac |
| Windows | `flutter build windows --release` | Visual Studio 2022, C++ |
| Linux | `flutter build linux --release` | GTK 3, libsecret |
| HarmonyOS | Xem [docs/HARMONYOS.md](docs/HARMONYOS.md) | DevEco Studio |

Google Drive, OneDrive và Dropbox cần mã đăng ký: [docs/OAUTH.md](docs/OAUTH.md).

Khoá ký Android đặt trong `android/key.properties` (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`). Trên GitHub Actions dùng các secret `HTC_KEYSTORE_BASE64`, `HTC_KEYSTORE_PASSWORD`, `HTC_KEY_ALIAS`, `HTC_KEY_PASSWORD`. Không có khoá thì bản dựng ký bằng khoá gỡ lỗi, chỉ để cài thử.

## Kiểm thử

```bash
flutter test test
```

```bash
(cd packages/authcore && dart test)
```

```bash
xvfb-run flutter test integration_test/app_test.dart -d linux
```

## Bố cục mã

| Thư mục | Nội dung |
| --- | --- |
| `packages/authcore` | Lõi thuần Dart: sinh mã, nhập xuất, mã hoá, đồng bộ |
| `lib/src/data` | Kho dữ liệu, cài đặt, sao lưu, đồng bộ |
| `lib/src/platform` | Phần phụ thuộc hệ điều hành |
| `lib/src/ui` | Giao diện |
| `ohos` | Phần riêng của HarmonyOS |

## Hướng làm tiếp

- Tiện ích trình duyệt tự điền mã trên máy tính.
- Tiện ích màn hình chính và ứng dụng đồng hồ.
- Đăng nhập một chạm vào các dịch vụ HiTechCloud, cần phía máy chủ hỗ trợ.
- Passkey (FIDO2).
