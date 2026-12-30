; Bộ cài Windows: một tệp, cài cho người dùng hiện tại nên không cần quyền quản trị.
;   makensis -DVERSION=1.4.0 -DSOURCE=<thư mục Release> -DOUT=<tệp .exe> windows/installer.nsi
; Cài im lặng: /S. Thêm /RELAUNCH để mở lại ứng dụng khi xong, dùng cho cập nhật từ trong ứng dụng.
Unicode true
!include MUI2.nsh
!include FileFunc.nsh
!include LogicLib.nsh
!include WinVer.nsh
!include x64.nsh

!define APP "HiTechCloud 2FA"
!define EXE hitechcloud_2fa.exe
!define ID vn.hitechcloud.authenticator
!define UNINSTALL "Software\Microsoft\Windows\CurrentVersion\Uninstall\${ID}"

Name "${APP}"
OutFile "${OUT}"
InstallDir "$LOCALAPPDATA\Programs\${APP}"
RequestExecutionLevel user
SetCompressor /SOLID lzma
ManifestDPIAware true
BrandingText "HiTechCloud"
VIProductVersion "${VERSION}.0"
VIAddVersionKey ProductName "${APP}"
VIAddVersionKey CompanyName "HiTechCloud"
VIAddVersionKey FileDescription "${APP} Setup"
VIAddVersionKey FileVersion "${VERSION}"
VIAddVersionKey ProductVersion "${VERSION}"
VIAddVersionKey LegalCopyright "Copyright (C) 2026 HiTechCloud"

!define MUI_ICON "runner\resources\app_icon.ico"
!define MUI_UNICON "runner\resources\app_icon.ico"
!define MUI_ABORTWARNING
!define MUI_FINISHPAGE_RUN "$INSTDIR\${EXE}"
!define MUI_FINISHPAGE_NOREBOOTSUPPORT
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!define MUI_UNCONFIRMPAGE_TEXT_TOP "$(KeepData)"
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES

!insertmacro MUI_LANGUAGE "English"
!insertmacro MUI_LANGUAGE "Vietnamese"
!insertmacro MUI_LANGUAGE "SimpChinese"
!insertmacro MUI_LANGUAGE "TradChinese"
!insertmacro MUI_LANGUAGE "Japanese"
!insertmacro MUI_LANGUAGE "Korean"
!insertmacro MUI_LANGUAGE "Thai"
!insertmacro MUI_LANGUAGE "Indonesian"
!insertmacro MUI_LANGUAGE "Hindi"
!insertmacro MUI_LANGUAGE "French"
!insertmacro MUI_LANGUAGE "German"
!insertmacro MUI_LANGUAGE "Spanish"
!insertmacro MUI_LANGUAGE "PortugueseBR"
!insertmacro MUI_LANGUAGE "Italian"
!insertmacro MUI_LANGUAGE "Russian"
!insertmacro MUI_LANGUAGE "Turkish"

