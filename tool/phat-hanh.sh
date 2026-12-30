#!/bin/sh
# Phát hành phiên bản ghi trong pubspec.yaml, nếu chưa có. Chạy ở gốc kho mã, sau tool/gom-phat-hanh.sh.
set -eu
v=v$(sed -n 's/^version: *\([0-9.]*\).*/\1/p' pubspec.yaml)
case $GITHUB_REF in
  refs/heads/main | "refs/tags/$v") ;;
  *) echo "$GITHUB_REF không phải main hay thẻ $v" >&2; exit 1 ;;
esac
# Lỗi khác "chưa có" thì dừng, để không phát hành nhầm khi GitHub trục trặc.
if so=$(gh release view "$v" --json assets --jq '.assets | length' 2>&1); then
  [ "$so" = 0 ] || { echo "$v đã phát hành"; exit 0; }
elif [ "$so" != 'release not found' ]; then
  echo "$so" >&2; exit 1
else
  so=
fi
if ls phat-hanh/tep/ky-thu-*.apk >/dev/null 2>&1; then
  echo "::warning::Chưa phát hành $v: chưa có secret HTC_KHOA_ANDROID để ký bản Android"
  exit 0
fi
if [ "$so" = 0 ]; then
  # Người phát hành đã tạo sẵn bản trống trên web: chỉ thêm tệp, và ghi chú nếu còn thiếu.
  [ -n "$(gh release view "$v" --json body --jq .body)" ] || gh release edit "$v" --notes-file phat-hanh/ghi-chu.md
  gh release upload "$v" phat-hanh/tep/*
else
  gh release create "$v" phat-hanh/tep/* --target "$GITHUB_SHA" --title "HiTechCloud 2FA ${v#v}" --notes-file phat-hanh/ghi-chu.md
fi
