# Hướng dẫn sử dụng

- [Bắt đầu](#bắt-đầu)
- [Thêm tài khoản](#thêm-tài-khoản)
- [Chuyển từ ứng dụng khác](#chuyển-từ-ứng-dụng-khác)
- [Kết nối thiết bị](#kết-nối-thiết-bị)
- [Đồng bộ và sao lưu](#đồng-bộ-và-sao-lưu)
- [Gỡ cài đặt, mất máy, đổi máy](#gỡ-cài-đặt-mất-máy-đổi-máy)
- [Điền mã trong trình duyệt](#điền-mã-trong-trình-duyệt)
- [Cho mượn mã](#cho-mượn-mã)
- [Khoá và riêng tư](#khoá-và-riêng-tư)
- [Mẹo dùng nhanh](#mẹo-dùng-nhanh)
- [Khi gặp trục trặc](#khi-gặp-trục-trặc)
- [Cài tệp IPA lên iPhone](#cài-tệp-ipa-lên-iphone)

## Bắt đầu

Lần đầu mở, chọn một trong ba:

| Nút | Khi nào |
| --- | --- |
| **Bắt đầu** | Chưa từng dùng HiTechCloud 2FA |
| **Lấy từ máy đã cài** | Đang có ứng dụng trên một máy khác |
| **Khôi phục từ tệp sao lưu** | Có tệp `.htc2fa` |

Việc nên làm ngay sau khi thêm tài khoản đầu tiên: bật **Sao lưu tự động** trong mục **Sao lưu và đồng bộ**, rồi đặt **Mật khẩu ứng dụng** hoặc vân tay trong **Cài đặt**.

## Thêm tài khoản

Bấm **Thêm**, rồi chọn cách:

- **Quét mã QR** bằng camera (điện thoại và macOS).
- **Nhập khoá thiết lập** khi dịch vụ đưa một chuỗi chữ và số.
- **Chọn ảnh có mã QR**, hoặc **Dán từ bộ nhớ tạm**: chụp màn hình mã QR trên máy tính rồi dán thẳng vào.
- Bấm vào liên kết `otpauth://` trong ứng dụng khác. Ứng dụng luôn hỏi lại trước khi thêm.

Dịch vụ cấp mã dự phòng thì mở bảng thao tác của tài khoản, chọn **Mã dự phòng** và dán cả danh sách vào.

## Chuyển từ ứng dụng khác

| Từ | Cách nhập |
| --- | --- |
| Google Authenticator | Quét mã QR "Chuyển mã", gồm cả lô nhiều mã QR |
| Aegis, 2FAS, Ente Auth, Bitwarden, andOTP | Tệp xuất, có hoặc không có mật khẩu |
| Proton, LastPass, Stratum, FreeOTP+, Raivo | Tệp xuất không mật khẩu |
| Apple Passwords, 1Password, KeePassXC | Tệp CSV, chỉ lấy cột mã 2FA |
| Ứng dụng khác | Danh sách `otpauth://` |
| Microsoft Authenticator, Authy | Hai ứng dụng này **không cho xuất mã**. Ứng dụng hướng dẫn thiết lập lại từng tài khoản |

Chiều ngược lại, mục **Xuất và chuyển mã** có: mã QR cho Google Authenticator, tệp Aegis JSON, danh sách `otpauth://` và bản HTML để in.

Kiểu đăng nhập "chấp thuận thông báo" của Microsoft dùng giao thức riêng nên không hỗ trợ. Tài khoản Microsoft vẫn dùng được với mã 6 số.

## Kết nối thiết bị

<img src="images/ket-noi.png" width="32%" alt="Máy mời hiện mã"> <img src="images/nhap-ma.png" width="32%" alt="Máy mới nhập mã"> <img src="images/so-ma.png" width="32%" alt="So mã trên hai máy">

1. Trên máy đã cài, mở **Thiết bị của bạn**, chọn **Hiện mã trên máy này**.
2. Muốn hai máy tự đồng bộ về sau thì bật **Luôn đồng bộ các máy**.
3. Trên máy kia, chọn **Lấy từ máy đã cài** ở màn hình chào, hoặc **Thiết bị của bạn** rồi **Quét hoặc nhập mã của máy kia**. Quét mã QR, hoặc gõ mã 14 ký tự.
4. Hai máy cùng hiện sáu chữ số. Trùng nhau thì bấm đồng ý trên **cả hai** máy.

Mã chỉ dùng được một lần và hết hạn sau 5 phút. Khác số thì bấm từ chối: có người khác đang cố kết nối.

Tài khoản của hai máy được gộp lại. Hai máy từng thêm riêng cùng một khoá thì chỉ giữ một bản, bản kia nằm trong thùng rác.

**Chỉ gửi vài tài khoản:** nhấn giữ để chọn nhiều, bấm biểu tượng gửi. Máy nhận không gửi lại gì.

### Hai máy gặp nhau qua đường nào

| Tình huống | Đường đi |
| --- | --- |
| Cùng mạng Wi-Fi | Nối thẳng với nhau, không cần Internet |
| Khác mạng | Qua [máy chủ kết nối](MAY-CHU-KET-NOI.md), khai báo ở cả hai máy khi gõ mã tay. Quét QR thì máy quét không cần khai báo |

Wi-Fi công cộng, Wi-Fi khách và vài mạng công ty chặn các máy nói chuyện với nhau. Khi đó hãy phát Wi-Fi từ điện thoại, hoặc dùng máy chủ kết nối.

## Đồng bộ và sao lưu

Mọi cách dưới đây đều mã hoá trên máy trước khi gửi, bằng **mật khẩu sao lưu** của bạn.

| Cách | Hợp với | Điều kiện |
| --- | --- | --- |
| **Trạm đồng bộ trên máy tính** | Gia đình, văn phòng nhỏ, không muốn dữ liệu ra Internet | Cùng mạng nội bộ, ứng dụng trên máy tính đang mở. Địa chỉ IP của máy tính nên cố định |
| **Máy chủ kết nối** | Đồng bộ tức thì ở mọi nơi | Tự dựng máy chủ, hoặc bản dựng có sẵn địa chỉ |
| **Kho đám mây** | Đã có Nextcloud, NAS, S3, Drive… | Nhập thông tin một lần rồi các máy khác nhận qua mã QR. Google Drive, OneDrive, Dropbox phải đăng nhập ở từng máy |
| **Thư mục trên máy tính** | Syncthing, iCloud Drive, ổ mạng | Chỉ máy tính |

Hai máy cùng sửa một lúc thì gộp theo từng tài khoản, bản sửa sau thắng. Xoá ở máy này không bị máy khác đưa trở lại.

**Sao lưu tự động** ghi một bản mỗi khi dữ liệu đổi và giữ 10 ngày. Mục **Các bản sao lưu trên máy** cho xem và khôi phục từng ngày.

### Lỡ quên mật khẩu sao lưu

Không ai khôi phục được, kể cả HiTechCloud. Phòng trước bằng **Chia mảnh khôi phục**: mật khẩu được chia thành 3 mảnh chẳng hạn, 2 mảnh bất kỳ ghép lại là ra. Giao mỗi mảnh cho một người hoặc cất một nơi. Từng mảnh riêng lẻ không cho biết gì.

Ghép lại bằng nút **Ghép các mảnh khôi phục** ở màn hình chào.

## Gỡ cài đặt, mất máy, đổi máy

Gỡ ứng dụng thì mã trên máy đó mất theo. Lấy lại bằng một trong các cách:

- **Còn máy khác đang dùng:** kết nối lại bằng mã QR.
- **Có tệp `.htc2fa`:** chọn **Khôi phục từ tệp sao lưu** ở màn hình chào.
- **Đang dùng kho đám mây:** kết nối lại kho đó, nhập mật khẩu sao lưu.
- **Android có bật sao lưu của Google:** cài lại, ứng dụng tự mời khôi phục và hỏi mật khẩu.

**Mất một máy đang đồng bộ:** kẻ cầm máy vẫn phải qua khoá ứng dụng. Để máy đó không nhận thay đổi mới, trên máy còn lại bấm **Ngắt kết nối**, **Đổi mật khẩu sao lưu**, rồi kết nối các máy còn giữ lại từ đầu. Với tài khoản quan trọng, hãy vào từng dịch vụ và thiết lập lại 2FA.

## Điền mã trong trình duyệt

Trên máy tính, tiện ích cho Chrome, Edge, Brave, Opera và Firefox lấy mã từ ứng dụng rồi điền vào trang web. Cách cài và kết nối ở [Tiện ích trình duyệt](TIEN-ICH-TRINH-DUYET.md).

## Cho mượn mã

Cần nhờ người khác đăng nhập giúp mà không muốn đưa khoá: mở bảng thao tác của tài khoản, chọn **Cho mượn mã**, chọn thời gian từ 5 đến 60 phút, bắt đầu ngay hoặc từ một giờ khác, rồi **Chép danh sách mã** gửi cho người đó.

Người nhận chỉ đăng nhập được trong khoảng thời gian ấy. Nhưng phiên đã đăng nhập thì vẫn còn, muốn chấm dứt hãy đăng xuất các thiết bị ở trang của dịch vụ. Chỉ có với mã theo thời gian.

## Khoá và riêng tư

| Tuỳ chọn | Tác dụng |
| --- | --- |
| Mật khẩu ứng dụng | Khoá giải mã được bọc bằng mật khẩu. Đây là mức bảo vệ cao nhất |
| Mở bằng khoá của máy | Vân tay, khuôn mặt hoặc mã PIN của máy |
| Tự khoá sau khi rời ứng dụng | Ngay lập tức đến 10 phút sau khi rời ứng dụng, trên máy tính tới 60 phút |
| Hỏi trước khi gửi mã | Mỗi lần trình duyệt lấy mã phải bấm đồng ý. Nằm trong trang Tiện ích trình duyệt |
| Xoá dữ liệu sau 10 lần nhập sai | Tắt sẵn. Bản sao lưu vẫn còn |
| Tài khoản ẩn | Không hiện ở danh sách và tìm kiếm, phải mở khoá thêm một lần mới xem được |
| Ẩn mã | Mã hiện dấu chấm, chạm mới thấy |
| Chặn chụp màn hình | Android và HarmonyOS |
| Xoá mã khỏi bộ nhớ tạm | Tự xoá mã đã chép sau 15 đến 60 giây |

Trang **Kiểm tra bảo mật** chỉ ra khoá yếu, tài khoản trùng, chỗ chưa sao lưu. **Gộp các mục trùng** ở cuối trang giữ mỗi khoá một mục, kèm đủ nhãn, ghi chú và mã dự phòng. **Nhật ký bảo mật** ghi lần nhập sai mật khẩu, lần xuất hay cho mượn mã, các máy và trình duyệt đã kết nối.

## Mẹo dùng nhanh

- Gõ vài chữ rồi nhấn **Enter**: chép luôn mã đầu tiên. Không cần gõ dấu.
- Nhấn giữ một thẻ để chọn nhiều, rồi ghim, ẩn, gắn nhãn, gửi hoặc xoá cùng lúc.
- Nút sắp xếp có cả **Theo nhãn** và **Theo dịch vụ** để chia danh sách thành từng nhóm.
- **Cài đặt**, **Cỡ mã** để chữ số lớn hơn.
- **Bật 2FA ở đâu** trong trình đơn mở thẳng trang cài đặt của 65 dịch vụ.
- Android: nhấn giữ biểu tượng ứng dụng để quét mã ngay, hoặc thêm ô HiTechCloud 2FA vào bảng cài đặt nhanh.
- Số nhỏ cạnh tên hiện ra khi mã sắp hết hạn: đó là mã kế tiếp.

| Phím (Windows, Linux) | Phím (macOS) | Việc |
| --- | --- | --- |
| Ctrl F | ⌘ F | Tìm |
| Ctrl 1 đến 9 | ⌘ 1 đến 9 | Chép mã theo thứ tự trong danh sách |
| Ctrl N | ⌘ N | Thêm |
| Ctrl L | ⌘ L | Khoá ngay |
| Ctrl , | ⌘ , | Cài đặt |

## Khi gặp trục trặc

| Hiện tượng | Cách xử lý |
| --- | --- |
| Dịch vụ báo mã sai | **Cài đặt**, **Chỉnh giờ cho mã**. Mã phụ thuộc vào đồng hồ |
| Không tới được máy kia | Kiểm tra hai máy chung mạng Wi-Fi. Trên Windows, cho phép ứng dụng khi tường lửa hỏi. Trên iPhone và Mac, bật quyền Mạng cục bộ |
| "Không có máy nào đang chờ với mã này" | Mã đã hết hạn hoặc gõ sai. Bấm **Tạo mã mới** trên máy mời |
| Tiện ích báo không thấy ứng dụng | Mở ứng dụng trên cùng máy tính, xem trình duyệt còn trong danh sách ở trang **Tiện ích trình duyệt** không |
| Trạm đồng bộ ngưng sau khi máy tính đổi địa chỉ IP | Đặt IP cố định trong bộ phát Wi-Fi, rồi ngắt kết nối trên điện thoại và ghép lại |
| Báo khoá trong máy không còn | Mở bằng mật khẩu ứng dụng, hoặc khôi phục từ bản sao lưu |

## Cài tệp IPA lên iPhone

Ứng dụng chưa có trên App Store. Tệp `hitechcloud-2fa-ios-unsigned.ipa` chưa ký, nên mở thẳng trên iPhone sẽ không cài được. Cần một công cụ ký lại bằng tài khoản Apple của bạn, ví dụ Sideloadly hoặc AltStore trên máy tính.

- Tài khoản Apple miễn phí: ứng dụng chạy được 7 ngày, sau đó phải ký lại.
- Tài khoản Apple Developer: chạy được một năm.

Hãy bật **Sao lưu tự động** hoặc xuất tệp sao lưu ngay sau khi cài. Ứng dụng hết hạn thì không mở được cho tới khi ký lại, và gỡ ra là mất mã trên máy.
