# Máy chủ kết nối

Giúp các máy gặp nhau và đồng bộ tức thì qua Internet. Không bắt buộc: chung Wi-Fi thì ứng dụng tự nối thẳng, và kho đám mây cũng đồng bộ được.

Máy chủ không có tài khoản, không có cơ sở dữ liệu, không giữ khoá giải mã. Nó chỉ làm hai việc: chuyển gói ghép máy (nằm trong bộ nhớ, tối đa 10 phút), và giữ một tệp đã mã hoá cho mỗi nhóm máy.

## Chạy bằng Docker

```bash
docker build -t hitechcloud-2fa-relay packages/relay
```

```bash
docker run -d --name relay --restart unless-stopped -p 127.0.0.1:8080:8080 -e TRUST_PROXY=1 -v relay-data:/data hitechcloud-2fa-relay
```

## Chạy không cần Docker

Tải `hitechcloud-2fa-relay-linux-x64.tar.gz` ở trang Releases, hoặc tự dựng:

```bash
cd packages/relay && dart pub get && dart compile exe bin/server.dart -o relay
```

```bash
DATA_DIR=/var/lib/relay PORT=8080 TRUST_PROXY=1 ./relay
```

| Biến | Mặc định | Ý nghĩa |
| --- | --- | --- |
| `PORT` | `8080` | Cổng nghe |
| `DATA_DIR` | `data` | Nơi giữ tệp đồng bộ |
| `TRUST_PROXY` | tắt | Đặt `1` khi đứng sau proxy của bạn, để tính giới hạn theo địa chỉ thật của máy khách |

## HTTPS

Ứng dụng chỉ nhận địa chỉ `https://`, trừ máy trong mạng nội bộ. Ví dụ với Caddy, chứng chỉ được cấp tự động:

```
relay.vidu.vn {
    reverse_proxy 127.0.0.1:8080
}
```

Với Nginx, đặt `proxy_read_timeout` từ 60 giây trở lên, vì ứng dụng giữ kết nối tới 25 giây để chờ thay đổi, và gửi `X-Forwarded-For`.

Kiểm tra:

```bash
curl https://relay.vidu.vn/v1/health
```

Trả về `ok` là được.

## Dùng trong ứng dụng

- **Người dùng tự điền:** **Thiết bị của bạn**, **Máy chủ kết nối qua Internet**.
- **Đặt sẵn cho cả bản dựng:** điền `RELAY_URL` trong `config/oauth.json`.

Máy quét mã QR nhận luôn địa chỉ máy chủ từ mã. Máy gõ mã tay thì phải có sẵn địa chỉ.

## Giới hạn sẵn có

| Mục | Mức |
| --- | --- |
| Yêu cầu mỗi phút, mỗi địa chỉ | 240 |
| Nhóm mới mỗi giờ, mỗi địa chỉ | 20 |
| Tệp đồng bộ | 2 MB |
| Gói ghép máy | 4 MB, đọc một lần |
| Bộ nhớ cho gói ghép máy | 256 MB |

Máy chủ không ghi nhật ký truy cập. Proxy phía trước thì thường có, hãy cân nhắc tắt vì đường dẫn chứa mã nhóm.

Sao lưu bằng cách chép thư mục dữ liệu. Mất dữ liệu cũng không sao: máy nào đồng bộ trước sẽ ghi lại toàn bộ.

Tệp của nhóm không còn dùng không tự xoá. Dọn các tệp lâu không đổi, ví dụ sau một năm:

```bash
find /var/lib/relay -type f -mtime +365 -delete
```

Máy nào của nhóm đó mở lại thì tự ghi lại tệp.

## Giao thức

| Yêu cầu | Việc |
| --- | --- |
| `GET /v1/health` | Trả về `ok` |
| `PUT`, `GET /v1/box/{id}/{offer, hello, reply, data}` | Gói ghép máy. `?wait=20` để chờ |
| `GET /v1/sync/{id}` | Đọc kho. `If-None-Match` cùng `?wait=25` để chờ thay đổi |
| `PUT /v1/sync/{id}` | Ghi kho, bắt buộc có `If-Match` hoặc `If-None-Match: *` |
| `DELETE /v1/sync/{id}` | Xoá kho |

`id` là 128 bit ngẫu nhiên. Kho đòi `Authorization: Bearer` với mật mã nhóm, máy chủ chỉ lưu dấu SHA-256 của mật mã đó.
