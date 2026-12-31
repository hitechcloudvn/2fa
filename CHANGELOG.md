# Các phiên bản

## 1.6.1

**Có bản cho Microsoft Store trên Windows.** Các hệ khác không đổi so với 1.6.0, đang dùng 1.6.0 thì không cần cập nhật.

- **Gói MSIX cho Microsoft Store.** Cài và cập nhật qua Store, có chữ ký của Microsoft nên Windows không hiện cảnh báo khi cài.
- **Chuyển từ bản cài thường sang bản Store không phải nhập lại mã.** Lần mở đầu tiên, ứng dụng chép kho đang có sang. Kho cũ để nguyên, thấy đủ mã rồi hãy gỡ bản cũ.
- **Gỡ bản Store thì Windows xoá luôn dữ liệu của ứng dụng.** Hãy sao lưu trước khi gỡ.

Tệp `hitechcloud-2fa-microsoft-store.msixupload` chỉ để tải lên Partner Center, không cài trực tiếp được. Cài tay thì dùng `hitechcloud-2fa-windows-setup.exe`.

## 1.6.0

Hơn 50 tính năng mới, và **nên cập nhật ngay**: ở bản cũ, sửa tên một tài khoản có thể làm mất mã dự phòng của nó. Vài lỗi mất dữ liệu khác cũng đã được sửa, xem phần **Đã sửa**.

### Ghép máy qua Bluetooth và NFC, chống máy tính lượng tử

- **Ghép hai máy qua Bluetooth** khi không có mạng nào. Wi-Fi và Internet vẫn được thử trước. Rớt sóng thì tự nối lại, có thanh tiến độ. Bluetooth đang tắt hoặc chưa được phép thì ứng dụng nói rõ và mở đúng trang cài đặt.
- **Android: chạm hai điện thoại vào nhau để ghép.** Máy kia hỏi trước, rồi hai bên vẫn so sáu số.
- **Android: thẻ NFC.** Đọc tài khoản từ thẻ, luôn cho xem lại trước khi thêm. Ghi mảnh khôi phục vào thẻ và đọc lại khi ghép mảnh.
- **Khoá phiên lai X25519 và ML-KEM-768** khi ghép bằng mã QR, NFC hoặc Bluetooth. Người ghi lại đường truyền hôm nay không giải được bằng máy tính lượng tử sau này. Hai máy đều phải dùng bản 1.6.0, màn hình ghép cho biết có được bảo vệ hay không.
- **Danh sách máy đã ghép** và **tên riêng cho từng máy**.

### Giao diện

- Ba kiểu danh sách: thẻ, thẻ gọn, **lưới ô**. Lưới tự chia cột theo bề rộng màn hình.
- **Vuốt thẻ** sang hai bên để chép mã kế tiếp, ghim, sửa hoặc xoá. Chọn được việc cho từng chiều, và chọn được khi chạm thẻ thì làm gì.
- **Tìm nhanh Ctrl K** (⌘ K trên Mac): chép mã, mở trang hoặc tới đúng mục cài đặt.
- **Che mọi mã và tên** bằng một lần bấm vào hình con mắt. Chạm thẻ nào thì chỉ thẻ đó hiện.
- Cửa sổ rộng có **khung chi tiết** bên cạnh danh sách. Phím mũi tên để di chuyển, Enter để chép, rê chuột hiện nút nhanh.
- Mỗi nhãn có **màu và biểu tượng** riêng. Lọc nhiều nhãn cùng lúc, thêm mục **Vừa dùng**. Nhóm gập lại được.
- Thêm sáu màu nhấn, **màu tự chọn** và **tương phản cao**. Đếm giờ kiểu vòng, thanh hoặc chỉ số.
- Mã sắp hết hạn thì **tự chép mã kế tiếp**, nếu bạn bật. Rung nhẹ khi chép, trên điện thoại.
- **Cài đặt** và **Khoá ngay** luôn nằm cuối trình đơn, không phải cuộn. Cài đặt chia nhóm, có ô tìm và thẻ mẫu đổi ngay theo lựa chọn.
- **Hình minh hoạ mới** theo màu nhấn và nền sáng tối.

