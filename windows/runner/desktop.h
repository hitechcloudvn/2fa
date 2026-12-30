#ifndef RUNNER_DESKTOP_H_
#define RUNNER_DESKTOP_H_

#include <windows.h>
#include <shellapi.h>

#include <cstdint>
#include <functional>
#include <optional>
#include <string>
#include <vector>

// Khay hệ thống, phím tắt toàn máy, chụp màn hình và báo máy bị khoá.
// Chỉ dùng Win32 để chạy thử được mà không cần Flutter (tool/thu-khay.cpp).
class Desktop {
 public:
  // name: "search", "lock", "away", hoặc "link" kèm địa chỉ.
  using Event =
      std::function<void(const std::string& name, const std::string& text)>;

  Desktop(HWND window, HICON icon, Event event);
  ~Desktop();
  Desktop(const Desktop&) = delete;
  Desktop& operator=(const Desktop&) = delete;

  // Bật thì đóng cửa sổ chỉ đưa ứng dụng xuống khay.
  void SetTray(bool on, const std::wstring& show, const std::wstring& lock,
               const std::wstring& quit);
  bool tray() const { return tray_; }
  void Show();
  void Hide();

  // Có giá trị nghĩa là đã xử lý xong, không chuyển cho nơi khác.
  std::optional<LRESULT> Handle(UINT message, WPARAM wparam, LPARAM lparam);

  // Toàn bộ màn hình ở dạng tệp BMP, trừ cửa sổ của ứng dụng. Rỗng khi lỗi.
  std::vector<uint8_t> Capture();

  static bool Autostart();
  static bool SetAutostart(bool on);

  // Đã có cửa sổ đang chạy thì đưa nó lên, chuyển [link] (UTF-8) sang, trả về true.
  static bool ForwardToRunning(const std::string& link);

 private:
  void AddIcon();
  void RemoveIcon();
  void ShowMenu();

  HWND window_;
  HICON icon_;
  Event event_;
  bool tray_ = false;
  std::wstring show_, lock_, quit_;
};

#endif  // RUNNER_DESKTOP_H_
