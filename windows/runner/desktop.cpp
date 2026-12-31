#include "desktop.h"

#include <appmodel.h>
#include <propsys.h>
#include <shlobj.h>
#include <windowsx.h>
#include <wtsapi32.h>

#include <winrt/Windows.ApplicationModel.Activation.h>
#include <winrt/Windows.ApplicationModel.h>
#include <winrt/Windows.Foundation.h>

#include <cstring>
#include <thread>

namespace {

constexpr wchar_t kTitle[] = L"HiTechCloud 2FA";
constexpr wchar_t kWindowClass[] = L"FLUTTER_RUNNER_WIN32_WINDOW";
constexpr wchar_t kRunKey[] =
    L"Software\\Microsoft\\Windows\\CurrentVersion\\Run";
constexpr wchar_t kAppKey[] = L"Software\\vn.hitechcloud.authenticator";
// Trùng với TaskId trong windows/store/AppxManifest.xml.
constexpr wchar_t kStartupTask[] = L"KhoiDongCungMay";
constexpr UINT kTrayMessage = WM_APP + 1;
constexpr UINT kIconId = 1;
constexpr int kHotkeyId = 1;
constexpr ULONG_PTR kLinkData = 0x32464131;
constexpr DWORD kMaxLink = 64 * 1024;
constexpr char kLockLink[] = "hitechcloud-2fa://lock";
enum Command : UINT { kShow = 1, kScan, kLock, kQuit, kItems = 100 };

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

std::wstring Self() {
  wchar_t path[MAX_PATH * 4] = {};
  DWORD n = ::GetModuleFileNameW(nullptr, path, ARRAYSIZE(path));
  return n == 0 || n >= ARRAYSIZE(path) ? L"" : path;
}

std::wstring RunCommand() {
  const std::wstring self = Self();
  return self.empty() ? L"" : L"\"" + self + L"\" --hidden";
}

// Bản trên Microsoft Store: registry của gói là bản riêng, Windows không đọc
// khoá Run ở đó, nên phải bật tắt mục khởi động đã khai trong gói. Chờ ở luồng
// khác vì luồng giao diện không được chặn khi gọi WinRT.
bool StartupTaskIs(const bool* want) {
  bool on = false;
  std::thread([&] {
    try {
      winrt::init_apartment();
      using winrt::Windows::ApplicationModel::StartupTask;
      using winrt::Windows::ApplicationModel::StartupTaskState;
      auto task = StartupTask::GetAsync(kStartupTask).get();
      if (want && *want) {
        task.RequestEnableAsync().get();
      } else if (want) {
        task.Disable();
      }
      const auto state = task.State();
      on = state == StartupTaskState::Enabled ||
           state == StartupTaskState::EnabledByPolicy;
    } catch (const winrt::hresult_error&) {
    }
  }).join();
  return on;
}

// Tự trả lại đối tượng COM khi ra khỏi khối.
template <typename T>
struct Com {
  T* p = nullptr;
  ~Com() {
    if (p) p->Release();
  }
  T* operator->() const { return p; }
};

bool AddTask(IObjectCollection* all, const std::wstring& self,
             const std::pair<std::wstring, std::wstring>& task) {
  // PKEY_Title: thiếu tên này thì Windows bỏ qua cả mục.
  const PROPERTYKEY title = {
      {0xF29F85E0, 0x4FF9, 0x1068, {0xAB, 0x91, 0x08, 0x00, 0x2B, 0x27, 0xB3, 0xD9}}, 2};
  Com<IShellLinkW> link;
  Com<IPropertyStore> store;
  if (FAILED(::CoCreateInstance(CLSID_ShellLink, nullptr, CLSCTX_INPROC_SERVER,
                                IID_PPV_ARGS(&link.p))) ||
      FAILED(link->QueryInterface(IID_PPV_ARGS(&store.p)))) {
    return false;
  }
  link->SetPath(self.c_str());
  link->SetArguments(task.second.c_str());
  link->SetIconLocation(self.c_str(), 0);
  PROPVARIANT text;
  ::ZeroMemory(&text, sizeof(text));
  text.vt = VT_LPWSTR;
  text.pwszVal = const_cast<wchar_t*>(task.first.c_str());
  return SUCCEEDED(store->SetValue(title, text)) &&
         SUCCEEDED(store->Commit()) && SUCCEEDED(all->AddObject(link.p));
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

bool Desktop::SetTasks(
    const std::vector<std::pair<std::wstring, std::wstring>>& tasks) {
  const std::wstring self = Self();
  Com<ICustomDestinationList> list;
  Com<IObjectArray> removed, ready;
  Com<IObjectCollection> all;
  UINT slots = 0;
  if (self.empty() ||
      FAILED(::CoCreateInstance(CLSID_DestinationList, nullptr,
                                CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&list.p))) ||
      FAILED(::CoCreateInstance(CLSID_EnumerableObjectCollection, nullptr,
                                CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&all.p))) ||
      FAILED(list->BeginList(&slots, IID_PPV_ARGS(&removed.p)))) {
    return false;
  }
  for (const auto& task : tasks) {
    if (!AddTask(all.p, self, task)) return false;
  }
  return SUCCEEDED(all->QueryInterface(IID_PPV_ARGS(&ready.p))) &&
         SUCCEEDED(list->AddUserTasks(ready.p)) &&
         SUCCEEDED(list->CommitList());
}

