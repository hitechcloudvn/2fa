#!/bin/sh
# Đóng gói thư mục Flutter dựng cho Linux thành một tệp .deb. Chạy ở gốc kho mã:
#   sh tool/dong-goi-deb.sh build/linux/x64/release/bundle hitechcloud-2fa-linux-x64.deb
set -eu
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
v=$(sed -n 's/^version: *\([0-9.]*\).*/\1/p' pubspec.yaml)
app=$T/usr/lib/hitechcloud-2fa id=vn.hitechcloud.authenticator
mkdir -p "$app" "$T/DEBIAN" "$T/usr/bin" "$T/usr/share/applications" "$T/usr/share/doc/hitechcloud-2fa" "$T/usr/share/icons/hicolor/512x512/apps"
cp -R "$1"/. extension "$app/"
ln -s ../lib/hitechcloud-2fa/hitechcloud_2fa "$T/usr/bin/hitechcloud-2fa"
cp LICENSE "$T/usr/share/doc/hitechcloud-2fa/copyright"
cp macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_512.png "$T/usr/share/icons/hicolor/512x512/apps/$id.png"
cat > "$T/usr/share/applications/$id.desktop" <<E
[Desktop Entry]
Type=Application
Name=HiTechCloud 2FA
Comment=Two-factor authentication codes
Comment[vi]=Mã xác thực hai lớp
Exec=hitechcloud-2fa
Icon=$id
Terminal=false
Categories=Utility;Security;
Keywords=2fa;otp;totp;authenticator;
StartupWMClass=$id
E
# Bản glibc cũ nhất chạy được, đọc từ chính các tệp đã dựng.
glibc=$(find "$app" -type f \( -name '*.so*' -o -name hitechcloud_2fa \) -exec objdump -T {} + | grep -o 'GLIBC_[0-9.]*' | sort -uV | tail -1)
cat > "$T/DEBIAN/control" <<E
Package: hitechcloud-2fa
Version: $v
Architecture: amd64
Maintainer: HiTechCloud <https://github.com/hitechcloudvn/2fa/issues>
Section: utils
Priority: optional
Installed-Size: $(du -sk "$T/usr" | cut -f1)
Depends: libc6 (>= ${glibc#GLIBC_}), libstdc++6, libgtk-3-0t64 | libgtk-3-0, libsecret-1-0
Recommends: gnome-keyring | kwalletmanager
Homepage: https://github.com/hitechcloudvn/2fa
Description: HiTechCloud 2FA, two-factor authentication codes
 Keeps codes in an encrypted vault on this computer, with backup, sync
 between devices and a browser extension.
E
chmod -R u=rwX,go=rX "$T"
dpkg-deb --root-owner-group -Zxz --build "$T" "$2" >/dev/null