LangString KeepData ${LANG_ENGLISH} "Your codes stay on this computer, so installing again picks up where you left off. To erase them, open the app first and choose Settings, Erase all data."
LangString StillOpen ${LANG_ENGLISH} "HiTechCloud 2FA is still open. Close it and try again."
LangString KeepData ${LANG_VIETNAMESE} "Mã xác thực vẫn nằm trên máy này, cài lại là dùng tiếp được. Muốn xoá hẳn thì mở ứng dụng trước, vào Cài đặt rồi chọn Xoá toàn bộ dữ liệu."
LangString StillOpen ${LANG_VIETNAMESE} "HiTechCloud 2FA vẫn đang mở. Hãy đóng ứng dụng rồi thử lại."
LangString KeepData ${LANG_SIMPCHINESE} "您的验证码仍保留在此电脑上，重新安装后即可继续使用。如需清除，请先打开应用，在“设置”中清除所有数据。"
LangString StillOpen ${LANG_SIMPCHINESE} "HiTechCloud 2FA 仍在运行。请关闭后重试。"
LangString KeepData ${LANG_TRADCHINESE} "您的驗證碼仍保留在此電腦上，重新安裝後即可繼續使用。如需清除，請先開啟應用程式，在「設定」中清除所有資料。"
LangString StillOpen ${LANG_TRADCHINESE} "HiTechCloud 2FA 仍在執行。請關閉後再試一次。"
LangString KeepData ${LANG_JAPANESE} "コードはこのパソコンに残るため、再インストールすればそのまま使えます。消去するには、先にアプリを開き、設定ですべてのデータを消去してください。"
LangString StillOpen ${LANG_JAPANESE} "HiTechCloud 2FA がまだ開いています。閉じてからもう一度お試しください。"
LangString KeepData ${LANG_KOREAN} "코드는 이 컴퓨터에 남아 있어 다시 설치하면 이어서 사용할 수 있습니다. 지우려면 먼저 앱을 열고 설정에서 모든 데이터를 지우세요."
LangString StillOpen ${LANG_KOREAN} "HiTechCloud 2FA가 아직 열려 있습니다. 닫고 다시 시도하세요."
LangString KeepData ${LANG_THAI} "รหัสของคุณยังอยู่ในคอมพิวเตอร์นี้ ติดตั้งใหม่แล้วใช้ต่อได้ทันที หากต้องการลบ ให้เปิดแอปก่อนแล้วลบข้อมูลทั้งหมดในการตั้งค่า"
LangString StillOpen ${LANG_THAI} "HiTechCloud 2FA ยังเปิดอยู่ ปิดแล้วลองอีกครั้ง"
LangString KeepData ${LANG_INDONESIAN} "Kode Anda tetap ada di komputer ini, jadi bisa langsung dipakai lagi setelah memasang ulang. Untuk menghapusnya, buka aplikasi dulu lalu hapus semua data di Setelan."
LangString StillOpen ${LANG_INDONESIAN} "HiTechCloud 2FA masih terbuka. Tutup lalu coba lagi."
LangString KeepData ${LANG_HINDI} "आपके कोड इस कंप्यूटर पर बने रहेंगे, इसलिए दोबारा इंस्टॉल करके वहीं से जारी रख सकते हैं। मिटाने के लिए पहले ऐप खोलें और सेटिंग में सारा डेटा मिटाएँ।"
LangString StillOpen ${LANG_HINDI} "HiTechCloud 2FA अभी भी खुला है। इसे बंद करके फिर से कोशिश करें।"
LangString KeepData ${LANG_FRENCH} "Vos codes restent sur cet ordinateur : réinstallez pour les retrouver. Pour les effacer, ouvrez d'abord l'application et effacez toutes les données dans les paramètres."
LangString StillOpen ${LANG_FRENCH} "HiTechCloud 2FA est encore ouvert. Fermez-le puis réessayez."
LangString KeepData ${LANG_GERMAN} "Ihre Codes bleiben auf diesem Computer und stehen nach einer Neuinstallation wieder bereit. Zum Löschen öffnen Sie zuerst die App und löschen in den Einstellungen alle Daten."
LangString StillOpen ${LANG_GERMAN} "HiTechCloud 2FA ist noch geöffnet. Schließen Sie die App und versuchen Sie es erneut."
LangString KeepData ${LANG_SPANISH} "Tus códigos se quedan en este ordenador: al reinstalar seguirán ahí. Para borrarlos, abre antes la aplicación y borra todos los datos en Ajustes."
LangString StillOpen ${LANG_SPANISH} "HiTechCloud 2FA sigue abierto. Ciérralo e inténtalo de nuevo."
LangString KeepData ${LANG_PORTUGUESEBR} "Seus códigos continuam neste computador: ao reinstalar, eles estarão lá. Para apagá-los, abra antes o aplicativo e apague todos os dados nas configurações."
LangString StillOpen ${LANG_PORTUGUESEBR} "O HiTechCloud 2FA ainda está aberto. Feche-o e tente novamente."
LangString KeepData ${LANG_ITALIAN} "I codici restano su questo computer: reinstallando li ritrovi. Per cancellarli, apri prima l'app e cancella tutti i dati nelle impostazioni."
LangString StillOpen ${LANG_ITALIAN} "HiTechCloud 2FA è ancora aperto. Chiudilo e riprova."
LangString KeepData ${LANG_RUSSIAN} "Коды останутся на этом компьютере, после повторной установки можно продолжить. Чтобы стереть их, сначала откройте приложение и удалите все данные в настройках."
LangString StillOpen ${LANG_RUSSIAN} "HiTechCloud 2FA всё ещё открыт. Закройте его и повторите попытку."
LangString KeepData ${LANG_TURKISH} "Kodlarınız bu bilgisayarda kalır, yeniden kurunca kaldığınız yerden devam edersiniz. Silmek için önce uygulamayı açıp ayarlardan tüm verileri silin."
LangString StillOpen ${LANG_TURKISH} "HiTechCloud 2FA hâlâ açık. Kapatıp yeniden deneyin."

; Mời ứng dụng đang chạy tự thoát rồi chờ tệp được nhả ra. Quá 10 giây thì buộc dừng.
!macro CloseApp un
Function ${un}CloseApp
  System::Call 'user32::RegisterWindowMessageW(w "${ID}.quit") i .r1'
  StrCpy $2 0
  ${Do}
    FindWindow $0 "FLUTTER_RUNNER_WIN32_WINDOW" "${APP}"
    ${If} $0 <> 0
      System::Call 'user32::PostMessageW(p r0, i r1, p 0, p 0)'
      ; Bản 1.3.0 trở về trước chưa hiểu thông điệp trên.
      System::Call 'user32::PostMessageW(p r0, i ${WM_CLOSE}, p 0, p 0)'
    ${EndIf}
    ${IfNot} ${FileExists} "$INSTDIR\${EXE}"
      ${If} $0 = 0
        ${Break}
      ${EndIf}
    ${Else}
      ClearErrors
      FileOpen $3 "$INSTDIR\${EXE}" a
      ${IfNot} ${Errors}
        FileClose $3
        ${If} $0 = 0
          ${Break}
        ${EndIf}
      ${EndIf}
    ${EndIf}
    IntOp $2 $2 + 1
    ${If} $2 = 40
      nsExec::Exec '"$SYSDIR\taskkill.exe" /f /im ${EXE}'
      Pop $4
    ${EndIf}
    ${If} $2 > 60
      MessageBox MB_OK|MB_ICONEXCLAMATION "$(StillOpen)" /SD IDOK
      SetErrorLevel 2
      Quit
    ${EndIf}
    Sleep 250
  ${Loop}