### Thêm và quản lý tài khoản

- **634 dịch vụ có biểu tượng** (trước đây khoảng 80), tự đoán theo tên và tên miền. Bộ chọn có tìm và lọc.
- **Bật 2FA ở đâu** có 205 dịch vụ (trước đây 65), cho biết bạn đã thêm dịch vụ nào.
- **Thử mã trước khi lưu**, để biết khoá đúng hay sai ngay lúc thêm. Đổi được khoá và loại mã của tài khoản đang có, bản cũ nằm trong thùng rác 30 ngày.
- **Xem và tạo mã QR 2FA**: xem bên trong một mã QR mà không thêm, hoặc tạo khoá mới.
- **Kiểm tra mật khẩu**: độ mạnh, lý do yếu, và đã từng bị lộ chưa. Phần tra lộ dùng Have I Been Pwned, chỉ gửi 5 ký tự đầu của mã băm.
- Tạo **mã PIN** và **tên đăng nhập**.
- Mã dự phòng: dán cả đoạn văn, chép hết hoặc in, báo khi sắp hết.
- Kiểm tra bảo mật mở thẳng tới từng tài khoản, bỏ qua được từng mục. Thùng rác chọn được nhiều mục. Thêm **Thống kê sử dụng**, chỉ nằm trên máy.

### Sao lưu và chuyển ứng dụng

- **Xuất sang Aegis, 2FAS, Bitwarden, Stratum, andOTP** có mật khẩu, bảng CSV của 1Password, hoặc ZIP ảnh mã QR. Chọn được tài khoản cần xuất.
- **Nhập thêm từ** KeePass, 1Password (.1pux), Proton Pass, Enpass, Keeper, 2FAuth, Dashlane và Stratum có mật khẩu. Nhập nhiều tệp một lượt.
- **Xem bên trong bản sao lưu trước khi khôi phục**, chọn từng mục cần lấy lại. Thử mở mọi bản để chắc là còn dùng được.
- Chọn lịch sao lưu và số bản giữ lại. Bản đầy đủ nhất trong 90 ngày không bao giờ bị dọn. Ghi thêm một bản sang **thư mục thứ hai**, ví dụ USB.
- **Phiếu khôi phục khẩn cấp** để in, và lời nhắc cất bản sao ngoài máy, thử lại mật khẩu sao lưu.
- Đồng bộ: tạm dừng, chạy theo giờ, xem các lần gần đây, thử và sửa thông tin máy chủ. Nhật ký lọc được và lưu ra CSV.

### Từng hệ điều hành

- **Linux:** nằm ở khay hệ thống, khởi động cùng máy, khoá khi máy khoá hoặc ngủ, mở liên kết `otpauth://`.
- **Quét mã QR trên màn hình** nay có cả trên Mac và Linux.
- **Mac:** khởi động cùng máy từ macOS 13, việc nhanh khi bấm chuột phải vào biểu tượng ở Dock. **Windows:** việc nhanh ở thanh tác vụ.
- **Android và iPhone:** chọn một trong năm biểu tượng ứng dụng, có một biểu tượng không mang logo.
- **Android:** tiện ích theo màu hình nền và chia hai cột, tiện ích hàng nút, ô **Khoá ngay** trong bảng cài đặt nhanh. **iPhone:** nhấn giữ biểu tượng có thêm việc hay làm.
- **Tiện ích trình duyệt:** trang cài đặt riêng, đi bằng phím mũi tên, quên tài khoản chọn nhầm cho một trang, tự bấm gửi sau khi điền (tắt sẵn).

### Đã sửa

