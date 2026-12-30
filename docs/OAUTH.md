# Mã đăng ký của Google Drive, OneDrive và Dropbox

Ba kho này đòi ứng dụng phải đăng ký với nhà cung cấp. Chưa đăng ký thì ứng dụng vẫn chạy đủ, chỉ hiện ba kho đó là "Chưa khả dụng trong bản này". WebDAV, S3 và thư mục trên máy tính không cần bước này.

Chép `config/oauth.example.json` thành `config/oauth.json`, điền các mã bên dưới, rồi dựng với `--dart-define-from-file=config/oauth.json`. Để GitHub Actions dùng, đặt toàn bộ nội dung tệp vào secret `HTC_OAUTH_JSON`.

`RELAY_URL` trong cùng tệp là địa chỉ [máy chủ kết nối](MAY-CHU-KET-NOI.md) đặt sẵn, không bắt buộc.

Các mã này nằm trong ứng dụng nên ai cũng đọc được. Việc đăng nhập được bảo vệ bằng PKCE và địa chỉ trả về đã đăng ký, không dựa vào việc giữ kín mã.

## Google Drive

Trong [Google Cloud Console](https://console.cloud.google.com/):

1. Tạo dự án, bật **Google Drive API**.
2. Ở màn hình đồng ý OAuth, chọn kiểu External và thêm phạm vi `https://www.googleapis.com/auth/drive.appdata`. Ứng dụng chỉ thấy thư mục riêng của nó, không thấy tệp khác trong Drive.
3. Tạo ba OAuth client:

| Loại | Điền gì | Đưa vào |
| --- | --- | --- |
| Android | Tên gói `vn.hitechcloud.authenticator`, SHA-1 của khoá ký. Trong phần nâng cao, bật **custom URI scheme** | `GOOGLE_CLIENT_ID_ANDROID` |
| iOS | Bundle ID `vn.hitechcloud.authenticator` | `GOOGLE_CLIENT_ID_IOS` |
| Desktop app | Không cần thêm | `GOOGLE_CLIENT_ID_DESKTOP`, `GOOGLE_CLIENT_SECRET_DESKTOP` |

4. Chuyển màn hình đồng ý sang trạng thái **In production**. Ở trạng thái Testing, phiên đăng nhập hết hạn sau 7 ngày.

## OneDrive

Trong [Microsoft Entra](https://entra.microsoft.com/), mục App registrations:

1. Tạo ứng dụng, chọn cả tài khoản công ty lẫn tài khoản Microsoft cá nhân.
2. Mục Authentication, thêm nền tảng **Mobile and desktop applications** với hai địa chỉ: `http://localhost` và `vn.hitechcloud.authenticator://oauth`.
3. Bật **Allow public client flows**.
4. Mục API permissions, thêm quyền uỷ nhiệm `Files.ReadWrite.AppFolder` và `offline_access`.
5. Đưa Application (client) ID vào `MICROSOFT_CLIENT_ID`.

## Dropbox

Trong [Dropbox App Console](https://www.dropbox.com/developers/apps):

1. Tạo ứng dụng kiểu **Scoped access**, quyền truy cập **App folder**.
2. Mục Permissions, bật `files.content.read` và `files.content.write`.
3. Mục OAuth 2, bật **Allow public clients (Implicit Grant & PKCE)** và thêm hai địa chỉ: `http://127.0.0.1:53682/` và `db-<APP KEY>://2/token`.
4. Đưa App key vào `DROPBOX_APP_KEY`.
