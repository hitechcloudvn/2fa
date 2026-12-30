# Tài liệu kỹ thuật

Tài liệu này viết cho người dựng, vận hành và phát triển HiTechCloud 2FA phiên bản 1.6.0. Phần dùng ứng dụng nằm ở [Hướng dẫn sử dụng](HUONG-DAN-SU-DUNG.md).

## Tổng quan kiến trúc

Ứng dụng viết bằng Flutter, một mã nguồn cho mọi hệ điều hành. Phần tính toán nằm trong một thư viện Dart không phụ thuộc Flutter, nên kiểm thử được mà không cần giao diện.

| Lớp | Thư mục | Trách nhiệm |
| --- | --- | --- |
| Giao diện | `lib/src/ui` | Trang, thẻ, hộp thoại, chủ đề, phím tắt |
| Dữ liệu | `lib/src/data` | Kho, cài đặt, sao lưu, đồng bộ, ghép máy, cổng cho trình duyệt |
| Hệ điều hành | `lib/src/platform` | Kho khoá, sinh trắc học, Bluetooth, NFC, khay hệ thống |
| Lõi | `packages/authcore` | Sinh mã, mã hoá, nhập xuất, gộp dữ liệu, giao thức ghép máy |
| Máy chủ | `packages/relay` | Hộp thư ghép máy và kho đồng bộ |
| Trình duyệt | `extension` | Tiện ích Manifest V3 cho Chrome và Firefox |

Lớp trên gọi lớp dưới, không gọi ngược. Lõi `authcore` không biết gì về giao diện. Ứng dụng dùng chính `packages/relay` để mở hộp thư trong mạng nội bộ, nên hai máy chung Wi-Fi không cần máy chủ bên ngoài.

### Các gói trong kho mã

| Gói | Việc |
| --- | --- |
| `authcore` | Lõi thuần Dart |
| `relay` | Máy chủ kết nối, chạy riêng hoặc nhúng trong ứng dụng |
| `webview_stub` | Gói rỗng thay cho phần webview trên máy tính của thư viện đăng nhập, vì ứng dụng dùng trình duyệt của hệ thống |

## Bản đồ mã nguồn

### Lõi `packages/authcore/lib/src`

| Tệp | Nội dung |
| --- | --- |
| `otp.dart` | TOTP, HOTP, Steam, mOTP, Yandex |
| `account.dart` | Kiểu dữ liệu tài khoản, mã dự phòng, tách mã từ văn bản dán vào |
| `vault_file.dart` | Định dạng tệp kho trên máy |
| `envelope.dart` | Định dạng tệp sao lưu, Argon2id, AES-256-GCM |
| `merge.dart`, `sync_engine.dart` | Gộp hai bản dữ liệu, một lượt đồng bộ |
| `pairing.dart`, `mailbox.dart`, `mlkem.dart` | Ghép máy, hộp thư, ML-KEM-768 |
| `shares.dart` | Chia mảnh khôi phục |
| `browser_link.dart` | Giao thức với tiện ích trình duyệt |
| `importers/`, `exporters.dart` | Đọc và ghi tệp của ứng dụng khác |
| `remote/` | Google Drive, OneDrive, Dropbox, WebDAV, S3, máy chủ kết nối |
| `health.dart`, `strength.dart`, `password.dart`, `check_code.dart`, `lend.dart` | Các công cụ |
| `directory.dart` | Danh bạ 205 dịch vụ |

### Ứng dụng `lib/src`

| Tệp | Nội dung |
| --- | --- |
| `data/vault.dart` | Trạng thái kho, mở khoá, ghi, thùng rác |
| `data/backup.dart` | Lịch sao lưu, dọn bản cũ, thư mục thứ hai |
| `data/sync.dart` | Chọn nơi lưu, hẹn giờ, nhật ký đồng bộ, trạm nội bộ |
| `data/pairing.dart` | Phiên ghép máy, chọn đường Wi-Fi, Internet hoặc Bluetooth |
| `data/browser.dart` | Cổng `127.0.0.1` cho tiện ích |
| `data/settings.dart` | Tuỳ chọn không bí mật |
| `platform/bridge.dart` | Kênh gọi mã gốc của từng hệ điều hành |
| `platform/bluetooth.dart`, `platform/nfc.dart` | Đường vận chuyển ở gần |
| `ui/home_page.dart` | Trang danh sách mã |
| `ui/settings_page.dart` | Trang cài đặt |
| `ui/devices_page.dart` | Trang ghép máy |