- **Sửa tài khoản làm mất mã dự phòng**, hiện lại tài khoản đang ẩn và lùi bộ đếm HOTP.
- Ghim, ẩn hoặc xoá có thể ghi đè thay đổi vừa đồng bộ từ máy khác.
- **Khoá ngay sau khi sửa thì bản sao lưu bị bỏ qua.** Nay được ghi bù khi mở khoá. Tài khoản nhận từ máy khác cũng được sao lưu ngay.
- Đổi mật khẩu sao lưu hai lần lúc mạng chập chờn có thể làm bản trên đám mây không mở được.
- Mất điện đúng lúc lưu tuỳ chọn thì mất hết tuỳ chọn. Trên máy có ổ đĩa chậm, số lần nhập sai mật khẩu được ghi lại sớm hơn.
- Đồng hồ máy từng chạy sai thì bản sao lưu mới có thể bị dọn mất.
- Một mục hỏng không còn làm hỏng cả lần nhập. Đọc được CSV của Excel. Aegis không mất nhãn và mã mOTP nữa.
- Không có mạng thì trước đây không mời được máy khác. Mạng chập một lần không còn làm hỏng việc ghép.
- WebDAV trên máy chủ Apache có nén báo xung đột mỗi lần ghi.
- Máy tính tự khoá trong lúc bạn đang gõ hoặc cuộn.
- Tìm kiếm bỏ sót chữ có dấu nhập từ máy Apple.
- Gõ sai khoá rồi sửa lại cho đúng mà ô khoá vẫn báo sai.
- Đọc nhầm thẻ NFC khi trên thẻ có bản ghi của ứng dụng khác.
- Màn hình hẹp với chữ phóng to không còn bị tràn. Danh sách hàng nghìn tài khoản mượt hơn nhiều.

### Bảo mật

- Tên tài khoản ẩn từng lộ ở trang **Kiểm tra bảo mật** và trang đổi thứ tự.
- Khoá xong, thông báo mang tên tài khoản vẫn nằm trên màn hình khoá.
- Tệp sao lưu mới dùng Argon2id 3 vòng. Bản cũ vẫn mở được.
- Hộp thư ghép máy chặn người lạ gửi dồn. Máy chủ kết nối bỏ ngay hộp thư rỗng. Bạn tự chạy máy chủ kết nối thì hãy cập nhật cả máy chủ.

## 1.5.0

Bản hoàn thiện. **Nên cập nhật**, nhất là khi bạn ghép hai máy hoặc cho nhiều máy sao lưu chung một thư mục: có ba lỗi làm mất dữ liệu đã được sửa.

### Lấy mã nhanh hơn

- **Khay Windows và thanh menu Mac** có sẵn tài khoản ghim và hay dùng: bấm một lần là chép mã, không phải mở cửa sổ. Đang khoá thì không hiện tên nào.
- **Android: tiện ích màn hình chính**, và tài khoản hay dùng khi nhấn giữ biểu tượng. Chạm là chép mã rồi trở lại ứng dụng đang dùng. iPhone, iPad có phần nhấn giữ biểu tượng. Tắt sẵn, bật ở **Cài đặt**, **Lấy mã từ màn hình chính**.
- **Trình duyệt: Alt Shift F** điền mã ngay mà không mở bảng, khi trang đã gắn với đúng một tài khoản. Bấm chuột phải vào ô nhập mã cũng có.
- **Mac: ⌥⌘2** mở ứng dụng từ bất cứ đâu, khi đang chạy nền.
- Máy tính: gõ thẳng vào danh sách là tìm, không cần bấm vào ô trước. Cửa sổ nhớ chỗ và cỡ của lần trước.

### Thêm tài khoản

- **Chọn nhiều ảnh mã QR một lượt**, hợp với bản chuyển mã nhiều phần của Google Authenticator.
- Android: chia sẻ ảnh mã QR từ thư viện ảnh hoặc ứng dụng khác thẳng sang HiTechCloud 2FA.

### Đã sửa

- **Ghép hai máy từng thêm riêng cùng một khoá:** tài khoản trùng có thể vào thùng rác ở cả hai máy. Nay luôn còn đúng một bản, kể cả khi máy kia còn dùng bản cũ. Bạn từng ghép máy thì hãy xem lại **Thùng rác**.
- **Sao lưu tự động** có thể đè bản của kho khác trong cùng thư mục, ví dụ khi hai máy tính chung một thư mục OneDrive, hoặc vừa cài lại rồi tạo kho mới. Nay mỗi kho ghi tệp mang dấu riêng và chỉ dọn tệp của mình.
- **Khoá rồi mở lại rất nhanh** khi kho lớn đang ghi dở có thể làm mất vài thay đổi cuối.
- iPhone, iPad: bản nhân bản chỉ đặt mật khẩu có thể xoá khoá của bản khác ký cùng chứng chỉ.
- macOS: thư mục sao lưu hoặc đồng bộ tự chọn vẫn dùng được sau khi khởi động lại ứng dụng. Trang **Kiểm tra bảo mật** báo ngay khi sao lưu bị lỗi.
- Đang chọn một nhãn thì khoá rồi mở lại vẫn ở nhãn đó.

