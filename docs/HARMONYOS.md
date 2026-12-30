# Dựng bản HarmonyOS

> **Trạng thái:** mã đã viết nhưng chưa từng được biên dịch hay chạy trên máy HarmonyOS nào. Hãy coi lần dựng đầu là lần kiểm tra đầu.

Flutter chính thức không hỗ trợ HarmonyOS NEXT. Cần bản Flutter do cộng đồng OpenHarmony duy trì ([flutter_flutter](https://gitcode.com/openharmony-tpc/flutter_flutter)), nhánh tương ứng với 3.47, và DevEco Studio.

`ohos/` trong kho chỉ chứa phần riêng của ứng dụng. Lệnh `create` sinh nốt phần khung và giữ nguyên các tệp đã có:

```bash
flutter create --platforms ohos --org vn.hitechcloud --project-name hitechcloud_2fa .
```

```bash
flutter build hap --release
```

Ký bằng chứng thư của HiTechCloud trong DevEco Studio: File, Project Structure, Signing Configs.

## Khác gì các hệ điều hành kia

Phần lớn plugin Flutter chưa có bản cho HarmonyOS, nên ứng dụng gọi thẳng hệ thống qua `ohos/entry/src/main/ets/entryability/PlatformBridge.ets`:

| Việc | Dịch vụ của HarmonyOS |
| --- | --- |
| Cất khoá kho | Asset Store Kit |
| Vân tay, khuôn mặt, mã PIN | User Authentication Kit |
| Quét mã QR | Scan Kit, dùng màn hình quét của hệ thống |
| Chọn và lưu tệp | Core File Kit, Media Library Kit |
| Chặn chụp màn hình | Chế độ riêng tư của cửa sổ |

Kết nối thiết bị, máy chủ kết nối, WebDAV và S3 chỉ dùng thư viện chuẩn của Dart nên không cần phần riêng.

Chưa có trên bản này:

- Đăng nhập Google Drive, OneDrive, Dropbox.
- Mở liên kết `otpauth://` từ ứng dụng khác.
- Ghép máy qua Bluetooth, NFC, và đổi biểu tượng ứng dụng.
