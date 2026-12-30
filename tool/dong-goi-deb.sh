#!/bin/sh
# Đóng gói thư mục Flutter dựng cho Linux thành một tệp .deb. Chạy ở gốc kho mã:
#   sh tool/dong-goi-deb.sh build/linux/x64/release/bundle hitechcloud-2fa-linux-x64.deb
set -eu
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
v=$(sed -n 's/^version: *\([0-9.]*\).*/\1/p' pubspec.yaml)
app=$T/usr/lib/hitechcloud-2fa id=vn.hitechcloud.authenticator
mkdir -p "$app" "$T/DEBIAN" "$T/usr/bin" "$T/usr/share/applications" "$T/usr/share/doc/hitechcloud-2fa"
cp -R "$1"/. extension "$app/"
ln -s ../lib/hitechcloud-2fa/hitechcloud_2fa "$T/usr/bin/hitechcloud-2fa"
cp LICENSE "$T/usr/share/doc/hitechcloud-2fa/copyright"
for n in 16 32 64 128 256 512; do
  mkdir -p "$T/usr/share/icons/hicolor/${n}x$n/apps"
  cp "macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_$n.png" "$T/usr/share/icons/hicolor/${n}x$n/apps/$id.png"
done
# Mở được liên kết otpauth. Bấm chuột phải vào biểu tượng có các việc hay làm, chữ lấy từ bản dịch của ứng dụng.
python3 - "$id" > "$T/usr/share/applications/$id.desktop" <<'E'
import glob, json, sys
words = {p[13:-4]: json.load(open(p, encoding='utf8')) for p in sorted(glob.glob('lib/l10n/app_*.arb'))}
names = {'zh': ['zh_CN'], 'zh_Hant': ['zh_TW', 'zh_HK']}
def text(key, field):
    print(f"{field}={words['en'][key]}")
    for lang, w in words.items():
        for name in names.get(lang, [lang]) if lang != 'en' else []:
            print(f'{field}[{name}]={w[key]}')
print("""[Desktop Entry]
Type=Application
Name=HiTechCloud 2FA""")
text('tagline', 'Comment')
print(f"""Exec=hitechcloud-2fa %u
Icon={sys.argv[1]}
Terminal=false
Categories=Utility;Security;
Keywords=2fa;otp;totp;authenticator;
MimeType=x-scheme-handler/otpauth;x-scheme-handler/otpauth-migration;
StartupWMClass={sys.argv[1]}
Actions=screen;password;lock;""")
for action, key in (('screen', 'fromScreen'), ('password', 'passwordMaker'), ('lock', 'lockNow')):
    print(f'\n[Desktop Action {action}]')
    text(key, 'Name')
    print(f'Exec=hitechcloud-2fa hitechcloud-2fa://{action}')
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