### Bảo mật

- Bật **Mở bằng khoá của máy** phải nhập mật khẩu ứng dụng trước. Trước đây chỉ cần mã PIN của máy.
- Trạm đồng bộ trên máy tính không nhận gói ghép nối của người lạ. Máy chủ kết nối tính cả phần đang nhận dở vào giới hạn bộ nhớ.
- Từ chối biểu tượng giả dạng PNG và tệp SQLite có vòng lặp, là hai cách làm treo ứng dụng.

## 1.4.0

### Mỗi hệ điều hành một tệp cài

- **Windows:** `hitechcloud-2fa-windows-setup.exe`. Bấm đúp là cài, có lối tắt và mục gỡ cài đặt, không cần quyền quản trị. Không còn tệp ZIP nhiều tệp lẻ.
- **macOS:** `hitechcloud-2fa-macos.dmg`, kéo vào Applications.
- **Linux:** `hitechcloud-2fa-linux-x64.deb`.
- **Android:** `hitechcloud-2fa-android.apk`, một tệp cho mọi máy, cài đè lên bản cũ được.
- **iOS:** `hitechcloud-2fa-ios-unsigned.ipa`, đã chỉnh lại cho kiểu cài bằng chứng chỉ mua ngoài. Xem [cách ký và cài](https://github.com/hitechcloudvn/2fa/blob/v1.4.0/docs/HUONG-DAN.md#cài-tệp-ipa-lên-iphone).
- Bản Windows và Linux kèm sẵn tiện ích trình duyệt, không phải tải riêng.

### Mới

- **Chạy nền** ở khay hệ thống của Windows và trên thanh menu của Mac: đóng cửa sổ mà tiện ích trình duyệt vẫn lấy được mã. Windows có thêm **Ctrl Shift F2** để mở từ bất cứ đâu và **khởi động cùng máy**.
- **Cập nhật ngay trong ứng dụng** trên Windows: tải, đối chiếu mã kiểm tra, cài rồi tự mở lại. Hệ điều hành khác thì mở thẳng tới tệp cài.
- **Quét mã trên màn hình** (Windows): tìm mã QR đang hiện trong trình duyệt hoặc cửa sổ khác.
- **Thêm tài khoản từ tiện ích trình duyệt:** trang đang hiện mã QR thì bấm một lần là sang ứng dụng.
- **Kéo thả** ảnh mã QR hoặc tệp sao lưu vào cửa sổ trên máy tính.
- **Đối chiếu mã:** gõ một mã để biết nó thuộc tài khoản nào và đồng hồ hai máy lệch nhau bao nhiêu.
- **Cụm từ dễ gõ** trong trang Tạo mật khẩu.
- **Biểu tượng từ ảnh của bạn**, đồng bộ và sao lưu cùng tài khoản.
- **iPhone, iPad:** bản sao lưu tự động nằm trong ứng dụng **Tệp**, lấy ra được cả khi chứng chỉ ký hết hạn và ứng dụng không mở được nữa.
- Windows mở được liên kết `otpauth://`. Mở ứng dụng lần hai thì cửa sổ đang có hiện lên.

### Bảo mật

- **Khoá cùng máy tính:** Windows và Mac khoá ứng dụng ngay khi bạn khoá màn hình hoặc máy ngủ. Bật sẵn.

### Đã sửa

- iPhone, iPad: bản nhân bản, hoặc ứng dụng khác ký cùng chứng chỉ, có thể ghi đè hay xoá khoá của kho trong Keychain. Mỗi bản cài nay có ngăn riêng.
- Bản Windows không mở được trên máy chưa có thư viện Visual C++. Bộ cài mới đã kèm đủ.

## 1.3.0

### Mới

- **Tiện ích trình duyệt** cho Chrome, Edge, Brave, Opera và Firefox: điền mã vào trang web chỉ bằng một lần bấm, lấy thẳng từ ứng dụng trên máy tính. Khoá bí mật không rời ứng dụng. Xem [cách cài và dùng](https://github.com/hitechcloudvn/2fa/blob/v1.3.0/docs/TIEN-ICH-TRINH-DUYET.md).
- **Cho mượn mã** trong 5 đến 60 phút, bắt đầu ngay hoặc từ giờ bạn chọn. Người nhận có danh sách mã của khoảng đó, không có khoá.
- **Bật 2FA ở đâu:** danh bạ 65 dịch vụ, chạm là mở đúng trang cài đặt, đánh dấu dịch vụ đã có trong ứng dụng.
- **Xem có bản mới** ngay trong Cài đặt, chỉ hỏi khi bạn bấm.
- **Gom nhóm danh sách** theo nhãn hoặc theo dịch vụ.
- **Cỡ mã** lớn và rất lớn.
- **Gộp các mục trùng** từ trang Kiểm tra bảo mật, giữ đủ nhãn, ghi chú và mã dự phòng.
- Ghim hoặc ẩn nhiều tài khoản cùng lúc. Ctrl 1 đến 9 (⌘ trên Mac) chép mã theo thứ tự trong danh sách.
- Android: lối tắt quét mã và tạo mật khẩu khi nhấn giữ biểu tượng, ô mở nhanh trong bảng cài đặt nhanh.
- Máy tính: có thể chờ tới 60 phút mới tự khoá.

### Bảo mật

- Cổng nội bộ cho tiện ích chỉ mở khi đã kết nối một trình duyệt, từ chối mọi trang web, mã hoá bằng khoá riêng cho từng trình duyệt. Có thể bật hỏi trước mỗi lần gửi mã.
- Nhật ký ghi thêm lần kết nối trình duyệt và lần cho mượn mã.

## 1.2.1

Bản đầu tiên có tệp cài trên trang Releases, gồm toàn bộ tính năng của [1.1.0 và 1.2.0](https://github.com/hitechcloudvn/2fa/blob/v1.2.1/CHANGELOG.md):

- **Kết nối thiết bị** bằng mã QR hoặc mã gõ tay, **luôn đồng bộ các máy**, gửi riêng vài tài khoản.
- Chia mảnh khôi phục, tài khoản ẩn, tạo mật khẩu, mã dự phòng, kiểm tra bảo mật, nhật ký, 16 ngôn ngữ.
- Các bản vá bảo mật của 1.1.0 và 1.2.0.

### Thay đổi so với 1.2.0

- Thêm giấy phép [MIT + NO CLAUDE (MITNC-1.0)](https://github.com/hitechcloudvn/2fa/blob/v1.2.1/LICENSE), hiện cả trong Cài đặt của ứng dụng.
- Sửa khâu phát hành: tệp cài được gắn vào trang Releases.

## 1.2.0

Kết nối các máy bằng mã QR hoặc mã gõ tay, và đồng bộ tức thì. Gồm cả toàn bộ thay đổi của 1.1.0, bản chưa từng công bố riêng.

### Mới

- **Kết nối thiết bị.** Máy mới lấy dữ liệu từ máy đã cài bằng cách quét QR hoặc gõ mã 14 ký tự. Chạy qua Wi-Fi, hoặc qua Internet khi có máy chủ kết nối.
- **Luôn đồng bộ các máy.** Sửa ở một máy, máy khác đổi theo ngay. Máy tính có thể tự làm trạm đồng bộ trong mạng nội bộ, không cần máy chủ nào.
- **Gửi vài tài khoản** sang máy khác mà không gộp dữ liệu.
- **Máy chủ kết nối** mã nguồn công khai, một tệp chạy hoặc một ảnh Docker, để tự dựng.
- **Chia mảnh khôi phục.** Chia mật khẩu sao lưu cho nhiều người hoặc nhiều nơi cất giữ.
- **Tài khoản ẩn**, phải mở khoá thêm một lần mới xem được.
- **Tạo mật khẩu** ngẫu nhiên ngay trên máy.

### Bảo mật

- Ghép máy mã hoá đầu cuối bằng khoá dùng một lần, hai máy so sáu chữ số trước khi đồng ý.
- Kho đồng bộ giữa các máy đã ghép có thêm một lớp khoá nhóm ngẫu nhiên, máy chủ không dò được mật khẩu sao lưu.
- Tuỳ chọn xoá dữ liệu trên máy sau 10 lần nhập sai mật khẩu.
- Nhật ký ghi thêm các máy đã kết nối và lần chia mảnh.

### Giao diện

- Mã kế tiếp hiện cạnh tên, thẻ không còn đổi chiều cao.
- Thanh chọn nhiều gọn hơn.

## 1.1.0

Bản vá bảo mật sau đợt tự rà soát mã nguồn, kèm nhiều tính năng mới.

### Bảo mật

- Xuất tệp sao lưu, bật tắt hoặc đổi nơi đồng bộ, đổi thư mục sao lưu và xoá hẳn đều phải xác nhận lại người dùng.
- Ứng dụng khoá giữa lúc đang sao lưu không còn ghi đè bản sao lưu bằng bản trống. Khoá giữa lúc đồng bộ thì dừng.
- Khi mở bằng khoá của máy, khoá giải mã chỉ được đọc ra sau khi xác thực xong.
- Đã đặt mật khẩu mà hệ điều hành không xoá được khoá cũ thì ứng dụng vẫn khoá.
- Tự khoá chạy cả khi đang mở hộp chọn tệp hoặc trang đăng nhập, và không bị qua mặt bằng cách chỉnh lùi đồng hồ.
- Sai mật khẩu từ 5 lần phải chờ 30 giây đến 15 phút, tắt mở ứng dụng không xoá được. Mật khẩu ứng dụng mới cần ít nhất 8 ký tự.
- Mã chép ra được đánh dấu nhạy cảm: không hiện nội dung, không vào lịch sử, không đồng bộ sang máy khác (Android, iOS, macOS, Windows).
- Từ chối tệp nhập và máy chủ đồng bộ cố làm treo ứng dụng bằng tham số hoặc dữ liệu quá lớn.
- Trên máy tính chỉ mở được một cửa sổ, tránh hai cửa sổ ghi đè dữ liệu của nhau.
- HTTP thường chỉ được dùng với đúng địa chỉ mạng nội bộ.
- iOS không đưa kho dữ liệu vào bản sao lưu của máy.

### Mới

- Mã dự phòng cho từng tài khoản, đánh dấu mã đã dùng.
- Trang kiểm tra bảo mật và nhật ký bảo mật.
- Quay lại bản sao lưu của một ngày trước đó ngay trong ứng dụng.
- Chọn nhiều tài khoản để gắn nhãn, chuyển sang máy khác hoặc bỏ vào thùng rác. Trang quản lý nhãn.
- Phóng to mã hết màn hình. Danh sách gọn. Chọn cách chia nhóm số. Thu nhỏ ứng dụng sau khi chép (Android).
- Mã Yandex Key. Tệp Aegis có mã Yandex cũng nhập được.
- Bản in giấy có mã QR, khoá và mã dự phòng.
- Địa chỉ điền sẵn cho các dịch vụ WebDAV và S3 thường dùng.
- Thêm 14 ngôn ngữ, tổng cộng 16.
- Tìm kiếm không cần gõ dấu, nhấn Enter để chép mã đầu tiên.

### Giao diện

- Thiết kế lại thẻ mã, màn hình chào, màn hình khoá. Vòng đếm mượt hơn, chữ số trượt khi đổi mã.
- Năm màu nhấn, nền đen tuyền cho màn hình OLED.
- Tôn trọng thiết lập giảm chuyển động của máy.

### Sửa lỗi

- Tệp kho hỏng hoặc kho khoá của máy lỗi thì báo rõ và cho thử lại, thay vì quay vòng mãi.
- Xuất mã mOTP ra danh sách `otpauth` không còn mất mã PIN.
- Đổi mật khẩu sao lưu bị ngắt giữa chừng không còn làm máy mất khả năng đồng bộ.

## 1.0.0

Bản đầu tiên.