### Mã gốc của từng hệ điều hành

| Thư mục | Đáng chú ý |
| --- | --- |
| `android` | Tiện ích màn hình chính, ô cài đặt nhanh, NFC, đổi biểu tượng, viết bằng Kotlin |
| `ios`, `macos` | Keychain, lối tắt, thanh menu, viết bằng Swift |
| `windows`, `linux` | Khay hệ thống, phím tắt toàn máy, chụp màn hình, viết bằng C++ |
| `ohos` | `PlatformBridge.ets` cho HarmonyOS. Chưa từng được biên dịch |

## Luồng dữ liệu

### Mở ứng dụng

1. `main.dart` tìm thư mục dữ liệu và đọc `settings.json`.
2. Trên máy tính, ứng dụng khoá tệp `instance.lock`. Đã có cửa sổ khác đang chạy thì dừng, để hai cửa sổ không ghi đè lên nhau.
3. `Vault.init` đọc `vault.json`. Kho không có mật khẩu thì lấy khoá từ hệ điều hành và mở luôn. Có mật khẩu hoặc khoá của máy thì chờ người dùng.
4. Mở xong, kho đồng bộ một lượt nếu đã bật.

### Trạng thái kho

| Trạng thái | Nghĩa |
| --- | --- |
| `loading` | Đang đọc tệp |
| `setup` | Chưa có kho, hiện màn hình chào |
| `locked` | Có kho, chờ mở khoá |
| `unlocked` | Đang mở |
| `lost` | Có tệp kho nhưng khoá trong hệ điều hành không còn |
| `failed` | Không đọc được tệp. Dữ liệu chưa bị thay đổi |

### Một thay đổi đi qua những đâu

1. Giao diện gọi một hàm của `Vault`, ví dụ `add` hoặc `edit`.
2. `Vault` mã hoá lại toàn bộ kho và ghi vào tệp tạm, rồi đổi tên thành `vault.json`. Các lần ghi xếp hàng, không chạy chồng nhau.
3. Khoảng 3 giây sau, bộ sao lưu ghi một bản mới nếu lịch là "mỗi khi có thay đổi".
4. Khoảng 4 giây sau, bộ đồng bộ chạy một lượt nếu đã bật.

## Lưu trữ

| Tệp | Nội dung | Mã hoá |
| --- | --- | --- |
| `vault.json` | Tài khoản, cấu hình đồng bộ, mật khẩu sao lưu, nhật ký, thống kê, trình duyệt đã kết nối | AES-256-GCM |
| `settings.json` | Tuỳ chọn hiển thị, thời gian tự khoá, số lần nhập sai | Không, vì không chứa bí mật |
| `hitechcloud-2fa-YYYYMMDD-….htc2fa` | Bản sao lưu | AES-256-GCM |
| `instance.lock` | Đánh dấu ứng dụng đang chạy, chỉ trên máy tính | Rỗng |

### Kho `vault.json`

Kho mã hoá bằng một khoá ngẫu nhiên 256 bit. Khoá đó được giữ theo một trong hai cách:

- **Không đặt mật khẩu ứng dụng:** khoá nằm trong kho khoá của hệ điều hành (Keystore, Keychain, Credential Manager, libsecret). Ghi xong ứng dụng đọc lại để chắc chắn khoá đã được lưu.
- **Có mật khẩu ứng dụng:** khoá được bọc bằng khoá suy từ mật khẩu qua Argon2id. Bản trong kho khoá của hệ điều hành bị gỡ, trừ khi người dùng bật mở bằng khoá của máy.

Phần dữ liệu có hai nhánh. `accounts` là danh sách tài khoản. `local` là những thứ chỉ thuộc máy này: cấu hình đồng bộ, mật khẩu sao lưu, nhật ký, thống kê. Nhánh `local` không bao giờ được xuất hay đồng bộ.

### Một tài khoản

