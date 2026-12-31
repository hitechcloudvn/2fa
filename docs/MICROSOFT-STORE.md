# Đưa HiTechCloud 2FA lên Microsoft Store

CI dựng sẵn tệp `hitechcloud-2fa-microsoft-store.msixupload` đúng chuẩn của Store. Bạn không phải mua chứng chỉ ký: Microsoft ký lại gói sau khi duyệt.

## Danh tính của ứng dụng

[`windows/store/danh-tinh.json`](../windows/store/danh-tinh.json) giữ ba giá trị chép từ Partner Center, mục **Product management**, **Product identity**:

| Trên Partner Center | Trong tệp |
|---|---|
| Package/Identity/Name | `name` |
| Package/Identity/Publisher | `publisher` |
| Package/Properties/PublisherDisplayName | `publisherDisplayName` |

Đây không phải bí mật: ai cài ứng dụng cũng đọc được. Phải đúng từng ký tự, sai là Store từ chối tệp. Để trống cả ba thì CI vẫn đóng gói và cài thử, nhưng gói không vào bản phát hành.

Mã sản phẩm trên Store là `9NNX18RRPNFT`. Khi bài đăng được duyệt, trang tải về là <https://apps.microsoft.com/detail/9NNX18RRPNFT>.

## Mỗi lần có bản mới

1. Tải `hitechcloud-2fa-microsoft-store.msixupload` ở trang phát hành.
2. Trong Partner Center, mở bài đăng, kéo tệp vào mục **Packages** rồi gửi duyệt.

Phiên bản của gói là phiên bản ứng dụng thêm `.0`, ví dụ `1.6.1.0`. Số cuối dành cho Store.

## Nội dung điền vào bài đăng

**Hạng mục:** Security. **Trang chủ:** `https://hitechcloud.vn`. **Hỗ trợ:** `https://support.hitechcloud.vn`. **Ảnh chụp:** `docs/images/may-tinh.png`, `may-tinh-sang.png`, `tim-nhanh.png`. **Chính sách quyền riêng tư** (bắt buộc): `https://github.com/hitechcloudvn/2fa/blob/main/docs/QUYEN-RIENG-TU.md`.

**Vì sao cần `runFullTrust`** (Store hỏi khi gửi):

> This is a desktop (Win32, Flutter) application packaged as MSIX. It needs runFullTrust to run its desktop executable, show a tray icon, register a global hotkey, read a QR code from the screen when the user asks, and encrypt its local vault key with Windows DPAPI.

**Ghi chú cho người duyệt:**

> No account is needed. Open the app, choose Add, then enter manually: name "Test", secret JBSWY3DPEHPK3PXP. A six-digit code appears and changes every 30 seconds. Bluetooth is only used to transfer accounts between two devices when the user starts it.

## Khác gì so với tệp cài thường

- **Cập nhật** do Microsoft Store lo. Mục xem bản mới trong ứng dụng mở trang cập nhật của Store.
- **Dữ liệu** nằm trong thư mục riêng của gói. Lần mở đầu tiên, ứng dụng chép kho của bản cài thường sang, kho cũ để nguyên. Sau đó hai bản không dùng chung dữ liệu, nên hãy gỡ bản cũ khi đã thấy đủ mã.
- **Gỡ bản Store là Windows xoá luôn dữ liệu**, khác với bản cài thường. Hãy sao lưu trước khi gỡ.
- **Khởi động cùng Windows** bật trong ứng dụng, và cũng nằm ở Settings, Apps, Startup của Windows. Đã tắt ở đó thì phải bật lại ở đó.
- Cần Windows 10 bản 1809 trở lên, 64 bit.
