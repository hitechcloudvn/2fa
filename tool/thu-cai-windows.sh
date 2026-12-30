#!/bin/sh
# Cài im lặng, mở, cài đè rồi gỡ trên Windows thật. Chạy trong Git Bash, $1 là tệp cài. Chỉ dùng trên máy thử.
set -eu
export MSYS_NO_PATHCONV=1
app="$(cygpath "$LOCALAPPDATA")/Programs/HiTechCloud 2FA"
K='HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\vn.hitechcloud.authenticator'
count() { tasklist /NH /FI 'IMAGENAME eq hitechcloud_2fa.exe' | grep -ci hitechcloud_2fa || true; }
check() { [ "$2" = "$3" ] && echo "đạt: $1" || { echo "hỏng: $1, có $2 mà phải là $3" >&2; exit 1; }; }

"$1" /S
[ -f "$app/hitechcloud_2fa.exe" ] && [ -f "$app/extension/manifest.json" ]
# Thiếu thư viện của Visual C++ thì ứng dụng không mở được trên máy mới cài Windows.
[ -f "$app/msvcp140.dll" ] && [ -f "$app/vcruntime140.dll" ] && [ -f "$app/vcruntime140_1.dll" ]
reg query "$K" /v DisplayVersion
"$app/hitechcloud_2fa.exe" & sleep 8
check 'mở được' "$(count)" 1
"$app/hitechcloud_2fa.exe" 'otpauth://totp/Thu?secret=JBSWY3DPEHPK3PXP' & sleep 5
check 'mở lần hai chỉ gọi cửa sổ đang có' "$(count)" 1
"$1" /S /RELAUNCH
sleep 8
check 'cài đè khi đang mở, xong tự mở lại' "$(count)" 1
"$app/uninstall.exe" /S
sleep 8
check 'gỡ thì đóng ứng dụng' "$(count)" 0
[ ! -e "$app/hitechcloud_2fa.exe" ]
if reg query "$K" 2>/dev/null; then echo 'hỏng: còn mục gỡ cài đặt' >&2; exit 1; fi
echo 'đạt: gỡ sạch'