| Trường | Ý nghĩa |
| --- | --- |
| `id` | 128 bit ngẫu nhiên, giống nhau trên mọi máy |
| `issuer`, `name` | Tên dịch vụ, tên tài khoản |
| `secret`, `type`, `algorithm`, `digits`, `period`, `counter`, `pin` | Thông số sinh mã |
| `tags`, `note`, `icon`, `pinned`, `hidden`, `order` | Phần sắp xếp và hiển thị |
| `recovery` | Mã dự phòng và dấu đã dùng |
| `updatedAt` | Lúc sửa cuối, dùng khi gộp |
| `deletedAt`, `purged` | Dấu đã xoá. Nhờ dấu này, máy khác không đưa tài khoản trở lại |

Số lần dùng và lần dùng cuối chỉ lưu trên máy, không đồng bộ.

### Tệp sao lưu `.htc2fa`

Tệp là JSON có phần đầu ghi thông số Argon2id và phần dữ liệu mã hoá AES-256-GCM. Ghi xong, ứng dụng đọc lại và so với bản vừa ghi.

| Nơi dùng | Argon2id |
| --- | --- |
| Kho trên máy | 64 MiB, 2 vòng |
| Tệp sao lưu và tệp xuất | 64 MiB, 3 vòng. Tệp tạo trước 1.6.0 là 2 vòng |
| Tệp trong kho đồng bộ | 64 MiB, 2 vòng |

Thông số nằm trong từng tệp, nên tăng số vòng về sau không làm hỏng tệp cũ.

## Đồng bộ

Mỗi lượt đồng bộ đọc bản ở kho chung, giải mã, gộp với dữ liệu trên máy, rồi ghi lại nếu có khác biệt. Lệnh ghi có điều kiện "chỉ ghi nếu tệp chưa đổi từ lúc đọc". Có máy khác vừa ghi xen vào thì đọc và gộp lại, tối đa bốn lần.

Quy tắc gộp:

- Gộp theo từng tài khoản. Bản có `updatedAt` lớn hơn được giữ.
- Bằng nhau thì dấu xoá được ưu tiên.
- Bộ đếm HOTP lấy số lớn hơn, để không quay lại mã đã dùng.

| Khi nào | Chi tiết |
| --- | --- |
| Có thay đổi trên máy | Khoảng 4 giây sau |
| Mở khoá hoặc quay lại ứng dụng | Ngay |
| Máy chủ kết nối, trạm nội bộ | Giữ một yêu cầu chờ 25 giây để biết ngay khi có thay đổi. Lỗi thì thử lại sau 20 giây |
| Người dùng chọn cách vài giờ | Theo giờ đã chọn |

Kho đám mây chỉ thấy một tệp `hitechcloud-2fa.htc2fa`, cỡ tệp và lúc thay đổi. Máy chủ kết nối và trạm nội bộ còn có thêm một lớp mã hoá bằng khoá nhóm 256 bit mà chỉ các máy đã ghép mới có.

## Ghép máy

1. Máy mời tạo cặp khoá X25519 và ML-KEM-768 dùng một lần, rồi hiện mã QR.
2. Máy mới quét mã, tìm hộp thư qua Wi-Fi, Internet hoặc Bluetooth, rồi gửi khoá công khai của mình.
3. Hai máy tính ra cùng một khoá phiên bằng HKDF-SHA256 và cùng hiện sáu chữ số.
4. Người dùng so số và đồng ý trên cả hai máy.
5. Hai máy trao dữ liệu, mã hoá AES-256-GCM, mỗi chiều một khoá.

| Cách đưa lời mời | Mức bảo vệ |
| --- | --- |
| Quét QR, chạm NFC | X25519 và ML-KEM-768. Mã QR mang khoá X25519 và dấu băm của khoá ML-KEM |
| Gõ mã 14 ký tự | Cũng X25519 và ML-KEM-768, nhưng hai khoá công khai lấy từ hộp thư và chỉ được bảo vệ bằng mã. Mã có 10 ký tự bí mật, tức 50 bit, đi qua Argon2id. 4 ký tự còn lại chỉ địa chỉ trong mạng nội bộ |

