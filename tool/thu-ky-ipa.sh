#!/bin/sh
# Ký lại tệp IPA như các dịch vụ ký làm: đủ quyền trong hồ sơ, đổi mã gói để nhân bản. Chạy trên macOS, $1 là tệp IPA.
# Ký kiểu ad-hoc nên không cần chứng chỉ, và không cài được lên máy thật.
set -eu
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
unzip -q "$1" -d "$T"
app=$(ls -d "$T"/Payload/*.app)
[ "$(ls -d "$T"/Payload/*.app | wc -l)" -eq 1 ]
# Phần mở rộng cần thêm chứng chỉ và mã gói riêng, dịch vụ ký thường bỏ sót.
[ ! -d "$app/PlugIns" ] && [ ! -d "$app/Watch" ]
info() { /usr/libexec/PlistBuddy -c "Print :$1" "$app/Info.plist"; }
# Thiếu một mục giải thích là iOS tắt ứng dụng ngay khi hỏi quyền đó.
for k in NSBluetoothAlwaysUsageDescription NSCameraUsageDescription NSFaceIDUsageDescription NSPhotoLibraryUsageDescription NSLocalNetworkUsageDescription; do [ -n "$(info $k)" ]; done
[ "$(info UIFileSharingEnabled)" = true ] && [ "$(info LSSupportsOpeningDocumentsInPlace)" = true ]
id=vn.hitechcloud.authenticator.nhanban
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $id" "$app/Info.plist"
cat > "$T/quyen.plist" <<E
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>application-identifier</key><string>ABCDE12345.$id</string>
<key>com.apple.developer.team-identifier</key><string>ABCDE12345</string>
<key>get-task-allow</key><true/>
<key>keychain-access-groups</key><array><string>ABCDE12345.*</string></array>
</dict></plist>
E
codesign -f -s - "$app"/Frameworks/*
codesign -f -s - --entitlements "$T/quyen.plist" "$app"
codesign --verify --deep --strict "$app"
codesign -d --entitlements - --xml "$app" 2>/dev/null | grep -q "ABCDE12345.$id"
echo 'đạt: ký lại được, giữ đủ quyền'
