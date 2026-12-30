#include "desktop.h"

#include <windowsx.h>
#include <wtsapi32.h>

#include <cstring>

namespace {

constexpr wchar_t kTitle[] = L"HiTechCloud 2FA";
constexpr wchar_t kWindowClass[] = L"FLUTTER_RUNNER_WIN32_WINDOW";
constexpr wchar_t kRunKey[] =
    L"Software\\Microsoft\\Windows\\CurrentVersion\\Run";
constexpr UINT kTrayMessage = WM_APP + 1;
constexpr UINT kIconId = 1;
constexpr int kHotkeyId = 1;
constexpr ULONG_PTR kLinkData = 0x32464131;
constexpr DWORD kMaxLink = 64 * 1024;
enum Command : UINT { kShow = 1, kLock, kQuit };

UINT ShowMessage() {
  static const UINT id =
      ::RegisterWindowMessageW(L"vn.hitechcloud.authenticator.show");
  return id;
}

// Bộ cài gửi thông điệp này trước khi thay tệp, xem windows/installer.nsi.
UINT QuitMessage() {
  static const UINT id =
      ::RegisterWindowMessageW(L"vn.hitechcloud.authenticator.quit");
  return id;
}

// Explorer khởi động lại thì khay trống, phải thêm biểu tượng lần nữa.
UINT TaskbarMessage() {
  static const UINT id = ::RegisterWindowMessageW(L"TaskbarCreated");
  return id;
}

std::wstring RunCommand() {
  wchar_t path[MAX_PATH * 4] = {};
  DWORD n = ::GetModuleFileNameW(nullptr, path, ARRAYSIZE(path));
  if (n == 0 || n >= ARRAYSIZE(path)) return L"";
  return L"\"" + std::wstring(path) + L"\" --hidden";
}

}  // namespace

Desktop::Desktop(HWND window, HICON icon, Event event)
    : window_(window), icon_(icon), event_(std::move(event)) {
  ::WTSRegisterSessionNotification(window_, NOTIFY_FOR_THIS_SESSION);
  // Bản cài chạy với quyền khác vẫn phải báo được cho ứng dụng.
  ::ChangeWindowMessageFilterEx(window_, QuitMessage(), MSGFLT_ALLOW, nullptr);
}

Desktop::~Desktop() {
  RemoveIcon();
  ::UnregisterHotKey(window_, kHotkeyId);
  ::WTSUnRegisterSessionNotification(window_);
}

void Desktop::SetTray(bool on, const std::wstring& show,
                      const std::wstring& lock, const std::wstring& quit) {
  show_ = show;
  lock_ = lock;
  quit_ = quit;
  if (on == tray_) return;
  tray_ = on;
  if (on) {
    AddIcon();
    // Ứng dụng khác đã giữ phím này thì thôi, vẫn còn biểu tượng ở khay.
    ::RegisterHotKey(window_, kHotkeyId,
                     MOD_CONTROL | MOD_SHIFT | MOD_NOREPEAT, VK_F2);
  } else {
    RemoveIcon();
    ::UnregisterHotKey(window_, kHotkeyId);
    // Không còn khay thì cửa sổ ẩn sẽ không có cách nào mở lại.
    if (!::IsWindowVisible(window_)) Show();
  }
}

void Desktop::AddIcon() {
  NOTIFYICONDATAW d = {};
  d.cbSize = sizeof(d);
  d.hWnd = window_;
  d.uID = kIconId;
  d.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
  d.uCallbackMessage = kTrayMessage;
  d.hIcon = icon_;
  ::lstrcpynW(d.szTip, kTitle, ARRAYSIZE(d.szTip));
  ::Shell_NotifyIconW(NIM_ADD, &d);
}

void Desktop::RemoveIcon() {
  NOTIFYICONDATAW d = {};
  d.cbSize = sizeof(d);
  d.hWnd = window_;
  d.uID = kIconId;
  ::Shell_NotifyIconW(NIM_DELETE, &d);
}