ML-KEM-768 là chuẩn FIPS 203, chống được máy tính lượng tử. Máy kia dùng bản cũ thì hai bên tự lùi về X25519 và màn hình ghép nói rõ. Phần ML-KEM do nhóm viết bằng Dart, đối chiếu với bộ số mẫu ACVP của NIST, chưa có kiểm định độc lập. Nó luôn trộn cùng X25519, nên lỗi ở phần này không làm mức an toàn thấp hơn X25519.

**Bluetooth** chỉ là đường vận chuyển. Máy mời phát một mã dịch vụ suy từ mã lời mời, máy kia tìm đúng mã đó. Android, iOS, macOS và Windows làm được máy mời. Linux chỉ làm máy quét. **NFC** chỉ có trên Android. Cả hai mới được kiểm thử bằng thiết bị giả lập.

## Mô hình bảo mật

### Ứng dụng bảo vệ trước

| Tình huống | Cách bảo vệ |
| --- | --- |
| Người khác chép được tệp kho | AES-256-GCM. Có mật khẩu ứng dụng thì khoá không nằm trên máy ở dạng dùng được |
| Người giữ kho đám mây hoặc máy chủ | Chỉ thấy dữ liệu đã mã hoá |
| Người nghe lén lúc ghép máy | Khoá phiên dùng một lần, so sáu chữ số |
| Người nhặt được máy đang mở | Tự khoá, xoá bộ nhớ tạm, che mã |
| Trang web gọi vào cổng nội bộ | Kiểm tra `Origin` và `Host`, mã hoá mọi tin, số dùng một lần và giờ gửi |

### Ứng dụng không bảo vệ được trước

- Máy đã bị chiếm quyền quản trị hoặc nhiễm phần mềm độc hại.
- Trang giả lừa bạn gõ mã.
- Mật khẩu sao lưu yếu khi tệp sao lưu đã lọt ra ngoài.
- Người đọc được hồ sơ trình duyệt đã kết nối, khi ứng dụng đang mở khoá và **Hỏi trước khi gửi mã** đang tắt.

Bản đầy đủ nằm ở [Bảo mật](../BAO-MAT.md). Chưa có bên thứ ba nào kiểm định ứng dụng.

### Cổng mạng

| Cổng | Khi nào mở | Phục vụ gì |
| --- | --- | --- |
| 47262 đến 47271 | Lúc đang hiện mã ghép máy, tối đa 5 phút | Hộp thư tạm trong bộ nhớ |
| 47261 | Khi máy tính làm trạm đồng bộ | Kho chung đã mã hoá |
| 47280 đến 47284, chỉ `127.0.0.1` | Khi có trình duyệt đã kết nối | Tên tài khoản và từng mã |

## Tiện ích trình duyệt

Tiện ích nói chuyện với ứng dụng qua `127.0.0.1`. Mã kết nối dài 80 bit, dùng một lần, hết hạn sau 5 phút hoặc sau 20 lần sai. Từ mã đó, ứng dụng trao cho trình duyệt một khoá riêng 256 bit.

Có năm lệnh: `list` lấy tên tài khoản, `code` lấy một mã, `add` gửi ảnh có mã QR, `forget` quên trang đã nhớ, `bye` ngắt kết nối. Không lệnh nào trả về khoá bí mật. Tài khoản ẩn và mã theo bộ đếm không có trong danh sách.

| Quyền | Vì sao cần |
| --- | --- |
| `activeTab`, `scripting` | Điền mã vào trang khi người dùng bấm |
| `contextMenus` | Mục chuột phải |
| `storage` | Giữ khoá kết nối và tuỳ chọn |
| `http://127.0.0.1/*` | Gọi ứng dụng trên cùng máy |

## Dựng từ mã nguồn

