#!/bin/sh
# Phát hành phiên bản ghi trong pubspec.yaml, nếu chưa có. Chạy ở gốc kho mã, sau tool/gom-phat-hanh.sh.
set -eu
v=v$(sed -n 's/^version: *\([0-9.]*\).*/\1/p' pubspec.yaml)
case $GITHUB_REF in
  refs/heads/main | "refs/tags/$v") ;;
  *) echo "$GITHUB_REF không phải main hay thẻ $v" >&2; exit 1 ;;
esac
# Lỗi khác "chưa có" thì dừng, để không phát hành nhầm khi GitHub trục trặc.
# SHA256SUMS được tải lên sau cùng, nên có nó là bản phát hành đã đủ tệp.
if co=$(gh release view "$v" --json assets,isDraft --jq '(.isDraft | not) and ([.assets[].name] | index("SHA256SUMS") != null)' 2>&1); then
  [ "$co" != true ] || { echo "$v đã phát hành"; exit 0; }
elif [ "$co" != 'release not found' ]; then
  echo "$co" >&2; exit 1
else
  co=
fi
if ls phat-hanh/tep/ky-thu-*.apk >/dev/null 2>&1; then
  echo "::warning::Chưa phát hành $v: chưa có secret HTC_KHOA_ANDROID để ký bản Android"
  exit 0
fi
if [ -z "$co" ]; then
  # gh để ở dạng nháp cho tới khi tải xong hết tệp.
  gh release create "$v" phat-hanh/tep/* --target "$GITHUB_SHA" --title "HiTechCloud 2FA ${v#v}" --notes-file phat-hanh/ghi-chu.md
else
  # Bản trống tạo sẵn trên web, hoặc bản dở của lần chạy bị ngắt: thêm cho đủ rồi mới công khai.
  [ -n "$(gh release view "$v" --json body --jq .body)" ] || gh release edit "$v" --notes-file phat-hanh/ghi-chu.md
  find phat-hanh/tep -type f ! -name SHA256SUMS -exec gh release upload "$v" --clobber {} +
  gh release upload "$v" --clobber phat-hanh/tep/SHA256SUMS
  gh release edit "$v" --draft=false
fi
