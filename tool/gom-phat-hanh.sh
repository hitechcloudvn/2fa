#!/bin/sh
# Gom tệp đã dựng trong tai-ve/ thành phat-hanh/tep và phat-hanh/ghi-chu.md. Chạy ở gốc kho mã.
set -eu
mkdir -p phat-hanh/tep
T=$PWD/phat-hanh/tep
find tai-ve/windows tai-ve/linux tai-ve/apple -type f -exec cp {} "$T" \;
# Gói Microsoft Store chỉ có khi windows/store/danh-tinh.json đã điền.
[ ! -d tai-ve/microsoft-store ] || cp tai-ve/microsoft-store/*.msixupload "$T"
# Ghi chú là phần của phiên bản này trong nhật ký.
v=$(sed -n 's/^version: *\([0-9.]*\).*/\1/p' pubspec.yaml)
grep -q "\"version\": \"$v\"" extension/manifest.json || { echo "extension/manifest.json chưa phải phiên bản $v" >&2; exit 1; }
(cd extension && zip -qr "$T/hitechcloud-2fa-tien-ich-trinh-duyet.zip" .)
awk -v v="## $v" 'index($0,"## ")==1{on=($0==v);next} on' CHANGELOG.md > phat-hanh/ghi-chu.md
[ -s phat-hanh/ghi-chu.md ] || { echo "CHANGELOG.md chưa có mục ## $v" >&2; exit 1; }
if [ -d tai-ve/android ]; then
  find tai-ve/android -type f -exec cp {} "$T" \;
else
  # Khoá gỡ lỗi mỗi lần dựng một khác: bản sau không cài đè được, phải gỡ ra, tức là mất kho trên máy.
  find tai-ve/android-ky-thu -name '*.apk' -exec sh -c 'cp "$1" "$2/ky-thu-$(basename "$1")"' _ {} "$T" \;
  { echo "> **Tệp Android của bản này ký bằng khoá thử.** Chỉ dùng để cài thử: không cập nhật đè được, muốn lên bản sau phải gỡ ra. Hãy xuất tệp sao lưu trước khi gỡ."; echo; cat phat-hanh/ghi-chu.md; } > phat-hanh/g
  mv phat-hanh/g phat-hanh/ghi-chu.md
fi
# Mỗi hệ điều hành đúng một tệp cài. Ứng dụng đang dùng tìm bản mới theo các tên này.
for f in android.apk windows-setup.exe macos.dmg linux-x64.deb ios-unsigned.ipa relay-linux-x64.tar.gz; do
  [ -s "$T/hitechcloud-2fa-$f" ] || [ -s "$T/ky-thu-hitechcloud-2fa-$f" ] || { echo "Thiếu hitechcloud-2fa-$f" >&2; exit 1; }
done
(cd "$T" && sha256sum -- * > SHA256SUMS)
