#!/bin/sh
# Chạy thử phần khay hệ thống và bộ cài Windows trong Wine, bằng một ứng dụng giả nhỏ.
# Cần: nsis, wine (cả wine32), g++-mingw-w64-x86-64-posix, xvfb. Chạy ở gốc kho mã, trong một màn hình ảo.
set -eu
T=$(mktemp -d)
trap 'WINEPREFIX=$T/w wineserver -k 2>/dev/null || true; rm -rf "$T"' EXIT
export WINEPREFIX="$T/w" WINEDEBUG=-all WINEDLLOVERRIDES="mscoree,mshtml="
co="-std=c++17 -DUNICODE -D_UNICODE -D_WIN32_WINNT=0x0A00 -static -Iwindows/runner tool/thu-khay.cpp windows/runner/desktop.cpp"
lib="-lwtsapi32 -lgdi32 -ladvapi32 -lshell32 -lole32 -luuid"
mkdir -p "$T/src/data"
# shellcheck disable=SC2086
x86_64-w64-mingw32-g++-posix $co -o "$T/thu-khay.exe" $lib &
# shellcheck disable=SC2086
x86_64-w64-mingw32-g++-posix -DCHAY $co -o "$T/src/hitechcloud_2fa.exe" $lib &
wineboot -i >/dev/null 2>&1 &
wait
wineserver -w
wine "$T/thu-khay.exe" "$(winepath -w "$T/man.bmp")"
[ -s "$T/man.bmp" ]

touch "$T/src/cu.dll" "$T/src/data/a"
makensis -V1 -DVERSION=1.0.0 -DSOURCE="$T/src" -DOUT="$T/cai-1.exe" windows/installer.nsi
rm "$T/src/cu.dll"; touch "$T/src/moi.dll"
makensis -V1 -DVERSION=2.0.0 -DSOURCE="$T/src" -DOUT="$T/cai-2.exe" windows/installer.nsi

dir=$(find "$T/w/drive_c/users" -maxdepth 3 -type d -path '*/AppData/Local')/Programs/"HiTechCloud 2FA"
reg() { v=$(wine reg query "$@" 2>/dev/null) && printf '%s\n' "$v" | tr -d '\r'; }
dat() { echo "dat  $1"; }
U='HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\vn.hitechcloud.authenticator'
R='HKCU\Software\Microsoft\Windows\CurrentVersion\Run'
nen=$(find "$T/w/drive_c/users" -maxdepth 2 -name Desktop | head -1)

wine "$T/cai-1.exe" /S
[ -f "$dir/hitechcloud_2fa.exe" ] && [ -f "$dir/cu.dll" ] && [ -f "$dir/data/a" ] && [ -f "$dir/LICENSE.txt" ]
reg "$U" /v DisplayVersion | grep -q 1.0.0
reg 'HKCU\Software\Classes\otpauth\shell\open\command' | grep -q hitechcloud_2fa.exe
[ -f "$nen/HiTechCloud 2FA.lnk" ]
dat "cài mới"

wine "$dir/hitechcloud_2fa.exe" &
sleep 3
rm "$nen/HiTechCloud 2FA.lnk"
wine "$T/cai-2.exe" /S /RELAUNCH
reg "$U" /v DisplayVersion | grep -q 2.0.0
[ -f "$dir/moi.dll" ] && [ ! -e "$dir/cu.dll" ]
[ ! -e "$nen/HiTechCloud 2FA.lnk" ]
sleep 2
wine tasklist 2>/dev/null | grep -qi hitechcloud_2fa.exe
dat "cài đè khi ứng dụng đang ở khay, dọn tệp cũ, mở lại ứng dụng"

wine reg add "$R" /v "HiTechCloud 2FA" /d x /f >/dev/null 2>&1
echo giu > "$dir/cua-nguoi-dung.txt"
wine "$dir/uninstall.exe" /S
for _ in $(seq 40); do reg "$U" >/dev/null || break; sleep .5; done
[ ! -e "$dir/hitechcloud_2fa.exe" ] && [ ! -e "$dir/data" ] && [ -f "$dir/cua-nguoi-dung.txt" ]
if reg "$U" || reg 'HKCU\Software\Classes\otpauth' || reg "$R" /v "HiTechCloud 2FA"; then exit 1; fi
dat "gỡ sạch, không đụng tệp lạ"