void Desktop::SetTray(bool on, const std::wstring& show,
                      const std::wstring& scan, const std::wstring& lock,
                      const std::wstring& quit) {
  show_ = show;
  scan_ = scan;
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

void Desktop::SetItems(
    std::vector<std::pair<std::string, std::wstring>> items) {
  items_ = std::move(items);
}

void Desktop::Notice(const std::wstring& text) {
  if (!tray_) return;
  NOTIFYICONDATAW d = {};
  d.cbSize = sizeof(d);
  d.hWnd = window_;
  d.uID = kIconId;
  d.uFlags = NIF_INFO | NIF_REALTIME;
  d.dwInfoFlags = NIIF_NOSOUND | NIIF_RESPECT_QUIET_TIME;
  ::lstrcpynW(d.szInfoTitle, kTitle, ARRAYSIZE(d.szInfoTitle));
  ::lstrcpynW(d.szInfo, text.c_str(), ARRAYSIZE(d.szInfo));
  ::Shell_NotifyIconW(NIM_MODIFY, &d);
}

void Desktop::SavePlacement() {
  if (!placed_) return;  // Chạy ẩn từ đầu tới cuối: chỗ cũ vẫn đúng.
  WINDOWPLACEMENT p = {};
  p.length = sizeof(p);
  if (::GetWindowPlacement(window_, &p)) {
    ::RegSetKeyValueW(HKEY_CURRENT_USER, kAppKey, L"Window", REG_BINARY, &p,
                      sizeof(p));
  }
}

void Desktop::ShowFirst() {
  placed_ = true;
  WINDOWPLACEMENT p = {};
  DWORD size = sizeof(p);
  // Windows tự kéo cửa sổ về màn hình đang có, nếu màn hình cũ đã rút ra.
  if (::RegGetValueW(HKEY_CURRENT_USER, kAppKey, L"Window", RRF_RT_REG_BINARY,
                     nullptr, &p, &size) == ERROR_SUCCESS &&
      size == sizeof(p) && p.length == sizeof(p)) {
    const bool maximized = p.showCmd == SW_SHOWMAXIMIZED ||
                           (p.showCmd != SW_SHOWNORMAL &&
                            (p.flags & WPF_RESTORETOMAXIMIZED) != 0);
    p.showCmd = maximized ? SW_SHOWMAXIMIZED : SW_SHOWNORMAL;
    p.flags = 0;
    if (::SetWindowPlacement(window_, &p)) return;
  }
  ::ShowWindow(window_, SW_SHOWNORMAL);
}

void Desktop::RemoveIcon() {
  NOTIFYICONDATAW d = {};
  d.cbSize = sizeof(d);
  d.hWnd = window_;
  d.uID = kIconId;
  ::Shell_NotifyIconW(NIM_DELETE, &d);
}

void Desktop::Show() {
  if (placed_) {
    ::ShowWindow(window_, ::IsIconic(window_) ? SW_RESTORE : SW_SHOW);
  } else {
    ShowFirst();
  }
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
  // Bảng chọn đang mở vẫn nhận tin nhắn: khoá ứng dụng giữa chừng thì danh sách
  // đổi, nên giữ lại đúng danh sách người dùng nhìn thấy.
  const auto items = items_;
  for (size_t i = 0; i < items.size(); i++) {
    std::wstring label;
    for (wchar_t c : items[i].second) {
      if (c == L'\t' || c == L'\n') c = L' ';
      label += c;
      if (c == L'&') label += c;  // Một dấu & là gạch chân chữ đứng sau.
    }
    ::AppendMenuW(menu, MF_STRING, kItems + i, label.c_str());
  }
  if (!items.empty()) ::AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  ::AppendMenuW(menu, MF_STRING, kShow, show_.c_str());
  ::AppendMenuW(menu, MF_STRING, kScan, scan_.c_str());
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
  if (chosen >= kItems && chosen - kItems < items.size()) {
    event_("copy", items[chosen - kItems].first);
  }
  if (chosen == kShow) Show();
  if (chosen == kScan) {
    Show();
    event_("link", "hitechcloud-2fa://screen");
  }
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
    case WM_ENDSESSION:
      if (wparam) SavePlacement();
      return std::nullopt;
    case WM_DESTROY:
      SavePlacement();
      return std::nullopt;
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

std::string Desktop::PackageFamily() {
  wchar_t name[PACKAGE_FAMILY_NAME_MAX_LENGTH + 1] = {};
  UINT32 n = ARRAYSIZE(name);
  if (::GetCurrentPackageFamilyName(&n, name) != ERROR_SUCCESS) return "";
  // Tên gói chỉ có chữ cái, chữ số, dấu chấm, gạch ngang và gạch dưới.
  std::string text;
  for (const wchar_t* c = name; *c; ++c) text += static_cast<char>(*c);
  return text;
}

bool Desktop::OpenedAtLogin() {
  if (PackageFamily().empty()) return false;
  try {
    const auto args =
        winrt::Windows::ApplicationModel::AppInstance::GetActivatedEventArgs();
    return args && args.Kind() == winrt::Windows::ApplicationModel::Activation::
                                      ActivationKind::StartupTask;
  } catch (const winrt::hresult_error&) {
    return false;
  }
}

bool Desktop::Autostart() {
  if (!PackageFamily().empty()) return StartupTaskIs(nullptr);
  return ::RegGetValueW(HKEY_CURRENT_USER, kRunKey, kTitle, RRF_RT_REG_SZ,
                        nullptr, nullptr, nullptr) == ERROR_SUCCESS;
}

bool Desktop::SetAutostart(bool on) {
  if (!PackageFamily().empty()) return StartupTaskIs(&on) == on;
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
  // Cửa sổ đang treo thì đừng treo theo. Chỉ khoá thì không cần đưa cửa sổ lên.
  if (link != kLockLink &&
      !::SendMessageTimeoutW(window, ShowMessage(), 0, 0, SMTO_ABORTIFHUNG,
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
