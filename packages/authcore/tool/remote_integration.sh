#!/bin/sh
# Kiểm thử đồng bộ với máy chủ WebDAV và S3 thật chạy tại chỗ. Cần rclone 1.65 trở lên.
set -e
cd "$(dirname "$0")/.."
dir=$(mktemp -d)
mkdir -p "$dir/dav" "$dir/s3/kho"
rclone serve webdav "$dir/dav" --addr 127.0.0.1:18080 --user u --pass p >"$dir/dav.log" 2>&1 & dav=$!
rclone serve s3 "$dir/s3" --addr 127.0.0.1:18081 --auth-key ACCESSKEYTEST0001,secretkeytest0001 >"$dir/s3.log" 2>&1 & s3=$!
trap 'kill $dav $s3; rm -rf "$dir"' EXIT
sleep 2
TEST_WEBDAV=http://127.0.0.1:18080 TEST_S3=http://127.0.0.1:18081 dart test test/remote_test.dart
