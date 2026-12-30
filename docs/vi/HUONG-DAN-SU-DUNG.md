# Hướng dẫn sử dụng

Hướng dẫn này viết cho phiên bản 1.6.0. Tên nút và tên mục được in **đậm** đúng như trong ứng dụng.

## Vài từ hay gặp

| Từ | Nghĩa |
| --- | --- |
| 2FA, xác thực hai lớp | Đăng nhập cần mật khẩu và thêm một mã ngắn |
| Khoá bí mật | Chuỗi chữ và số mà dịch vụ đưa khi bật 2FA. Có khoá này là tạo được mã |
| Mật khẩu ứng dụng | Mật khẩu để mở HiTechCloud 2FA trên máy này |
| Mật khẩu sao lưu | Mật khẩu mã hoá tệp sao lưu và dữ liệu đồng bộ |
| Mã dự phòng | Các mã dùng một lần do dịch vụ cấp, để vào khi không có ứng dụng xác thực |
| Ghép máy | Kết nối hai máy của bạn để chuyển hoặc đồng bộ tài khoản |

**Mật khẩu ứng dụng** và **Mật khẩu sao lưu** là hai mật khẩu khác nhau. Quên mật khẩu sao lưu thì không ai lấy lại được.

## Cài đặt

Mọi tệp cài nằm ở [trang phát hành trên GitHub](https://github.com/hitechcloudvn/2fa/releases). Chỉ tải từ trang này. Tệp `SHA256SUMS` ở cùng trang cho phép bạn kiểm tra tệp tải về có đúng không.

| Hệ điều hành | Tệp | Cần có |
| --- | --- | --- |
| Android | `hitechcloud-2fa-android.apk` | Android 7 trở lên |
| Windows | `hitechcloud-2fa-windows-setup.exe` | Windows 10 hoặc 11 |
| macOS | `hitechcloud-2fa-macos.dmg` | macOS 12 trở lên |
| Linux | `hitechcloud-2fa-linux-x64.deb` | Debian, Ubuntu, Mint, máy x64 |
| iPhone, iPad | `hitechcloud-2fa-ios-unsigned.ipa` | iOS 15 trở lên, và chứng chỉ Apple để ký |

### Android

1. Tải tệp `.apk` về điện thoại rồi mở tệp.
2. Android hỏi quyền cài ứng dụng từ trình duyệt hoặc trình quản lý tệp thì cho phép.
3. Bấm cài đặt.

### Windows

1. Bấm đúp tệp `.exe`. Không cần quyền quản trị.
2. Bản này chưa có chữ ký số nên Windows cảnh báo. Kiểm tra bạn tải đúng từ trang phát hành, rồi chọn xem thêm thông tin và chạy tiếp.
3. Tường lửa hỏi thì cho phép ở mạng riêng. Ứng dụng cần quyền này để ghép máy qua Wi-Fi.

### macOS

1. Mở tệp `.dmg`, kéo ứng dụng vào thư mục Applications.
2. Bản này chưa được Apple công chứng. Lần mở đầu bị chặn thì vào Cài đặt hệ thống, Quyền riêng tư và bảo mật, rồi cho phép mở.
3. macOS hỏi quyền mạng cục bộ thì cho phép nếu bạn muốn ghép máy qua Wi-Fi.

### Linux

```bash
sudo apt install ./hitechcloud-2fa-linux-x64.deb
```

Fedora, Arch và các bản khác: cài GTK 3 và libsecret, giải nén tệp rồi chạy `usr/lib/hitechcloud-2fa/hitechcloud_2fa`.

```bash
ar x hitechcloud-2fa-linux-x64.deb && tar -xf data.tar.xz
```

GNOME cần thêm tiện ích mở rộng AppIndicator mới hiện biểu tượng ở khay hệ thống.

### iPhone và iPad

Tệp IPA chưa ký, nên bạn phải ký bằng một chứng chỉ Apple rồi mới cài được. Dùng tài khoản Apple miễn phí thì phải ký lại sau mỗi 7 ngày. Các bước chi tiết nằm ở [phần cài tệp IPA](../HUONG-DAN.md#cài-tệp-ipa-lên-iphone).

Cài xong hãy bật sao lưu ngay. Khi chứng chỉ hết hạn hoặc bị thu hồi, ứng dụng không mở được. Lúc đó đừng gỡ ứng dụng: mở ứng dụng Tệp, vào **Trên iPhone**, **HiTechCloud 2FA**, chép thư mục **Backups** sang chỗ khác trước.

### Cập nhật

Vào **Cài đặt**, bấm **Xem có bản mới**. Trên Windows, ứng dụng tự tải, kiểm tra tệp, cài rồi mở lại. Trên hệ điều hành khác, ứng dụng mở đường dẫn tải và bạn cài đè lên bản cũ. Nên sao lưu trước khi cập nhật.

## Lần mở đầu tiên

Màn hình chào có ba nút:

| Nút | Khi nào bấm |
| --- | --- |
| **Bắt đầu** | Bạn chưa từng dùng ứng dụng |
| **Lấy từ máy đã cài** | Ứng dụng đang chạy trên một máy khác của bạn |
| **Khôi phục từ tệp sao lưu** | Bạn có tệp `.htc2fa` |

Nên làm bốn việc sau trong ngày đầu:

1. Thêm một tài khoản và thử đăng nhập bằng mã của nó.
2. Vào **Sao lưu và đồng bộ**, bật **Sao lưu tự động** và đặt mật khẩu sao lưu.
3. Vào **Cài đặt**, đặt **Mật khẩu ứng dụng** hoặc bật **Mở bằng khoá của máy**.
4. Ghép thêm một máy thứ hai, hoặc xuất một tệp sao lưu rồi cất ở nơi khác.

## Màn hình danh sách mã

| Thẻ, nền sáng | Lưới ô, nền tối | Che mã và tên |
| --- | --- | --- |
| ![Danh sách dạng thẻ](../images/danh-sach.png) | ![Danh sách dạng lưới ô](../images/luoi.png) | ![Danh sách đang che mã](../images/che-ma.png) |

Mỗi thẻ có tên dịch vụ, tên tài khoản, mã hiện tại và vòng đếm giờ. Khi mã sắp hết hạn, số nhỏ hiện bên cạnh là mã kế tiếp.

| Bạn muốn | Cách làm |
| --- | --- |
| Chép mã | Chạm vào thẻ |
| Tìm tài khoản | Gõ vào ô **Tìm kiếm**. Không cần gõ dấu |
| Chép mã kế tiếp | Vuốt thẻ sang phải |
| Sửa tài khoản | Vuốt thẻ sang trái |
| Mở bảng thao tác | Bấm nút ba chấm trên thẻ |
| Chọn nhiều tài khoản | Nhấn giữ một thẻ |
| Che mọi mã và tên | Bấm hình con mắt ở đầu danh sách |
| Đổi kiểu danh sách, sắp xếp, gom nhóm | Bấm nút sắp xếp ở góc phải |
| Lọc theo nhãn | Chạm vào nhãn ở hàng dưới ô tìm kiếm |

Hình đám mây ở đầu danh sách cho biết tình trạng đồng bộ.

### Trên máy tính

![Bản máy tính, kiểu lưới ô, có khung chi tiết bên phải](../images/may-tinh-sang.png)

Cửa sổ rộng có thêm trình đơn bên trái và khung chi tiết bên phải. Khung chi tiết hiện mã cỡ lớn, mã kế tiếp, ghi chú, số mã dự phòng còn lại và lần dùng cuối. Tắt khung này ở **Cài đặt**, **Khung chi tiết**.

Nhấn **Ctrl K** (Mac là **⌘ K**) để mở **Tìm nhanh**. Ô này tìm được tài khoản, trang và cài đặt.

![Tìm nhanh bằng Ctrl K](../images/tim-nhanh.png)

## Thêm tài khoản

Ở trang bảo mật của dịch vụ, bật xác thực hai lớp và chọn cách dùng ứng dụng xác thực. Dịch vụ hiện một mã QR và thường kèm một chuỗi khoá. Trong HiTechCloud 2FA, bấm **Thêm** rồi chọn một cách:

| Cách | Dùng khi | Có trên |
| --- | --- | --- |
| **Quét mã QR** | Mã đang hiện trên màn hình khác | Điện thoại, macOS |
| **Nhập khoá thiết lập** | Dịch vụ đưa một chuỗi chữ và số | Mọi máy |
| **Quét mã trên màn hình** | Mã đang hiện ngay trên máy tính này | Windows, macOS, Linux |
| **Chọn ảnh có mã QR** | Bạn đã chụp lại mã. Chọn được nhiều ảnh cùng lúc | Mọi máy |
| **Dán từ bộ nhớ tạm** | Vừa sao chép ảnh hoặc liên kết `otpauth://` | Mọi máy |
| **Đọc thẻ NFC** | Tài khoản nằm trong thẻ NFC | Android |

Ngoài ra, trên máy tính bạn kéo thả được ảnh vào cửa sổ. Trên Android, bạn chia sẻ được ảnh từ thư viện sang ứng dụng.

### Kiểm tra trước khi lưu

Khi nhập khoá bằng tay, dùng ô **Thử mã trước khi dùng**. Gõ mã đang hiện ở nơi khác, ứng dụng cho biết khoá đã đúng chưa. Nếu mã chỉ khớp với số chữ số, chu kỳ hoặc thuật toán khác, ứng dụng đề nghị đổi sang thiết lập đó.

**Tuỳ chọn nâng cao** gồm loại mã, thuật toán, số chữ số và chu kỳ. Chỉ đổi khi dịch vụ yêu cầu.

### Mã dự phòng

Nhiều dịch vụ đưa vài mã dùng một lần khi bạn bật 2FA. Mở bảng thao tác của tài khoản, chọn **Mã dự phòng**, rồi dán cả đoạn văn dịch vụ đưa cho bạn. Ứng dụng tự tách các mã. Chạm vào một mã để chép và đánh dấu đã dùng.

## Bảng thao tác của một tài khoản

| Mục | Việc |
| --- | --- |
| **Phóng to mã** | Hiện mã cỡ lớn hết màn hình |
| **Mã dự phòng** | Xem, thêm, chép mã dự phòng |
| **Ghim lên đầu** | Giữ tài khoản ở đầu danh sách |
| **Sửa** | Đổi tên, biểu tượng, nhãn, ghi chú, khoá |
| **Hiện mã QR** | Hiện mã QR chứa khoá để quét bằng ứng dụng khác |
| **Ẩn khỏi danh sách** | Chuyển sang mục **Tài khoản ẩn** |
| **Gửi sang máy khác** | Gửi riêng tài khoản này tới máy khác |
| **Cho mượn mã** | Đưa cho người khác các mã trong một khoảng thời gian |
| **Chọn nhiều** | Chọn thêm tài khoản để làm cùng lúc |
| **Chuyển vào thùng rác** | Giữ trong thùng rác 30 ngày rồi xoá hẳn |

Khi dịch vụ cấp khoá mới, mở **Sửa**, mục **Khoá và thiết lập mã**, rồi dán khoá mới. Bản cũ nằm trong thùng rác 30 ngày, phòng khi khoá mới không dùng được.

> Xoá một tài khoản khỏi ứng dụng không tắt 2FA ở dịch vụ. Hãy tắt 2FA ở dịch vụ trước rồi mới xoá.

## Nhãn, ghim và gom nhóm

| Chọn màu và biểu tượng cho nhãn | Xem trước khi đổi kiểu danh sách |
| --- | --- |
| ![Chọn màu và biểu tượng của nhãn](../images/mau-nhan.png) | ![Cài đặt kiểu danh sách có phần xem trước](../images/xem-truoc.png) |

- Gõ nhãn khi sửa tài khoản, cách nhau bằng dấu phẩy.
- **Quản lý nhãn** trong trình đơn cho đổi tên, gộp, xoá, chọn màu và biểu tượng của nhãn.
- Chọn từ hai nhãn trở lên thì chọn được cách lọc: **Có đủ các nhãn** hoặc **Có một trong các nhãn**.
- Nút sắp xếp có bốn thứ tự: **Thứ tự tự chọn**, theo tên, **Vừa dùng gần đây**, **Dùng nhiều nhất**.
- Gom nhóm **Theo nhãn** hoặc **Theo dịch vụ** để chia danh sách thành từng phần.

## Chuyển từ ứng dụng khác

Mở trình đơn, chọn **Nhập tài khoản**, rồi **Chọn tệp để nhập**. Ứng dụng tự nhận ra định dạng và cho xem lại trước khi thêm. Tệp chỉ được đọc trên máy bạn.

| Từ | Cần gì |
| --- | --- |
| Google Authenticator | Trong ứng dụng đó chọn chuyển mã, xuất mã, rồi quét lần lượt các mã QR |
| Aegis, 2FAS, Ente Auth, Bitwarden, andOTP, Stratum | Tệp xuất, có hoặc không có mật khẩu |
| KeePass, KeePassXC | Tệp `.kdbx` (KDBX 4, dùng mật khẩu, không dùng tệp khoá), hoặc tệp XML, CSV |
| 1Password | Tệp `.1pux` hoặc `.csv` |
| Proton Pass, Enpass, Keeper, 2FAuth, Dashlane | Tệp xuất không mã hoá |
| Proton Authenticator, LastPass, FreeOTP+, Raivo | Tệp xuất không có mật khẩu |
| Apple Passwords | Tệp CSV. Ứng dụng chỉ lấy cột mã 2FA |
| Ứng dụng khác | Danh sách liên kết `otpauth://` |
| Microsoft Authenticator, Authy | Hai ứng dụng này không cho xuất mã. Bạn phải vào từng dịch vụ để thiết lập lại |

Nhập xong, hãy xoá tệp xuất không có mật khẩu. Ai mở được tệp đó đều tạo được mã của bạn.

Kiểu đăng nhập "chấp thuận thông báo" của Microsoft dùng giao thức riêng nên ứng dụng không hỗ trợ. Tài khoản Microsoft vẫn dùng được với mã 6 số.

## Xuất và chuyển mã

Mở trình đơn, chọn **Xuất và chuyển mã**. Bấm **Tài khoản cần xuất** nếu chỉ muốn xuất một phần.

| Cách xuất | Dùng để | Có mật khẩu |
| --- | --- | --- |
| **Tệp sao lưu có mật khẩu** | Khôi phục vào HiTechCloud 2FA | Luôn có |
| Tệp cho Aegis, 2FAS, Bitwarden, Stratum, andOTP | Chuyển sang ứng dụng đó | Bạn chọn |
| **Chuyển bằng mã QR** | Google Authenticator và ứng dụng tương thích | Không |
| **Bảng CSV** | Mở bằng bảng tính, theo cột của 1Password | Không |
| **Ảnh mã QR (ZIP)** | Mỗi tài khoản một ảnh | Không |
| **Danh sách otpauth (văn bản)** | Định dạng chung | Không |
| **Bản in giấy (HTML)** | In ra rồi cất vào két | Không |

Ứng dụng báo trước những tài khoản mà ứng dụng nhận không đọc được, và chỉ xuất phần còn lại khi bạn đồng ý.

## Ghép hai máy

| Máy đã cài hiện mã | Máy mới nhập mã | So sáu chữ số |
| --- | --- | --- |
| ![Máy mời hiện mã QR](../images/ket-noi.png) | ![Máy mới nhập mã kết nối](../images/nhap-ma.png) | ![Hai máy cùng hiện sáu chữ số](../images/so-ma.png) |

1. Trên máy đã có tài khoản, mở **Thiết bị của bạn**, chọn **Hiện mã trên máy này**.
2. Bật **Luôn đồng bộ các máy** nếu muốn hai máy tự cập nhật cho nhau về sau.
3. Trên máy kia, chọn **Lấy từ máy đã cài** ở màn hình chào. Đã qua màn hình chào thì mở **Thiết bị của bạn**, chọn **Quét hoặc nhập mã của máy kia**.
4. Quét mã QR, hoặc gõ mã 14 ký tự.
5. Hai máy cùng hiện sáu chữ số. Giống nhau thì bấm đồng ý trên **cả hai** máy.

Khác số thì bấm **Không trùng, từ chối**, vì có thể có người khác đang cố kết nối. Mỗi mã dùng được một lần và hết hạn sau 5 phút.

Tài khoản của hai máy được gộp lại. Hai máy có cùng một khoá thì ứng dụng giữ một bản, bản kia vào thùng rác.

### Hai máy gặp nhau qua đường nào

| Tình huống | Đường đi | Cần gì |
| --- | --- | --- |
| Cùng Wi-Fi | Nối thẳng, không qua Internet | Mạng cho phép các máy thấy nhau |
| Khác mạng | Internet | Địa chỉ máy chủ kết nối |
| Không có mạng | Bluetooth | Bật Bluetooth ở cả hai máy |
| Hai máy Android ở cạnh nhau | Chạm NFC để đưa mã, rồi đi tiếp bằng một trong ba đường trên | Mở khoá cả hai, áp lưng vào nhau |

Bluetooth và NFC mới kiểm thử bằng thiết bị giả lập. Gặp trục trặc thì dùng Wi-Fi hoặc phát Wi-Fi từ điện thoại. iPhone không dùng được NFC trong ứng dụng. Máy Linux quét được mã của máy khác qua Bluetooth, nhưng máy khác không tìm thấy nó.

Sau khi ghép, danh sách **Máy đã ghép** cho biết kết nối nào **Chống được máy tính lượng tử**. Muốn có mức này, cả hai máy cần bản 1.6.0 trở lên. Nên quét QR hoặc chạm NFC thay vì gõ mã, vì mã QR còn chống được người đứng giữa.

### Chỉ gửi vài tài khoản

Nhấn giữ để chọn các tài khoản, bấm biểu tượng gửi, rồi ghép như trên. Máy nhận không gửi lại gì.

## Đồng bộ

Đồng bộ tắt sẵn. Mọi cách dưới đây đều mã hoá dữ liệu trên máy trước khi gửi.

| Cách | Hợp với | Điều kiện |
| --- | --- | --- |
| Trạm đồng bộ trên máy tính | Gia đình, văn phòng nhỏ | Cùng mạng nội bộ, máy tính đang mở ứng dụng, địa chỉ IP nên cố định |
| Máy chủ kết nối | Đồng bộ ngay ở mọi nơi | Có máy chủ do bạn hoặc người quản trị dựng |
| WebDAV, S3 | Đã có Nextcloud, NAS hoặc kho lưu trữ | Nhập địa chỉ và tài khoản một lần, máy khác nhận khi ghép |
| Google Drive, OneDrive, Dropbox | Đã dùng các dịch vụ này | Bản dựng có mã đăng ký, và đăng nhập trên từng máy |
| Thư mục trên máy tính | Syncthing, iCloud Drive, ổ mạng | Chỉ có trên máy tính |

Hai máy cùng sửa một tài khoản thì bản sửa sau được giữ. Tài khoản đã xoá ở máy này không bị máy khác đưa trở lại.

**Chi tiết đồng bộ** cho bạn tạm dừng, chọn đồng bộ ngay hoặc cách vài giờ, thử kết nối, sửa thông tin máy chủ và xem các lần gần đây.

## Sao lưu và khôi phục

### Sao lưu tự động

Mở **Sao lưu và đồng bộ**, bật **Sao lưu tự động**. Lần đầu, ứng dụng yêu cầu bạn đặt mật khẩu sao lưu.

**Tuỳ chọn sao lưu** gồm:

- **Khi nào sao lưu**: mỗi khi có thay đổi, mỗi ngày hoặc mỗi tuần.
- **Số bản giữ lại**: từ 5 đến 60, mặc định 10. Bản nhiều tài khoản nhất trong 90 ngày luôn được giữ.
- **Thư mục sao lưu thứ hai**: ghi thêm một bản sang ổ khác hoặc USB.
- Lời nhắc cất bản sao ngoài máy và lời nhắc thử lại mật khẩu sao lưu. Lời nhắc hiện ở đầu danh sách mã, không gửi thông báo.

Bản sao lưu nằm trên cùng máy thì mất theo máy. Hãy bật đồng bộ, hoặc thỉnh thoảng xuất một tệp rồi cất ở nơi khác.

### Xem và khôi phục từng phần

Mở **Các bản sao lưu trên máy**, chạm vào một bản. Ứng dụng so bản đó với dữ liệu đang dùng và cho bạn chọn từng mục cần khôi phục. Chỉ mục được chọn mới thay đổi. **Kiểm tra một tệp sao lưu** mở thử tệp ở nơi khác mà chưa thay đổi gì.

### Phiếu khôi phục khẩn cấp

Trang này để in ra giấy: cách lấy lại mã, nơi cất bản sao lưu, các dịch vụ đang dùng 2FA. Mặc định phiếu không chứa khoá, mã hay mật khẩu. Bạn có thể chọn in cả mật khẩu sao lưu, khi đó phải cất phiếu thật kỹ.

### Chia mảnh khôi phục

Mục này chia mật khẩu sao lưu thành nhiều mảnh. Ví dụ chia 3 mảnh và cần 2 mảnh để ghép lại. Giao mỗi mảnh cho một người, hoặc cất mỗi mảnh ở một nơi. Từng mảnh riêng lẻ không cho biết gì về mật khẩu.

Ghép lại bằng nút **Ghép các mảnh khôi phục** ở màn hình chào. Đổi mật khẩu sao lưu thì phải chia lại.

Android ghi được mảnh vào thẻ NFC loại NTAG215 trở lên. Thẻ không mã hoá, nên mỗi thẻ chỉ giữ một mảnh và cất riêng nhau.

## Mất máy, đổi máy, gỡ ứng dụng

| Tình huống | Việc cần làm |
| --- | --- |
| Đổi sang máy mới, máy cũ còn dùng được | Ghép hai máy, kiểm tra máy mới có đủ tài khoản, rồi mới gỡ ở máy cũ |
| Mất máy, còn máy khác đang dùng | Ghép máy mới với máy còn lại |
| Mất máy, có tệp `.htc2fa` | Cài ứng dụng, chọn **Khôi phục từ tệp sao lưu**, nhập mật khẩu sao lưu |
| Mất máy, có kho đám mây | Kết nối lại kho đó, nhập mật khẩu sao lưu |
| Android có sao lưu của Google | Cài lại ứng dụng. Ứng dụng tự mời khôi phục và hỏi mật khẩu sao lưu |
| Không còn máy và bản sao nào | Dùng mã dự phòng của từng dịch vụ, hoặc làm theo cách khôi phục tài khoản của dịch vụ đó |

Máy bị mất đang đồng bộ thì trên máy còn lại bấm **Ngắt kết nối**, **Đổi mật khẩu sao lưu**, rồi ghép lại các máy còn giữ. Với tài khoản quan trọng, hãy thiết lập lại 2FA ở dịch vụ. Ứng dụng không xoá được dữ liệu trên máy đã mất từ xa.

## Cho mượn mã

Khi cần người khác đăng nhập giúp, bạn đưa các mã của một khoảng thời gian mà không đưa khoá:

1. Mở bảng thao tác, chọn **Cho mượn mã**.
2. Chọn thời gian 5, 15, 30 hoặc 60 phút, bắt đầu ngay hoặc từ giờ khác.
3. Bấm **Chép danh sách mã** và gửi qua kênh riêng tư.

Người nhận chỉ đăng nhập được trong khoảng thời gian đó. Phiên đã đăng nhập thì vẫn còn, muốn chấm dứt hãy đăng xuất thiết bị ở trang của dịch vụ. Chỉ có với mã theo thời gian.

## Tiện ích trình duyệt

| Chọn tài khoản cho trang mới | Trang đã nhớ tài khoản |
| --- | --- |
| ![Bảng tiện ích ở trang chưa gắn tài khoản](../images/tien-ich-trang-moi.png) | ![Bảng tiện ích ở trang đã nhớ](../images/tien-ich-da-nho.png) |

Tiện ích dùng với Chrome, Edge, Brave, Opera từ bản 121 và Firefox từ bản 128, trên máy tính đang cài ứng dụng.

### Cài và kết nối

1. Trong ứng dụng mở **Tiện ích trình duyệt**, bấm **Mở thư mục tiện ích**. Trên Mac thì tải tệp ZIP ở trang phát hành và giải nén.
2. Chrome, Edge, Brave, Opera: mở `chrome://extensions`, bật **Chế độ nhà phát triển**, bấm **Tải tiện ích đã giải nén**, chọn thư mục đó.
3. Firefox: mở `about:debugging#/runtime/this-firefox`, bấm **Tải tiện ích tạm thời**, chọn `manifest.json`. Firefox gỡ tiện ích loại này mỗi khi đóng.
4. Trong ứng dụng bấm **Kết nối trình duyệt**, chép mã, rồi dán vào bảng của tiện ích.

### Dùng

| Phím hoặc nút | Việc |
| --- | --- |
| Ctrl Shift U, Mac là ⌘ Shift U | Mở bảng của tiện ích |
| Alt Shift F | Điền ngay, nếu trang đã gắn với đúng một tài khoản |
| Chuột phải, **Điền mã 2FA vào trang này** | Như trên |
| **Thêm tài khoản từ mã QR trên trang này** | Gửi mã QR đang hiện sang ứng dụng để thêm |

Lần đầu ở một trang, tiện ích hỏi bạn chọn tài khoản. Hãy đọc kỹ địa chỉ trước khi chọn, vì trang giả mạo thường có địa chỉ gần giống. Trang quen mà bỗng báo chưa gắn tài khoản thì dừng lại kiểm tra.

Trình duyệt chỉ nhận tên tài khoản và từng mã, không nhận khoá bí mật. Bật **Hỏi trước khi gửi mã** nếu muốn bấm đồng ý mỗi lần. Chi tiết ở [Tiện ích trình duyệt](../TIEN-ICH-TRINH-DUYET.md).

## Lấy mã nhanh không cần mở ứng dụng

| Nơi | Cách bật |
| --- | --- |
| Tiện ích màn hình chính Android | Bật **Lấy mã từ màn hình chính** trong **Cài đặt**, rồi thêm tiện ích HiTechCloud 2FA |
| Nhấn giữ biểu tượng ứng dụng, Android và iPhone | Bật cùng mục trên |
| Khay hệ thống Windows và Linux, thanh menu Mac | Bật **Chạy nền khi đóng cửa sổ** |
| Bảng cài đặt nhanh Android | Thêm ô HiTechCloud 2FA |

Tiện ích màn hình chính hiện tối đa tám tài khoản: tài khoản ghim đứng trước, rồi tới tài khoản hay dùng. Mục này tắt sẵn vì ai cầm máy cũng đọc được tên các tài khoản đó. Đang khoá thì phải mở khoá mới chép được mã. Tài khoản ẩn không bao giờ hiện ở đây.

## Khoá và riêng tư

| Tuỳ chọn | Tác dụng |
| --- | --- |
| **Mật khẩu ứng dụng** | Mã hoá khoá của kho bằng mật khẩu. Mức bảo vệ cao nhất. Ít nhất 8 ký tự |
| **Mở bằng khoá của máy** | Vân tay, khuôn mặt, Windows Hello hoặc mã PIN |
| **Tự khoá sau khi rời ứng dụng** | Ngay lập tức đến 10 phút, trên máy tính tới 60 phút. Mặc định 1 phút |
| **Khoá cùng máy tính** | Khoá ứng dụng khi khoá màn hình hoặc máy ngủ. Bật sẵn trên Windows, macOS, Linux |
| **Xoá mã khỏi bộ nhớ tạm** | Sau 15, 30 hoặc 60 giây. Mặc định 30 giây |
| **Chặn chụp màn hình** | Bật sẵn trên Android |
| **Ẩn mã** | Mã hiện dấu chấm, chạm mới thấy |
| **Tài khoản ẩn** | Không hiện ở danh sách và tìm kiếm. Phải mở khoá thêm một lần để xem |
| **Xoá dữ liệu sau 10 lần nhập sai** | Tắt sẵn. Bản sao lưu vẫn còn |

Nhập sai mật khẩu ứng dụng từ lần thứ năm thì phải chờ: 30 giây, rồi 1, 2, 5 và 15 phút.

**Nhật ký bảo mật** ghi lần nhập sai, lần xuất mã, cho mượn mã và ghép máy. Nhật ký chỉ nằm trên máy này và lưu ra được tệp CSV.

**Kiểm tra bảo mật** chấm các mục: khoá ứng dụng, sao lưu, bản sao ở nơi khác, khoá yếu, tài khoản trùng, mã dự phòng thiếu hoặc sắp hết, tài khoản hơn một năm chưa dùng. Chạm vào mục chưa đạt để xử lý.

## Cài đặt giao diện

| Trang cài đặt | Hiển thị | Chạm, vuốt và chép |
| --- | --- | --- |
| ![Trang cài đặt](../images/cai-dat.png) | ![Cài đặt hiển thị](../images/hien-thi.png) | ![Cài đặt chạm và vuốt](../images/thao-tac.png) |

- **Giao diện**: theo hệ thống, sáng hoặc tối. Có thêm **Nền đen tuyền** và **Tương phản cao**.
- **Màu nhấn**: 11 màu có sẵn hoặc tự chọn màu.
- **Kiểu danh sách**: **Thẻ**, **Danh sách gọn**, **Lưới ô**.
- **Kiểu đếm giờ**: **Vòng tròn**, **Thanh ngang**, **Chỉ hiện số**.
- **Cỡ mã**: **Vừa**, **Lớn**, **Rất lớn**.
- **Khi chạm vào tài khoản**: chép mã, chạm hai lần mới chép, hoặc mở mã phóng to.
- **Tự chép mã kế tiếp**: khi mã hiện tại sắp hết hạn, ứng dụng chép luôn mã sau.
- **Ngôn ngữ**: 16 ngôn ngữ, hoặc theo hệ thống.
- **Biểu tượng ứng dụng**: năm mẫu trên Android và iPhone.

![Năm biểu tượng ứng dụng](../images/bieu-tuong-ung-dung.png)

## Các công cụ khác

| Công cụ | Việc |
| --- | --- |
| **Bật 2FA ở đâu** | Danh bạ 205 dịch vụ, mở thẳng trang cài đặt 2FA |
| **Đối chiếu mã** | Gõ mã đang hiện ở máy khác để biết nó thuộc tài khoản nào và đồng hồ hai máy lệch bao nhiêu |
| **Tạo mật khẩu** | Mật khẩu ngẫu nhiên, cụm từ dễ gõ, mã PIN, tên đăng nhập. Tạo trên máy, không lưu lại |
| **Kiểm tra mật khẩu** | Độ mạnh, vì sao yếu, đã từng bị lộ chưa. Phần tra lộ chỉ chạy khi bạn bấm |
| **Xem và tạo mã QR 2FA** | Xem bên trong một mã QR, hoặc tạo khoá mới cho dịch vụ bạn tự dựng |
| **Thống kê sử dụng** | Số lần chép mã trong 30 ngày. Chỉ nằm trên máy này |
| **Chỉnh giờ cho mã** | Bù phần lệch của đồng hồ máy |

## Phím tắt trên máy tính

| Windows, Linux | macOS | Việc |
| --- | --- | --- |
| Ctrl F | ⌘ F | Tìm |
| Ctrl K | ⌘ K | Tìm nhanh tài khoản, trang, cài đặt |
| Ctrl Shift H | ⌘ Shift H | Che hoặc hiện mọi mã |
| Mũi tên, Enter | Mũi tên, Enter | Di chuyển, chép mã |
| Ctrl 1 đến 9 | ⌘ 1 đến 9 | Chép mã theo thứ tự trong danh sách |
| Ctrl N | ⌘ N | Thêm tài khoản |
| Ctrl L | ⌘ L | Khoá ngay |
| Ctrl , | ⌘ , | Cài đặt |
| Ctrl Shift F2, chỉ Windows | ⌥ ⌘ 2 | Mở ứng dụng từ bất cứ đâu, khi đang chạy nền |

## Khi gặp trục trặc

| Hiện tượng | Cách xử lý |
| --- | --- |
| Dịch vụ báo mã sai | Bấm **Chỉnh giờ cho mã** trong **Cài đặt**. Mã phụ thuộc vào đồng hồ máy |
| Chỉnh giờ rồi vẫn sai | Dùng **Đối chiếu mã** với máy khác. Không khớp thì khoá đã đổi, cần thiết lập lại ở dịch vụ |
| Hai máy không thấy nhau | Kiểm tra cùng Wi-Fi. Windows: cho phép qua tường lửa. iPhone và Mac: bật quyền mạng cục bộ |
| Wi-Fi công cộng không ghép được | Mạng đó chặn các máy nói chuyện với nhau. Phát Wi-Fi từ điện thoại hoặc dùng máy chủ kết nối |
| "Không có máy nào đang chờ với mã này" | Mã hết hạn hoặc gõ sai. Bấm **Tạo mã mới** trên máy mời |
| Tiện ích báo không thấy ứng dụng | Mở ứng dụng trên cùng máy tính. Xem trình duyệt còn trong danh sách ở trang **Tiện ích trình duyệt** không |
| Tiện ích báo ứng dụng đang khoá | Mở khoá ứng dụng. Gặp thường xuyên thì tăng thời gian tự khoá |
| Trạm đồng bộ ngưng sau khi máy tính đổi địa chỉ IP | Đặt IP cố định ở bộ phát Wi-Fi, rồi ngắt kết nối và ghép lại |
| Đồng bộ báo lỗi | Mở **Chi tiết đồng bộ**, bấm **Thử kết nối**, xem các lần gần đây |
| "Cần khôi phục dữ liệu" khi mở ứng dụng | Khoá trong máy không còn, thường do vừa cài lại. Khôi phục từ tệp sao lưu hoặc từ máy khác |
| Không thấy biểu tượng ở khay trên GNOME | Cài tiện ích mở rộng AppIndicator |
| Không quét được mã trên màn hình Mac | Cho phép ứng dụng ghi màn hình trong Cài đặt hệ thống, Quyền riêng tư và bảo mật |

## Hỏi đáp

**Ứng dụng có cần mạng không?** Không. Mã tạo ngay trên máy. Mạng chỉ dùng khi bạn ghép máy, đồng bộ, chỉnh giờ, xem bản mới hoặc tra mật khẩu đã lộ.

**HiTechCloud có xem được mã của tôi không?** Không. Ứng dụng không có tài khoản và không gửi khoá đi đâu. Dữ liệu đồng bộ đã mã hoá trước khi rời máy.

**Tôi quên mật khẩu ứng dụng thì sao?** Cài lại rồi khôi phục từ bản sao lưu, máy khác hoặc kho đồng bộ. Không có cách mở kho cũ khi quên mật khẩu.

**Tôi quên mật khẩu sao lưu thì sao?** Nếu ứng dụng còn mở được, hãy đặt mật khẩu sao lưu mới ngay. Nếu không, bản sao lưu cũ không mở được nữa, trừ khi bạn đã chia mảnh khôi phục.

**Để mã trên máy tính có an toàn không?** Kho trên máy tính cũng được mã hoá và tự khoá. Tuy vậy, máy tính vừa giữ mật khẩu vừa giữ mã thì phần mềm độc hại trên máy đó lấy được cả hai. Tài khoản rất quan trọng nên để mã ở điện thoại riêng.

**Ứng dụng có thay được passkey không?** Không. Mã 6 số vẫn có thể bị lừa gõ vào trang giả. Dịch vụ nào có passkey thì nên dùng passkey.

**Có phải trả tiền không?** Tệp cài và mã nguồn đăng công khai trên GitHub theo giấy phép MITNC-1.0. Xem [LICENSE](../../LICENSE).

**Tìm hỗ trợ ở đâu?** [support.hitechcloud.vn](https://support.hitechcloud.vn), hoặc mục Issues của [kho mã trên GitHub](https://github.com/hitechcloudvn/2fa). Lỗi bảo mật thì báo riêng theo [chính sách bảo mật](../../SECURITY.md).
