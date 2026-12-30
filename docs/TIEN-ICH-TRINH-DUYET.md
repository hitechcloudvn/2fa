# Tiện ích trình duyệt

Điền mã xác thực vào trang web chỉ bằng một lần bấm, lấy từ ứng dụng HiTechCloud 2FA đang mở trên cùng máy tính. Dùng được với Windows, macOS và Linux.

<p>
<img src="images/tien-ich-trang-moi.png" width="32%" alt="Trang chưa gắn với tài khoản nào">
<img src="images/tien-ich-da-nho.png" width="32%" alt="Trang đã nhớ, tài khoản đúng nằm trên cùng">
<img src="images/hoi-truoc.png" width="32%" alt="Ứng dụng hỏi trước khi gửi mã">
</p>

## Cài

Tiện ích chưa có trên các chợ. Bản Windows và Linux đã kèm sẵn: trong ứng dụng mở **Trình đơn**, **Tiện ích trình duyệt**, bấm **Mở thư mục tiện ích**. Trên Mac thì tải [tệp ZIP này](https://github.com/hitechcloudvn/2fa/releases/latest/download/hitechcloud-2fa-tien-ich-trinh-duyet.zip) rồi giải nén vào một thư mục cố định.

| Trình duyệt | Cách cài |
| --- | --- |
| Chrome, Edge, Brave, Opera | Mở `chrome://extensions`, bật **Chế độ nhà phát triển**, bấm **Tải tiện ích đã giải nén**, chọn thư mục tiện ích |
| Firefox 128 trở lên | Mở `about:debugging#/runtime/this-firefox`, bấm **Tải tiện ích tạm thời**, chọn tệp `manifest.json`. Firefox gỡ tiện ích loại này mỗi khi đóng |

## Kết nối

1. Trong ứng dụng, mở **Trình đơn**, **Tiện ích trình duyệt**, bấm **Kết nối trình duyệt**. Mã kết nối có hiệu lực 5 phút.
2. Bấm biểu tượng HiTechCloud 2FA trên thanh trình duyệt, dán mã vào.

## Dùng

Ở trang đang hỏi mã, bấm biểu tượng hoặc nhấn **Ctrl Shift U** (**⌘ Shift U** trên Mac), rồi chọn tài khoản. Lần sau vào lại trang đó, tài khoản đúng nằm sẵn trên cùng, chỉ cần nhấn **Enter**.

**Nhanh hơn nữa:** trang đã gắn với đúng một tài khoản thì nhấn **Alt Shift F**, hoặc bấm chuột phải vào ô nhập mã rồi chọn **Điền mã 2FA vào trang này**. Mã được điền ngay, không mở bảng. Trang chưa gắn hoặc có nhiều tài khoản thì bảng hiện ra để bạn chọn. Đổi phím ở `chrome://extensions/shortcuts`.

Trang không có ô nhập mã mà tiện ích nhận ra thì mã hiện lên để bạn chép.

**Thêm tài khoản:** trang đang hiện mã QR thiết lập 2FA thì mở tiện ích, bấm **Thêm tài khoản từ mã QR trên trang này**. Ứng dụng đọc mã rồi hỏi bạn trước khi thêm.

Muốn đóng cửa sổ ứng dụng mà vẫn điền được mã thì bật **Chạy nền khi đóng cửa sổ** ngay trong trang Tiện ích trình duyệt của ứng dụng (Windows, macOS và Linux).

Tiện ích báo ứng dụng đang khoá quá thường xuyên thì tăng thời gian ở **Cài đặt**, **Tự khoá sau khi rời ứng dụng**. Trên máy tính chọn được tới 60 phút.

**Trang cài đặt của tiện ích:** bấm chuột phải vào biểu tượng tiện ích, chọn **Tuỳ chọn**. Ở đó chọn nền sáng tối, chữ to, xem hoặc ngắt kết nối, đổi phím tắt, và bật tự bấm gửi sau khi điền mã (tắt sẵn).

**Chọn nhầm tài khoản cho một trang:** mở bảng ở trang đó và bấm quên ở tài khoản đã nhớ. Trong bảng, phím mũi tên để di chuyển, **Enter** để điền.

**Chống trang giả:** tiện ích chỉ đưa tài khoản lên đầu khi địa chỉ trang khớp dịch vụ hoặc khớp trang bạn từng chọn. Trang quen mà bỗng hiện lời nhắc "chưa gắn với tài khoản nào" thì hãy dừng lại đọc kỹ địa chỉ.

## An toàn ra sao

- Trình duyệt nhận tên tài khoản và từng mã bạn chọn. Nó không bao giờ nhận khoá bí mật.
- Khi bạn bấm thêm tài khoản, tiện ích chụp phần đang hiện của trang và gửi cho ứng dụng trên cùng máy. Ảnh chỉ dùng để tìm mã QR, không lưu lại.
- Hai bên chỉ nói chuyện trong nội bộ máy tính, qua `127.0.0.1` cổng 47280 đến 47284. Nội dung mã hoá AES-256-GCM bằng khoá riêng cho từng trình duyệt. Trang web gọi vào cổng này thì bị từ chối.
- Ứng dụng đang khoá thì không trả lời. Tài khoản ẩn không hiện trong trình duyệt.
- Bật **Hỏi trước khi gửi mã** để mỗi lần điền phải bấm đồng ý trong ứng dụng.
- Gỡ một trình duyệt khỏi danh sách là nó mất quyền ngay. Không còn trình duyệt nào thì ứng dụng đóng cổng.
- Tiện ích chỉ chạm vào trang khi bạn bấm, không đọc lịch sử, không gọi máy chủ nào.

Phần mềm độc hại chạy dưới tài khoản của bạn vẫn đọc được khoá kết nối trong hồ sơ trình duyệt. Lo ngại điều này thì hãy bật **Hỏi trước khi gửi mã**.