Cần [Flutter 3.47](https://docs.flutter.dev/get-started/install) trở lên và Dart 3.13.

```bash
git clone https://github.com/hitechcloudvn/2fa.git
cd 2fa
flutter pub get
flutter run
```

| Hệ điều hành | Lệnh | Cần thêm |
| --- | --- | --- |
| Android | `flutter build apk --release` | JDK 17 trở lên, khoá ký |
| iOS | `flutter build ipa` | Máy Mac, tài khoản Apple Developer |
| macOS | `flutter build macos --release` | Máy Mac |
| Windows | `flutter build windows --release` | Visual Studio 2022, phần C++ |
| Linux | `flutter build linux --release` | GTK 3, libsecret |
| HarmonyOS | Xem [HARMONYOS.md](../HARMONYOS.md) | Flutter của OpenHarmony, DevEco Studio |

### Cấu hình lúc dựng

Các giá trị dưới đây đều không bắt buộc. Chép `config/oauth.example.json` thành `config/oauth.json`, điền vào, rồi thêm `--dart-define-from-file=config/oauth.json` khi dựng.

| Khoá | Để làm gì |
| --- | --- |
| `GOOGLE_CLIENT_ID_ANDROID`, `GOOGLE_CLIENT_ID_IOS`, `GOOGLE_CLIENT_ID_DESKTOP`, `GOOGLE_CLIENT_SECRET_DESKTOP` | Google Drive |
| `MICROSOFT_CLIENT_ID` | OneDrive |
| `DROPBOX_APP_KEY` | Dropbox |
| `RELAY_URL` | Địa chỉ máy chủ kết nối đặt sẵn |

Cách lấy từng mã ở [Kho đám mây](../OAUTH.md). Thiếu mã nào thì ứng dụng ẩn kho đó sau dòng "Chưa khả dụng trong bản này".

## Kiểm thử

| Bộ kiểm thử | Lệnh | Phạm vi |
| --- | --- | --- |
| Ứng dụng | `flutter test test` | Kho, sao lưu, ghép máy, giao diện |
| Lõi | `cd packages/authcore && dart test` | Sinh mã, mã hoá, nhập xuất, gộp, ML-KEM |
| Đi trọn luồng | `xvfb-run flutter test integration_test/app_test.dart -d linux` | Ứng dụng thật trên Linux. Đặt `SHOTS=thư-mục` để lưu ảnh |
| Tiện ích | `THU_TIEN_ICH=1 flutter test test/browser_test.dart` | Chromium thật, cần Node và Playwright |
| Android | `cd android && ./gradlew :app:testDebugUnitTest` | Tiện ích màn hình chính, lối tắt, NFC |
| Phân tích tĩnh | `flutter analyze` | Toàn bộ mã Dart |

Mã nguồn khai báo 134 ca trong `test`, 130 ca trong `packages/authcore/test`, 17 ca đi trọn luồng và 10 ca Kotlin. Bluetooth và NFC được kiểm thử bằng thiết bị giả lập trong `test/fake_radio.dart`.

## CI và phát hành

GitHub Actions chạy tệp `.github/workflows/ci.yml` ở mỗi pull request và mỗi lần gộp vào `main`.

| Job | Việc |
| --- | --- |
| `test` | Phân tích tĩnh, kiểm thử, tiện ích trong Chromium, WebDAV và S3 qua rclone, ảnh Docker của máy chủ |
| `linux` | Đi trọn luồng, khay hệ thống, đóng gói `.deb`, cài và gỡ thử |
| `android` | Dựng và ký APK, kiểm thử Kotlin |
| `windows` | Đi trọn luồng, đóng bộ cài, cài, cài đè và gỡ thử |
| `apple` | Dựng `.dmg` rồi mở thử, dựng IPA chưa ký |
| `package` | Gom tệp, kiểm tra số phiên bản, tính `SHA256SUMS` |
| `release` | Phát hành nếu phiên bản này chưa có |

Các bước phát hành:

1. Tăng `version` trong `pubspec.yaml`, `versionCode` và `versionName` trong `ohos/AppScope/app.json5`, `version` trong `extension/manifest.json`.
2. Thêm mục cho phiên bản mới ở đầu `CHANGELOG.md`. Mục này thành ghi chú phát hành.
3. Gộp vào `main`. CI phát hành sau khi mọi job đạt.

Thiếu khoá ký Android thì CI không phát hành. Android chỉ cho cài đè khi hai bản ký cùng một khoá, nên hãy cất khoá này ở nhiều nơi. Secret cần có: `HTC_KHOA_ANDROID` cho khoá ký, `HTC_OAUTH_JSON` cho cấu hình kho đám mây. Chi tiết ở [Dựng và phát hành](../PHAT-HANH.md).

## Vận hành máy chủ kết nối

Máy chủ này giúp các máy gặp nhau và đồng bộ qua Internet. Nó không có tài khoản, không có cơ sở dữ liệu và không giữ khoá giải mã.

```bash
docker build -t hitechcloud-2fa-relay packages/relay
docker run -d --name relay --restart unless-stopped -p 127.0.0.1:8080:8080 -e TRUST_PROXY=1 -v relay-data:/data hitechcloud-2fa-relay
curl http://127.0.0.1:8080/v1/health
```

Lệnh cuối trả về `ok` là máy chủ đang chạy. Đặt một proxy có HTTPS ở phía trước, vì ứng dụng chỉ nhận `http://` trong mạng nội bộ.

| Biến | Mặc định | Ý nghĩa |
| --- | --- | --- |
| `PORT` | `8080` | Cổng nghe |
| `DATA_DIR` | `data`, trong Docker là `/data` | Nơi giữ tệp đồng bộ |
| `TRUST_PROXY` | tắt | Đặt `1` khi đứng sau proxy, để tính giới hạn theo địa chỉ thật |

| Giới hạn | Mức |
| --- | --- |
| Yêu cầu mỗi phút, mỗi địa chỉ | 240 |
| Nhóm mới mỗi giờ, mỗi địa chỉ | 20 |
| Tệp đồng bộ | 2 MB |
| Gói ghép máy | 4 MB, đọc một lần, sống tối đa 10 phút |
| Bộ nhớ cho gói ghép máy | 256 MB |

| Yêu cầu | Việc |
| --- | --- |
| `GET /v1/health` | Kiểm tra máy chủ |
| `PUT`, `GET /v1/box/{id}/{offer, hello, reply, data}` | Gói ghép máy |
| `GET`, `PUT`, `DELETE /v1/sync/{id}` | Kho đồng bộ, đòi mật mã nhóm trong `Authorization: Bearer` |

Việc thường làm:

- **Sao lưu:** chép thư mục dữ liệu. Mất dữ liệu thì máy nào đồng bộ trước sẽ ghi lại.
- **Dọn tệp cũ:** `find /var/lib/relay -type f -mtime +365 -delete`, thay bằng thư mục của bạn.
- **Nhật ký:** máy chủ không ghi nhật ký truy cập. Proxy phía trước thường có ghi, và đường dẫn chứa mã nhóm, nên cân nhắc tắt.
- **Nginx:** đặt `proxy_read_timeout` từ 60 giây trở lên.

Đọc thêm ở [Máy chủ kết nối](../MAY-CHU-KET-NOI.md).

## Mở rộng ứng dụng

### Thêm một định dạng nhập

1. Viết hàm đọc trong `packages/authcore/lib/src/importers`, trả về `ImportResult`.
2. Thêm chỗ nhận diện trong `importer.dart`.
3. Thêm tệp mẫu vào `packages/authcore/test/fixtures` và một ca kiểm thử. Tệp mẫu chỉ dùng khoá giả.
4. Thêm lời hướng dẫn ở trang nhập, `lib/src/ui/import_page.dart`.

Mục nào không đọc được thì ghi vào danh sách bỏ qua, không làm hỏng cả tệp.

### Thêm một nơi đồng bộ

1. Cài đặt giao diện `RemoteStore` trong `packages/authcore/lib/src/remote`: `read` trả về nội dung kèm dấu phiên bản, `write` ném `RemoteConflict` khi tệp đã bị ghi xen.
2. Nơi lưu cho thử kết nối thì cài đặt thêm `ProbeStore`.
3. Nối tên nơi lưu trong `lib/src/data/sync.dart` và thêm vào danh sách ở `lib/src/ui/sync_page.dart`.

### Thêm hoặc sửa câu chữ

Giao diện có 862 câu trong mỗi ngôn ngữ, nằm ở `lib/l10n/app_*.arb`. Thêm câu mới bằng tệp JSON trong `tool/cau-chu`, rồi chạy:

```bash
python3 tool/them-cau-chu.py
flutter gen-l10n
```

Thông báo của phần lõi nằm ở `lib/src/ui/core_messages.dart`.

### Thêm một dịch vụ

- Biểu tượng: `lib/src/ui/service_icons.dart`.
- Danh bạ trang bật 2FA: `packages/authcore/lib/src/directory.dart`.

### Thêm một tuỳ chọn

1. Thêm cặp đọc và ghi trong `lib/src/data/settings.dart`. Đừng để bí mật ở đây, vì tệp này không mã hoá.
2. Thêm mục vào nhóm phù hợp trong `lib/src/ui/settings_page.dart`.
3. Thêm câu chữ như phần trên.

Quy định gửi mã nằm ở [Đóng góp](../../CONTRIBUTING.md).

## Gỡ lỗi

| Hiện tượng | Xem ở đâu |
| --- | --- |
| Mã sai so với ứng dụng khác | `check_code.dart` tìm lệch giờ và thiết lập khớp. Trong ứng dụng là **Đối chiếu mã** |
| Đồng bộ báo xung đột liên tục | Nơi lưu có trả về dấu phiên bản (ETag) không. Chạy **Thử kết nối** |
| Hai máy không thấy nhau | Cổng 47262 đến 47271 có bị tường lửa chặn không |
| Tiện ích không thấy ứng dụng | Cổng 47280 đến 47284 có chương trình khác giữ không |
| Kho báo `lost` trên Linux | libsecret có chạy không. Không có thì ứng dụng yêu cầu đặt mật khẩu |
| Google Drive ghi "Chưa khả dụng" | Bản dựng thiếu `--dart-define-from-file` |
| Đăng nhập Google hết hạn sau 7 ngày | Màn hình đồng ý OAuth còn ở trạng thái Testing |
| CI dừng ở bước phát hành | Thiếu `HTC_KHOA_ANDROID`, hoặc số phiên bản chưa tăng |

## Giới hạn hiện tại

- Bluetooth và NFC chưa thử hết trên máy thật.
- ML-KEM-768 chưa được kiểm định độc lập và không chống được việc đo thời gian chạy ngay trên máy.
- Bộ cài Windows và macOS chưa ký số, IPA chưa ký.
- Mã HarmonyOS chưa từng biên dịch. Bản này còn thiếu đăng nhập ba kho đám mây, liên kết `otpauth://`, Bluetooth, NFC và đổi biểu tượng.
- iPhone không có NFC. Máy Linux không làm máy mời qua Bluetooth được.
- Chưa có trên chợ ứng dụng. Chưa có passkey và ứng dụng đồng hồ.

## Thuật ngữ

| Từ | Nghĩa |
| --- | --- |
| TOTP | Mã đổi theo thời gian, thường 30 giây một mã |
| HOTP | Mã đổi theo bộ đếm, mỗi lần dùng tăng một |
| Khoá bí mật | Chuỗi mà dịch vụ và ứng dụng cùng giữ để tính ra mã |
| AES-256-GCM | Cách mã hoá có kèm kiểm tra dữ liệu bị sửa |
| Argon2id | Cách suy khoá từ mật khẩu, cố ý tốn bộ nhớ để làm chậm việc dò |
| X25519 | Cách hai máy thoả thuận khoá chung qua đường truyền công khai |
| ML-KEM-768 | Cách trao khoá chống được máy tính lượng tử, chuẩn FIPS 203 |
| HKDF | Cách tách một khoá chung thành nhiều khoá cho từng việc |
| ETag | Dấu phiên bản của tệp trên máy chủ, để biết tệp đã đổi chưa |
| WebDAV | Giao thức đọc ghi tệp qua web, Nextcloud và nhiều NAS có sẵn |
| S3 | Giao thức kho lưu trữ dạng đối tượng |
| Shamir | Cách chia một bí mật thành nhiều mảnh, đủ số mảnh mới ghép lại được |
| Máy chủ kết nối | Máy chủ trung gian (relay), chuyển dữ liệu đã mã hoá giữa các máy |
| Trạm đồng bộ | Máy tính giữ kho chung trong mạng nội bộ |
| Passkey | Cách đăng nhập bằng khoá gắn với từng trang, không gõ mã |
