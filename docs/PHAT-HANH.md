# Dựng, kiểm thử và phát hành

## Dựng

Cần [Flutter 3.47](https://docs.flutter.dev/get-started/install).

| Hệ điều hành | Lệnh | Cần thêm |
| --- | --- | --- |
| Android | `flutter build apk --release --split-per-abi` | Khoá ký, xem dưới |
| iOS | `flutter build ipa` | Máy Mac, tài khoản Apple Developer |
| macOS | `flutter build macos --release` | Máy Mac |
| Windows | `flutter build windows --release` | Visual Studio 2022, C++ |
| Linux | `flutter build linux --release` | GTK 3, libsecret |
| HarmonyOS | Xem [HARMONYOS.md](HARMONYOS.md) | DevEco Studio |

Muốn có Google Drive, OneDrive, Dropbox hoặc địa chỉ máy chủ kết nối đặt sẵn, thêm `--dart-define-from-file=config/oauth.json`. Xem [OAUTH.md](OAUTH.md).

## Kiểm thử

Kho dữ liệu, đồng bộ và ghép máy phía ứng dụng:

```bash
flutter test test
```

Lõi và máy chủ kết nối:

```bash
(cd packages/authcore && dart test)
```

Đi trọn các luồng trên ứng dụng thật. Đặt `SHOTS=thư-mục` để lưu ảnh màn hình. Máy chạy thử phải có địa chỉ mạng nội bộ:

```bash
xvfb-run flutter test integration_test/app_test.dart -d linux
```

Tiện ích trình duyệt chạy thật trong Chromium với ứng dụng, cần Node và Playwright:

```bash
THU_TIEN_ICH=1 flutter test test/browser_test.dart
```

Đồng bộ với máy chủ WebDAV và S3 thật, cần rclone 1.65 trở lên:

```bash
sh packages/authcore/tool/remote_integration.sh
```

GitHub Actions chạy tất cả các bước trên và dựng cho năm hệ điều hành ở mỗi pull request.

## Khoá ký Android

Android chỉ cho cập nhật đè khi hai bản ký cùng một khoá. **Mất khoá là người dùng phải gỡ ra cài lại**, nên hãy tạo một lần, cất nhiều nơi.

```bash
keytool -genkeypair -v -keystore hitechcloud-2fa.jks -alias hitechcloud -keyalg RSA -keysize 4096 -validity 10000
```

- **Dựng tại máy:** đặt `android/key.properties` với `storeFile`, `storePassword`, `keyAlias`, `keyPassword`.
- **GitHub Actions:** đặt các secret `HTC_KEYSTORE_BASE64`, `HTC_KEYSTORE_PASSWORD`, `HTC_KEY_ALIAS`, `HTC_KEY_PASSWORD`.

Chưa có khoá thì APK ký bằng khoá thử, tên tệp có chữ `ky-thu`. Mỗi lần dựng một khoá khác, nên chỉ dùng để cài thử.

## Phát hành

1. Tăng `version` trong `pubspec.yaml`, `versionCode` và `versionName` trong `ohos/AppScope/app.json5`, `version` trong `extension/manifest.json`.
2. Thêm mục cho phiên bản mới ở đầu `CHANGELOG.md`. Nội dung mục này thành ghi chú phát hành.
3. Gắn thẻ `v` cùng số phiên bản rồi đẩy lên. GitHub Actions kiểm thử, dựng, tính `SHA256SUMS` và soạn **bản nháp** ở trang Releases.
4. Xem lại bản nháp rồi công bố.

Không có máy để gắn thẻ thì tạo bản phát hành ngay trên trang Releases, đặt tên thẻ mới và để trống phần ghi chú. GitHub Actions sẽ tự gắn tệp và ghi chú vào sau khi dựng xong.

Bản dựng không có khoá ký Android tự được đánh dấu là bản thử nghiệm.

## Còn phải có để lên các chợ

| Nơi | Cần |
| --- | --- |
| Google Play | Khoá ký, tài khoản nhà phát triển, tệp `.aab` |
| App Store, TestFlight | Tài khoản Apple Developer |
| macOS ngoài App Store | Chứng thư Developer ID và công chứng |
| Windows | Chứng thư ký mã, để không bị SmartScreen cảnh báo |
| Chrome Web Store, Edge Add-ons, Firefox Add-ons | Tài khoản nhà phát triển của từng nơi |
| AppGallery | Tài khoản Huawei, và lần dựng HarmonyOS đầu tiên |
