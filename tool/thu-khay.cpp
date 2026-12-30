// Chạy thử windows/runner/desktop.cpp mà không cần Flutter, trên Windows hoặc Wine,
// xem tool/thu-bo-cai.sh.
#include <cstdio>
#include <cstring>

#include "desktop.h"

static Desktop* desktop;
static std::string events;
static bool destroyed = false;
static int failed = 0;

static LRESULT CALLBACK Proc(HWND w, UINT m, WPARAM a, LPARAM b) {
  if (desktop) {
    if (auto r = desktop->Handle(m, a, b)) return *r;
  }
  if (m == WM_DESTROY) destroyed = true;
  return DefWindowProcW(w, m, a, b);
}

static void Check(bool ok, const char* what) {
  std::printf("%s %s\n", ok ? "dat " : "HONG", what);
  if (!ok) failed++;
}

static void Pump() {
  MSG m;
  while (PeekMessageW(&m, nullptr, 0, 0, PM_REMOVE)) DispatchMessageW(&m);
}

int main(int argc, char** argv) {
  // Vai lần chạy thứ hai: chuyển liên kết sang cửa sổ đang mở rồi thoát.
  if (argc > 1 && !std::strcmp(argv[1], "gui")) {
    return Desktop::ForwardToRunning("otpauth://totp/Thử?secret=AAAA") ? 0 : 1;
  }
#ifndef CHAY
  Check(!Desktop::ForwardToRunning(""), "chua co cua so nao dang chay");
#else
  if (Desktop::ForwardToRunning("")) return 0;
#endif
  WNDCLASSW c = {};
  c.lpszClassName = L"FLUTTER_RUNNER_WIN32_WINDOW";
  c.lpfnWndProc = Proc;
  c.hInstance = GetModuleHandleW(nullptr);
  RegisterClassW(&c);
  HWND w = CreateWindowW(c.lpszClassName, L"HiTechCloud 2FA", WS_OVERLAPPEDWINDOW, 0, 0, 400, 300, nullptr, nullptr, c.hInstance, nullptr);
  Desktop d(w, LoadIconW(nullptr, reinterpret_cast<LPCWSTR>(IDI_APPLICATION)),
            [](const std::string& n, const std::string& t) { events += n + ":" + t + ";"; });
  desktop = &d;
  d.Show();
#ifdef CHAY
  // Đóng vai ứng dụng đang nằm ở khay, để thử bộ cài thay tệp lúc đang chạy (tool/thu-bo-cai.sh).
  d.SetTray(true, L"Mở", L"Khoá", L"Thoát");
  d.Hide();
  while (!destroyed && WaitMessage()) Pump();
  desktop = nullptr;
  return 0;
#endif
  Check(IsWindowVisible(w), "hien cua so");
  d.SetTray(true, L"Mở", L"Khoá", L"Thoát");
  SendMessageW(w, WM_CLOSE, 0, 0);
  Check(!IsWindowVisible(w) && !destroyed, "bat khay: dong la an");
  SendMessageW(w, WM_HOTKEY, 1, 0);
  Check(IsWindowVisible(w) && events == "search:;", "phim tat dua cua so len");
  d.Hide();
  Check(!IsWindowVisible(w), "an xuong khay");
  events.clear();

  wchar_t self[MAX_PATH];
  GetModuleFileNameW(nullptr, self, MAX_PATH);
  std::wstring command = L"\"" + std::wstring(self) + L"\" gui";
  STARTUPINFOW si = {};
  si.cb = sizeof(si);
  PROCESS_INFORMATION pi;
  CreateProcessW(nullptr, command.data(), nullptr, nullptr, FALSE, 0, nullptr, nullptr, &si, &pi);
  while (MsgWaitForMultipleObjects(1, &pi.hProcess, FALSE, 10000, QS_ALLINPUT) == WAIT_OBJECT_0 + 1) Pump();
  DWORD code = 9;
  GetExitCodeProcess(pi.hProcess, &code);
  Check(code == 0 && IsWindowVisible(w), "mo lan hai: dua cua so cu len");
  Check(events == "link:otpauth://totp/Th\xE1\xBB\xAD?secret=AAAA;", "chuyen lien ket sang, dung dau tieng Viet");

  events.clear();
  SendMessageW(w, WM_WTSSESSION_CHANGE, 7, 0);
  SendMessageW(w, WM_POWERBROADCAST, PBT_APMSUSPEND, 0);
  Check(events == "away:;away:;", "khoa may, ngu");

  auto bmp = d.Capture();
  Check(bmp.size() > 54 && bmp[0] == 'B' && bmp[1] == 'M', "chup man hinh");
  Check(IsWindowVisible(w), "chup xong hien lai cua so");
  if (argc > 1) {
    if (FILE* f = std::fopen(argv[1], "wb")) {
      std::fwrite(bmp.data(), 1, bmp.size(), f);
      std::fclose(f);
    }
  }

  Check(!Desktop::Autostart() && Desktop::SetAutostart(true) && Desktop::Autostart(), "bat khoi dong cung may");
  Check(Desktop::SetAutostart(false) && !Desktop::Autostart() && Desktop::SetAutostart(false), "tat khoi dong cung may");

  d.Hide();
  d.SetTray(false, L"", L"", L"");
  Check(IsWindowVisible(w), "tat khay khi dang an thi hien lai");
  d.SetTray(true, L"Mở", L"Khoá", L"Thoát");
  SendMessageW(w, RegisterWindowMessageW(L"vn.hitechcloud.authenticator.quit"), 0, 0);
  Check(destroyed, "bo cai yeu cau thoat");
  desktop = nullptr;
  return failed;
}
