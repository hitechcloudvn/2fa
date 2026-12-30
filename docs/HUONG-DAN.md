# Hướng dẫn sử dụng

- [Bắt đầu](#bắt-đầu)
- [Cài trên Linux](#cài-trên-linux)
- [Thêm tài khoản](#thêm-tài-khoản)
- [Chuyển từ ứng dụng khác](#chuyển-từ-ứng-dụng-khác)
- [Kết nối thiết bị](#kết-nối-thiết-bị)
- [Đồng bộ và sao lưu](#đồng-bộ-và-sao-lưu)
- [Gỡ cài đặt, mất máy, đổi máy](#gỡ-cài-đặt-mất-máy-đổi-máy)
- [Lấy mã từ màn hình chính](#lấy-mã-từ-màn-hình-chính)
- [Chạy nền trên máy tính](#chạy-nền-trên-máy-tính)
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

## Cài trên Linux

Debian, Ubuntu, Mint: tải tệp `.deb`, bấm đúp để cài, hoặc chạy ở thư mục chứa tệp:

```bash
sudo apt install ./hitechcloud-2fa-linux-x64.deb
```

Fedora, Arch và các bản khác: cài GTK 3 và libsecret, giải nén tệp rồi chạy `usr/lib/hitechcloud-2fa/hitechcloud_2fa`.

```bash
ar x hitechcloud-2fa-linux-x64.deb && tar -xf data.tar.xz
```

## Thêm tài khoản

Bấm **Thêm**, rồi chọn cách:

- **Quét mã QR** bằng camera (điện thoại và macOS).
- **Nhập khoá thiết lập** khi dịch vụ đưa một chuỗi chữ và số.
- **Chọn ảnh có mã QR**, một hoặc nhiều ảnh cùng lúc, hoặc **Dán từ bộ nhớ tạm**: chụp màn hình mã QR trên máy tính rồi dán thẳng vào.
- **Quét mã trên màn hình** (Windows, macOS, Linux): tìm mã QR đang hiện trong trình duyệt hoặc cửa sổ khác.
- Kéo ảnh mã QR hoặc tệp sao lưu vào cửa sổ ứng dụng trên máy tính.
- Android: trong thư viện ảnh hoặc ứng dụng khác, chia sẻ ảnh mã QR sang HiTechCloud 2FA.
- Bấm **Thêm tài khoản từ mã QR trên trang này** trong tiện ích trình duyệt.
- Bấm vào liên kết `otpauth://` trong ứng dụng khác. Ứng dụng luôn hỏi lại trước khi thêm.

- Android: **Đọc thẻ NFC** có sẵn tài khoản.

Trước khi lưu, ô **Thử mã trước khi dùng** cho gõ mã đang hiện ở nơi khác để biết khoá và thiết lập đã đúng chưa.

Dịch vụ cấp mã dự phòng thì mở bảng thao tác của tài khoản, chọn **Mã dự phòng** và dán vào. Dán cả đoạn văn cũng được, ứng dụng tự nhận ra các mã.

Dịch vụ cấp khoá mới cho tài khoản đang có: mở trang sửa, mục **Khoá và thiết lập mã**. Bản cũ nằm trong thùng rác 30 ngày.

## Chuyển từ ứng dụng khác

| Từ | Cách nhập |
| --- | --- |
| Google Authenticator | Quét mã QR "Chuyển mã", gồm cả lô nhiều mã QR |
| Aegis, 2FAS, Ente Auth, Bitwarden, andOTP | Tệp xuất, có hoặc không có mật khẩu |
| Stratum, 1Password (.1pux), Proton Pass, Enpass, Keeper, 2FAuth, Dashlane | Tệp xuất. Riêng Stratum đọc được cả tệp có mật khẩu |
| KeePass, KeePassXC | Chọn thẳng tệp `.kdbx` (KDBX 4, mở bằng mật khẩu, không dùng tệp khoá), hoặc tệp XML, CSV |
| Proton Authenticator, LastPass, FreeOTP+, Raivo | Tệp xuất không mật khẩu |
| Apple Passwords, 1Password | Tệp CSV, chỉ lấy cột mã 2FA |
| Ứng dụng khác | Danh sách `otpauth://` |
| Microsoft Authenticator, Authy | Hai ứng dụng này **không cho xuất mã**. Ứng dụng hướng dẫn thiết lập lại từng tài khoản |

Chiều ngược lại, mục **Xuất và chuyển mã** có: mã QR cho Google Authenticator, tệp cho Aegis, 2FAS, Bitwarden, Stratum và andOTP (có hoặc không có mật khẩu), bảng CSV theo cột của 1Password, ZIP ảnh mã QR, danh sách `otpauth://` và bản HTML để in. Chọn được tài khoản cần xuất.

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
| Không có mạng nào | Bluetooth, tự dùng khi Wi-Fi và Internet không được. Máy Linux quét được mã của máy khác nhưng máy khác không tìm thấy nó |
| Hai điện thoại Android | Mở khoá cả hai, một máy hiện mã rồi áp lưng vào nhau (NFC). Máy kia hỏi trước, sau đó vẫn so sáu số |
| Khác mạng | Qua [máy chủ kết nối](MAY-CHU-KET-NOI.md), khai báo ở cả hai máy khi gõ mã tay. Quét QR thì máy quét không cần khai báo |

Màn hình ghép cho biết kết nối có **chống được máy tính lượng tử** không. Muốn có thì cả hai máy dùng bản 1.6.0 trở lên. Nên quét QR hoặc chạm NFC hơn là gõ mã tay, vì mã QR còn chống được người đứng giữa.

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

**Sao lưu tự động** ghi một bản mỗi khi dữ liệu đổi và giữ 10 bản gần nhất. **Tuỳ chọn sao lưu** cho đổi lịch, giữ 5 đến 60 bản, và ghi thêm một bản sang thư mục thứ hai như USB. Bản nhiều tài khoản nhất trong 90 ngày không bao giờ bị dọn. Nhiều máy ghi chung một thư mục cũng được, mỗi máy giữ tệp của mình. Mục **Các bản sao lưu trên máy** cho xem bên trong từng bản, so với dữ liệu đang dùng và chọn mục cần khôi phục.

**Phiếu khôi phục khẩn cấp** là trang để in: cách lấy lại mã khi mất máy, nơi cất bản sao lưu, các dịch vụ đang dùng 2FA.

### Lỡ quên mật khẩu sao lưu

Không ai khôi phục được, kể cả HiTechCloud. Phòng trước bằng **Chia mảnh khôi phục**: mật khẩu được chia thành 3 mảnh chẳng hạn, 2 mảnh bất kỳ ghép lại là ra. Giao mỗi mảnh cho một người hoặc cất một nơi. Từng mảnh riêng lẻ không cho biết gì.

Android ghi được mảnh vào thẻ NFC loại NTAG215 trở lên. Thẻ không mã hoá, nên mỗi thẻ chỉ giữ một mảnh và cất riêng nhau.

Ghép lại bằng nút **Ghép các mảnh khôi phục** ở màn hình chào.

## Gỡ cài đặt, mất máy, đổi máy

Gỡ ứng dụng thì mã trên máy đó mất theo. Lấy lại bằng một trong các cách:

- **Còn máy khác đang dùng:** kết nối lại bằng mã QR.
- **Có tệp `.htc2fa`:** chọn **Khôi phục từ tệp sao lưu** ở màn hình chào.
- **Đang dùng kho đám mây:** kết nối lại kho đó, nhập mật khẩu sao lưu.
- **Android có bật sao lưu của Google:** cài lại, ứng dụng tự mời khôi phục và hỏi mật khẩu.

**Mất một máy đang đồng bộ:** kẻ cầm máy vẫn phải qua khoá ứng dụng. Để máy đó không nhận thay đổi mới, trên máy còn lại bấm **Ngắt kết nối**, **Đổi mật khẩu sao lưu**, rồi kết nối các máy còn giữ lại từ đầu. Với tài khoản quan trọng, hãy vào từng dịch vụ và thiết lập lại 2FA.

## Lấy mã từ màn hình chính

<img src="images/man-hinh-chinh.png" width="62%" alt="Tiện ích màn hình chính trên Android, nền sáng và nền tối">

Bật **Lấy mã từ màn hình chính** trong **Cài đặt** (Android, iPhone, iPad). Tắt sẵn, vì ai cầm máy cũng đọc được tên các tài khoản này.

- **Android:** nhấn giữ màn hình chính, chọn **Tiện ích**, tìm **HiTechCloud 2FA** rồi kéo ra. Kéo cao thêm để thấy nhiều tài khoản hơn, tối đa tám.
- **Nhấn giữ biểu tượng ứng dụng** cũng thấy vài tài khoản đầu.

- **Android:** tiện ích thứ hai là **Nút bấm nhanh**: quét, tạo mật khẩu, khoá.

Chạm vào một tên là chép mã. Trên Android, ứng dụng tự lui về để bạn dán luôn. Đang khoá thì phải mở khoá trước. Tài khoản ghim đứng đầu, rồi tới tài khoản hay dùng. Tài khoản ẩn không bao giờ hiện ở đây.

## Chạy nền trên máy tính

Bật **Chạy nền khi đóng cửa sổ** trong **Cài đặt**. Đóng cửa sổ thì ứng dụng nằm ở khay hệ thống của Windows và Linux hoặc trên thanh menu của Mac, tiện ích trình duyệt vẫn lấy được mã. Muốn tắt hẳn thì bấm vào biểu tượng đó rồi chọn **Thoát**.

Bấm vào biểu tượng ở khay hoặc thanh menu là thấy tài khoản ghim và hay dùng, chọn một tên là chép mã. Đang khoá thì không có tên nào.

**Ctrl Shift F2** trên Windows, **⌥⌘2** trên Mac, mở ứng dụng từ bất cứ đâu và đặt sẵn con trỏ vào ô tìm. Trên Windows, bật thêm **Khởi động cùng Windows** để ứng dụng nằm sẵn ở khay khi mở máy. Linux và macOS 13 trở lên cũng có. GNOME cần tiện ích mở rộng AppIndicator mới hiện khay.

Bật **Thu nhỏ sau khi chép** thì cửa sổ tự ẩn ngay khi chép mã xong.

**Cập nhật:** **Cài đặt**, **Xem có bản mới**. Trên Windows, ứng dụng tải bản mới, đối chiếu mã kiểm tra, cài rồi tự mở lại.

## Điền mã trong trình duyệt

Trên máy tính, tiện ích cho Chrome, Edge, Brave, Opera và Firefox lấy mã từ ứng dụng rồi điền vào trang web. Cách cài và kết nối ở [Tiện ích trình duyệt](TIEN-ICH-TRINH-DUYET.md).

## Cho mượn mã

Cần nhờ người khác đăng nhập giúp mà không muốn đưa khoá: mở bảng thao tác của tài khoản, chọn **Cho mượn mã**, chọn thời gian từ 5 đến 60 phút, bắt đầu ngay hoặc từ một giờ khác, rồi **Chép danh sách mã** gửi cho người đó.

Người nhận chỉ đăng nhập được trong khoảng thời gian ấy. Nhưng phiên đã đăng nhập thì vẫn còn, muốn chấm dứt hãy đăng xuất các thiết bị ở trang của dịch vụ. Chỉ có với mã theo thời gian.

## Khoá và riêng tư

| Tuỳ chọn | Tác dụng |
| --- | --- |
| Mật khẩu ứng dụng | Khoá giải mã được bọc bằng mật khẩu. Đây là mức bảo vệ cao nhất |
| Mở bằng khoá của máy | Vân tay, khuôn mặt hoặc mã PIN của máy. Đã đặt mật khẩu ứng dụng thì phải nhập mật khẩu mới bật được |
| Tự khoá sau khi rời ứng dụng | Ngay lập tức đến 10 phút sau khi rời ứng dụng, trên máy tính tới 60 phút |
| Khoá cùng máy tính | Windows, macOS và Linux. Khoá ứng dụng ngay khi khoá màn hình hoặc máy ngủ. Bật sẵn |
| Hỏi trước khi gửi mã | Mỗi lần trình duyệt lấy mã phải bấm đồng ý. Nằm trong trang Tiện ích trình duyệt |
| Xoá dữ liệu sau 10 lần nhập sai | Tắt sẵn. Bản sao lưu vẫn còn |
| Tài khoản ẩn | Không hiện ở danh sách và tìm kiếm, phải mở khoá thêm một lần mới xem được |
| Ẩn mã | Mã hiện dấu chấm, chạm mới thấy |
| Che mọi mã và tên | Bấm hình con mắt ở đầu danh sách, hợp khi chiếu màn hình |
| Chặn chụp màn hình | Android và HarmonyOS |
| Xoá mã khỏi bộ nhớ tạm | Tự xoá mã đã chép sau 15 đến 60 giây |

Trang **Kiểm tra bảo mật** chỉ ra khoá yếu, tài khoản trùng, chỗ chưa sao lưu. **Gộp các mục trùng** ở cuối trang giữ mỗi khoá một mục, kèm đủ nhãn, ghi chú và mã dự phòng. **Nhật ký bảo mật** ghi lần nhập sai mật khẩu, lần xuất hay cho mượn mã, các máy và trình duyệt đã kết nối.

## Mẹo dùng nhanh

- Gõ vài chữ rồi nhấn **Enter**: chép luôn mã đầu tiên. Không cần gõ dấu, trên máy tính cũng không cần bấm vào ô tìm.
- Nhấn giữ một thẻ để chọn nhiều, rồi ghim, ẩn, gắn nhãn, gửi hoặc xoá cùng lúc.
- Nút sắp xếp có cả **Theo nhãn** và **Theo dịch vụ** để chia danh sách thành từng nhóm.
- **Cài đặt**, **Cỡ mã** để chữ số lớn hơn.
- **Bật 2FA ở đâu** trong trình đơn mở thẳng trang cài đặt của 205 dịch vụ.
- Vuốt thẻ sang hai bên để chép mã kế tiếp hoặc sửa. Đổi việc của từng chiều ở **Cài đặt**, **Chạm, vuốt và chép**.
- **Cài đặt**, **Kiểu danh sách** có thẻ, thẻ gọn và lưới ô. **Biểu tượng ứng dụng** có năm mẫu trên Android và iPhone.
- **Quản lý nhãn**: chạm vào nhãn để chọn màu và biểu tượng.
- **Kiểm tra mật khẩu** trong trình đơn: độ mạnh, và đã từng bị lộ chưa.
- Android: nhấn giữ biểu tượng ứng dụng để quét mã ngay, hoặc thêm ô HiTechCloud 2FA vào bảng cài đặt nhanh.
- **Đối chiếu mã** trong trình đơn: gõ mã đang hiện ở máy khác để biết nó thuộc tài khoản nào và đồng hồ hai máy lệch bao nhiêu.
- **Tạo mật khẩu**, **Cụm từ dễ gõ**: hợp với mật khẩu phải tự gõ.
- Sửa tài khoản, **Đổi biểu tượng**, **Chọn ảnh** để dùng logo của riêng bạn.
- Số nhỏ cạnh tên hiện ra khi mã sắp hết hạn: đó là mã kế tiếp.

| Phím (Windows, Linux) | Phím (macOS) | Việc |
| --- | --- | --- |
| Ctrl F | ⌘ F | Tìm |
| Ctrl K | ⌘ K | Tìm nhanh tài khoản, trang, cài đặt |
| Ctrl Shift H | ⌘ Shift H | Che hoặc hiện mọi mã |
| Mũi tên, Enter | Mũi tên, Enter | Di chuyển trong danh sách, chép mã |
| Ctrl 1 đến 9 | ⌘ 1 đến 9 | Chép mã theo thứ tự trong danh sách |
| Ctrl N | ⌘ N | Thêm |
| Ctrl L | ⌘ L | Khoá ngay |
| Ctrl , | ⌘ , | Cài đặt |
| Ctrl Shift F2, chỉ Windows | ⌥ ⌘ 2 | Mở từ bất cứ đâu, khi đang chạy nền |

## Khi gặp trục trặc

| Hiện tượng | Cách xử lý |
| --- | --- |
| Dịch vụ báo mã sai | **Cài đặt**, **Chỉnh giờ cho mã**. Mã phụ thuộc vào đồng hồ. Có máy khác đang đúng giờ thì dùng **Đối chiếu mã** để biết lệch bao nhiêu |
| Không tới được máy kia | Kiểm tra hai máy chung mạng Wi-Fi. Trên Windows, cho phép ứng dụng khi tường lửa hỏi. Trên iPhone và Mac, bật quyền Mạng cục bộ |
| "Không có máy nào đang chờ với mã này" | Mã đã hết hạn hoặc gõ sai. Bấm **Tạo mã mới** trên máy mời |
| Tiện ích báo không thấy ứng dụng | Mở ứng dụng trên cùng máy tính, xem trình duyệt còn trong danh sách ở trang **Tiện ích trình duyệt** không |
| Trạm đồng bộ ngưng sau khi máy tính đổi địa chỉ IP | Đặt IP cố định trong bộ phát Wi-Fi, rồi ngắt kết nối trên điện thoại và ghép lại |
| Báo khoá trong máy không còn | Mở bằng mật khẩu ứng dụng, hoặc khôi phục từ bản sao lưu |

## Cài tệp IPA lên iPhone

Ứng dụng chưa có trên App Store. Tệp `hitechcloud-2fa-ios-unsigned.ipa` chưa ký, nên phải ký bằng một chứng chỉ Apple rồi mới cài được.

| Cách | Dùng được bao lâu | Công cụ |
| --- | --- | --- |
| Chứng chỉ Apple Developer theo từng máy, tự có hoặc mua của dịch vụ như [chungchi.store](https://chungchi.store/) | Tới một năm, nếu chứng chỉ không bị thu hồi | ESign, GBox, KSign ngay trên iPhone |
| Tài khoản Apple miễn phí | 7 ngày, sau đó ký lại | Sideloadly, AltStore trên máy tính |

**Ký bằng ESign:**

1. Cài ESign và nhận tệp chứng chỉ theo hướng dẫn của nơi bán. Bật **Chế độ nhà phát triển** trên iPhone.
2. Trong ESign, nhập tệp `.p12`, tệp `.mobileprovision` và mật khẩu chứng chỉ.
3. Nhập tệp IPA, bấm ký rồi cài. Giữ nguyên mã gói `vn.hitechcloud.authenticator`, để lần sau cài đè được lên bản cũ.

**Quyền cần có:** chỉ Keychain (`keychain-access-groups`, `application-identifier`), hồ sơ của các dịch vụ trên đều có sẵn. Camera, Face ID, ảnh và mạng nội bộ do iPhone hỏi khi dùng tới. Ứng dụng không dùng thông báo đẩy, VPN, iCloud, App Groups hay HealthKit, nên hồ sơ có hay không cũng không ảnh hưởng.

**Để không mất mã**, làm ngay sau khi cài:

- Bật **Sao lưu tự động**. Các bản sao lưu nằm trong ứng dụng **Tệp**, mục **Trên iPhone**, thư mục **HiTechCloud 2FA**, **Backups**.
- Đặt **Mật khẩu ứng dụng**. Khoá của kho khi đó không nằm trong Keychain, nơi các ứng dụng ký cùng chứng chỉ có thể dùng chung.
- Nên ký ngay trên máy bằng ESign thay vì tải tệp IPA lên trang ký trực tuyến, để không ai chen vào giữa được.

**Chứng chỉ bị thu hồi hoặc hết hạn** thì ứng dụng không mở được. **Đừng gỡ ra vội.** Mở ứng dụng **Tệp**, chép thư mục **Backups** sang chỗ khác trước. Sau đó cài bản ký bằng chứng chỉ mới và chọn **Khôi phục từ tệp sao lưu**.