void Desktop::Show() {
  ::ShowWindow(window_, ::IsIconic(window_) ? SW_RESTORE : SW_SHOW);
  // Windows không cho ứng dụng ở nền giành tiêu điểm: ít nhất cũng đưa cửa sổ
  // lên trên cùng để người dùng thấy.
  ::SetWindowPos(window_, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE);
  ::SetWindowPos(window_, HWND_NOTOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE);
  ::SetForegroundWindow(window_);
}

void Desktop::Hide() { ::ShowWindow(window_, tray_ ? SW_HIDE : SW_MINIMIZE); }

void Desktop::ShowMenu() {
  HMENU menu = ::CreatePopupMenu();
  if (!menu) return;
  ::AppendMenuW(menu, MF_STRING, kShow, show_.c_str());
  ::AppendMenuW(menu, MF_STRING, kLock, lock_.c_str());
  ::AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  ::AppendMenuW(menu, MF_STRING, kQuit, quit_.c_str());
  ::SetMenuDefaultItem(menu, kShow, FALSE);
  POINT p;
  ::GetCursorPos(&p);
  // Thiếu hai dòng này thì bấm ra ngoài bảng chọn không đóng.
  ::SetForegroundWindow(window_);
  UINT chosen =
      ::TrackPopupMenu(menu, TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON,
                       p.x, p.y, 0, window_, nullptr);
  ::PostMessageW(window_, WM_NULL, 0, 0);
  ::DestroyMenu(menu);
  if (chosen == kShow) Show();
  if (chosen == kLock) event_("lock", "");
  if (chosen == kQuit) ::PostMessageW(window_, QuitMessage(), 0, 0);
}

std::optional<LRESULT> Desktop::Handle(UINT message, WPARAM wparam,
                                       LPARAM lparam) {
  if (message == ShowMessage()) {
    Show();
    return 0;
  }
  if (message == QuitMessage()) {
    ::DestroyWindow(window_);
    return 0;
  }
  if (message == TaskbarMessage()) {
    if (tray_) AddIcon();
    return std::nullopt;
  }
  switch (message) {
    case kTrayMessage:
      if (lparam == WM_LBUTTONUP) Show();
      if (lparam == WM_RBUTTONUP) ShowMenu();
      return 0;
    case WM_CLOSE:
      if (!tray_) return std::nullopt;
      ::ShowWindow(window_, SW_HIDE);
      return 0;
    case WM_HOTKEY:
      if (wparam != kHotkeyId) return std::nullopt;
      Show();
      event_("search", "");
      return 0;
    case WM_WTSSESSION_CHANGE:
      if (wparam == WTS_SESSION_LOCK) event_("away", "");
      return std::nullopt;
    case WM_POWERBROADCAST:
      if (wparam == PBT_APMSUSPEND) event_("away", "");
      return std::nullopt;
    case WM_COPYDATA: {
      const auto* data = reinterpret_cast<const COPYDATASTRUCT*>(lparam);
      if (!data || data->dwData != kLinkData || data->cbData > kMaxLink) {
        return std::nullopt;
      }
      event_("link", std::string(static_cast<const char*>(data->lpData),
                                 data->cbData));
      return TRUE;
    }
  }
  return std::nullopt;
}

