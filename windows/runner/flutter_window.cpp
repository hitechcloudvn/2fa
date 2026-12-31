#include "flutter_window.h"

#include <flutter/standard_method_codec.h>

#include <cstring>
#include <optional>
#include <string>

#include "flutter/generated_plugin_registrant.h"
#include "resource.h"

namespace {

bool SetClipboardBytes(UINT format, const void* data, size_t size) {
  HGLOBAL memory = ::GlobalAlloc(GMEM_MOVEABLE, size);
  if (!memory) return false;
  std::memcpy(::GlobalLock(memory), data, size);
  ::GlobalUnlock(memory);
  if (::SetClipboardData(format, memory)) return true;
  ::GlobalFree(memory);
  return false;
}

std::wstring ToWide(const std::string& utf8) {
  int length = ::MultiByteToWideChar(CP_UTF8, 0, utf8.data(),
                                     static_cast<int>(utf8.size()), nullptr, 0);
  std::wstring wide(length, L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()),
                        wide.data(), length);
  return wide;
}

template <typename T>
T Argument(const flutter::EncodableMap* args, const char* name) {
  if (!args) return T();
  const auto found = args->find(flutter::EncodableValue(name));
  if (found == args->end()) return T();
  const T* value = std::get_if<T>(&found->second);
  return value ? *value : T();
}

// Chép văn bản, báo Windows không lưu vào lịch sử (Win+V) và không đồng bộ
// lên đám mây.
bool CopySecret(HWND window, const std::string& utf8) {
  int length = ::MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), -1, nullptr, 0);
  if (length <= 0) return false;
  std::wstring wide(length, L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, utf8.c_str(), -1, wide.data(), length);
  if (!::OpenClipboard(window)) return false;
  ::EmptyClipboard();
  bool ok = SetClipboardBytes(CF_UNICODETEXT, wide.data(),
                              wide.size() * sizeof(wchar_t));
  const DWORD no = 0;
  for (const wchar_t* name :
       {L"ExcludeClipboardContentFromMonitorProcessing",
        L"CanIncludeInClipboardHistory", L"CanUploadToCloudClipboard"}) {
    SetClipboardBytes(::RegisterClipboardFormatW(name), &no, sizeof(no));
  }
  ::CloseClipboard();
  return ok;
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(),
      "vn.hitechcloud.authenticator/platform",
      &flutter::StandardMethodCodec::GetInstance());
  desktop_ = std::make_unique<Desktop>(
      GetHandle(),
      ::LoadIconW(::GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON)),
      [this](const std::string& name, const std::string& text) {
        if (!channel_) return;
        channel_->InvokeMethod(
            name, std::make_unique<flutter::EncodableValue>(text));
      });
  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
    const std::string& method = call.method_name();
    if (method == "copySecret") {
      if (CopySecret(GetHandle(), Argument<std::string>(args, "text"))) {
        result->Success();
      } else {
        result->Error("clipboard", "The clipboard is in use");
      }
    } else if (method == "setTray") {
      desktop_->SetTray(Argument<bool>(args, "on"),
                        ToWide(Argument<std::string>(args, "show")),
                        ToWide(Argument<std::string>(args, "scan")),
                        ToWide(Argument<std::string>(args, "lock")),
                        ToWide(Argument<std::string>(args, "quit")));
      Desktop::SetTasks({{ToWide(Argument<std::string>(args, "scan")),
                          L"hitechcloud-2fa://screen"},
                         {ToWide(Argument<std::string>(args, "password")),
                          L"hitechcloud-2fa://password"},
                         {ToWide(Argument<std::string>(args, "lock")),
                          L"hitechcloud-2fa://lock"}});
      // Chạy ẩn mà khay đã tắt thì phải hiện, nếu không sẽ chẳng ai thấy.
      if (start_hidden_ && !desktop_->tray()) {
        start_hidden_ = false;
        desktop_->Show();
      }
      result->Success();
    } else if (method == "setQuick") {
      const auto ids = Argument<flutter::EncodableList>(args, "ids");
      const auto titles = Argument<flutter::EncodableList>(args, "titles");
      std::vector<std::pair<std::string, std::wstring>> items;
      for (size_t i = 0; i < ids.size() && i < titles.size(); i++) {
        const auto* id = std::get_if<std::string>(&ids[i]);
        const auto* title = std::get_if<std::string>(&titles[i]);
        if (id && title) items.emplace_back(*id, ToWide(*title));
      }
      desktop_->SetItems(std::move(items));
      result->Success();
    } else if (method == "notice") {
      const auto* text = std::get_if<std::string>(call.arguments());
      if (text) desktop_->Notice(ToWide(*text));
      result->Success();
    } else if (method == "showWindow") {
      start_hidden_ = false;
      desktop_->Show();
      result->Success();
    } else if (method == "minimize") {
      desktop_->Hide();
      result->Success();
    } else if (method == "quit") {
      result->Success();
      ::PostMessageW(GetHandle(),
                     ::RegisterWindowMessageW(
                         L"vn.hitechcloud.authenticator.quit"),
                     0, 0);
    } else if (method == "captureScreen") {
      result->Success(flutter::EncodableValue(desktop_->Capture()));
    } else if (method == "packageFamily") {
      result->Success(flutter::EncodableValue(Desktop::PackageFamily()));
    } else if (method == "autostart") {
      result->Success(flutter::EncodableValue(Desktop::Autostart()));
    } else if (method == "setAutostart") {
      const bool* on = std::get_if<bool>(call.arguments());
      result->Success(
          flutter::EncodableValue(on && Desktop::SetAutostart(*on)));
    } else {
      result->NotImplemented();
    }
  });
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    if (!start_hidden_) desktop_->ShowFirst();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  desktop_ = nullptr;
  channel_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Trước Flutter: đóng cửa sổ khi đang bật khay chỉ là ẩn đi.
  if (desktop_) {
    if (auto result = desktop_->Handle(message, wparam, lparam)) {
      return *result;
    }
  }

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