FunctionEnd
!macroend
!insertmacro CloseApp ""
!insertmacro CloseApp "un."

; Chỉ xoá những gì bộ cài đã chép, không xoá cả thư mục.
!macro RemoveFiles
  Delete "$INSTDIR\${EXE}"
  Delete "$INSTDIR\*.dll"
  Delete "$INSTDIR\LICENSE.txt"
  RMDir /r "$INSTDIR\data"
  RMDir /r "$INSTDIR\extension"
!macroend

Function .onInit
  ${IfNot} ${AtLeastWin10}
  ${OrIfNot} ${RunningX64}
    MessageBox MB_OK|MB_ICONSTOP "${APP}: Windows 10 x64+" /SD IDOK
    SetErrorLevel 3
    Quit
  ${EndIf}
FunctionEnd

Section
  Call CloseApp
  !insertmacro RemoveFiles
  SetOutPath "$INSTDIR"
  File /r "${SOURCE}\*.*"
  File /r "..\extension"
  File /oname=LICENSE.txt "..\LICENSE"
  WriteUninstaller "$INSTDIR\uninstall.exe"
  CreateShortCut "$SMPROGRAMS\${APP}.lnk" "$INSTDIR\${EXE}"
  ; Cập nhật thì tôn trọng việc người dùng đã xoá biểu tượng ngoài màn hình.
  ReadRegStr $0 HKCU "${UNINSTALL}" "DisplayVersion"
  ${If} $0 == ""
    CreateShortCut "$DESKTOP\${APP}.lnk" "$INSTDIR\${EXE}"
  ${EndIf}

  !macro Scheme name
    WriteRegStr HKCU "Software\Classes\${name}" "" "URL:${APP}"
    WriteRegStr HKCU "Software\Classes\${name}" "URL Protocol" ""
    WriteRegStr HKCU "Software\Classes\${name}\DefaultIcon" "" "$INSTDIR\${EXE},0"
    WriteRegStr HKCU "Software\Classes\${name}\shell\open\command" "" '"$INSTDIR\${EXE}" "%1"'
  !macroend
  !insertmacro Scheme otpauth
  !insertmacro Scheme otpauth-migration

  WriteRegStr HKCU "${UNINSTALL}" "DisplayName" "${APP}"
  WriteRegStr HKCU "${UNINSTALL}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${UNINSTALL}" "DisplayIcon" "$INSTDIR\${EXE}"
  WriteRegStr HKCU "${UNINSTALL}" "Publisher" "HiTechCloud"
  WriteRegStr HKCU "${UNINSTALL}" "URLInfoAbout" "https://github.com/hitechcloudvn/2fa"
  WriteRegStr HKCU "${UNINSTALL}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${UNINSTALL}" "UninstallString" '"$INSTDIR\uninstall.exe"'
  WriteRegStr HKCU "${UNINSTALL}" "QuietUninstallString" '"$INSTDIR\uninstall.exe" /S'
  WriteRegDWORD HKCU "${UNINSTALL}" "NoModify" 1
  WriteRegDWORD HKCU "${UNINSTALL}" "NoRepair" 1
  ${GetSize} "$INSTDIR" "/S=0K" $0 $1 $2
  WriteRegDWORD HKCU "${UNINSTALL}" "EstimatedSize" $0

  ${If} ${Silent}
    ${GetParameters} $0
    ClearErrors
    ${GetOptions} $0 "/RELAUNCH" $1
    ${IfNot} ${Errors}
      Exec '"$INSTDIR\${EXE}"'
    ${EndIf}
  ${EndIf}
SectionEnd

Section Uninstall
  Call un.CloseApp
  !insertmacro RemoveFiles
  Delete "$INSTDIR\uninstall.exe"
  RMDir "$INSTDIR"
  Delete "$SMPROGRAMS\${APP}.lnk"
  Delete "$DESKTOP\${APP}.lnk"
  DeleteRegValue HKCU "Software\Microsoft\Windows\CurrentVersion\Run" "${APP}"
  !macro DropScheme name
    ; Ứng dụng khác đã nhận loại liên kết này thì để yên.
    ReadRegStr $0 HKCU "Software\Classes\${name}\shell\open\command" ""
    ${If} $0 == '"$INSTDIR\${EXE}" "%1"'
      DeleteRegKey HKCU "Software\Classes\${name}"
    ${EndIf}
  !macroend
  !insertmacro DropScheme otpauth
  !insertmacro DropScheme otpauth-migration
  DeleteRegKey HKCU "${UNINSTALL}"
  DeleteRegKey HKCU "Software\${ID}"
SectionEnd