std::vector<uint8_t> Desktop::Capture() {
  const bool visible = ::IsWindowVisible(window_) != 0;
  if (visible) {
    ::ShowWindow(window_, SW_HIDE);
    ::Sleep(350);  // Chờ hiệu ứng ẩn cửa sổ chạy xong.
  }
  const int x = ::GetSystemMetrics(SM_XVIRTUALSCREEN);
  const int y = ::GetSystemMetrics(SM_YVIRTUALSCREEN);
  const int w = ::GetSystemMetrics(SM_CXVIRTUALSCREEN);
  const int h = ::GetSystemMetrics(SM_CYVIRTUALSCREEN);
  std::vector<uint8_t> out;
  HDC screen = ::GetDC(nullptr);
  HDC memory = ::CreateCompatibleDC(screen);
  HBITMAP bitmap = ::CreateCompatibleBitmap(screen, w, h);
  if (screen && memory && bitmap) {
    HGDIOBJ old = ::SelectObject(memory, bitmap);
    const BOOL copied =
        ::BitBlt(memory, 0, 0, w, h, screen, x, y, SRCCOPY | CAPTUREBLT);
    ::SelectObject(memory, old);
    BITMAPINFOHEADER info = {};
    info.biSize = sizeof(info);
    info.biWidth = w;
    info.biHeight = h;
    info.biPlanes = 1;
    info.biBitCount = 24;
    info.biCompression = BI_RGB;
    const size_t stride = (static_cast<size_t>(w) * 3 + 3) & ~size_t{3};
    const size_t start = sizeof(BITMAPFILEHEADER) + sizeof(BITMAPINFOHEADER);
    info.biSizeImage = static_cast<DWORD>(stride * h);
    out.resize(start + stride * h);
    BITMAPFILEHEADER file = {};
    file.bfType = 0x4D42;
    file.bfSize = static_cast<DWORD>(out.size());
    file.bfOffBits = static_cast<DWORD>(start);
    std::memcpy(out.data(), &file, sizeof(file));
    std::memcpy(out.data() + sizeof(file), &info, sizeof(info));
    BITMAPINFO request = {};
    request.bmiHeader = info;
    if (!copied || ::GetDIBits(screen, bitmap, 0, h, out.data() + start,
                               &request, DIB_RGB_COLORS) != h) {
      out.clear();
    }
  }
  if (bitmap) ::DeleteObject(bitmap);
  if (memory) ::DeleteDC(memory);
  if (screen) ::ReleaseDC(nullptr, screen);
  if (visible) Show();
  return out;
}

bool Desktop::Autostart() {
  return ::RegGetValueW(HKEY_CURRENT_USER, kRunKey, kTitle, RRF_RT_REG_SZ,
                        nullptr, nullptr, nullptr) == ERROR_SUCCESS;
}

bool Desktop::SetAutostart(bool on) {
  if (!on) {
    const LSTATUS r =
        ::RegDeleteKeyValueW(HKEY_CURRENT_USER, kRunKey, kTitle);
    return r == ERROR_SUCCESS || r == ERROR_FILE_NOT_FOUND;
  }
  const std::wstring command = RunCommand();
  return !command.empty() &&
         ::RegSetKeyValueW(
             HKEY_CURRENT_USER, kRunKey, kTitle, REG_SZ, command.c_str(),
             static_cast<DWORD>((command.size() + 1) * sizeof(wchar_t))) ==
             ERROR_SUCCESS;
}

bool Desktop::ForwardToRunning(const std::string& link) {
  HWND window = ::FindWindowW(kWindowClass, kTitle);
  if (!window) return false;
  DWORD process = 0;
  ::GetWindowThreadProcessId(window, &process);
  ::AllowSetForegroundWindow(process);
  DWORD_PTR answer = 0;
  // Cửa sổ đang treo thì đừng treo theo.
  if (!::SendMessageTimeoutW(window, ShowMessage(), 0, 0, SMTO_ABORTIFHUNG,
                             5000, &answer)) {
    return false;
  }
  if (!link.empty()) {
    COPYDATASTRUCT data = {};
    data.dwData = kLinkData;
    data.cbData = static_cast<DWORD>(link.size());
    data.lpData = const_cast<char*>(link.data());
    ::SendMessageTimeoutW(window, WM_COPYDATA, 0,
                          reinterpret_cast<LPARAM>(&data), SMTO_ABORTIFHUNG,
                          5000, &answer);
  }
  return true;
}
