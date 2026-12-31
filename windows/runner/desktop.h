#ifndef RUNNER_DESKTOP_H_
#define RUNNER_DESKTOP_H_

#include <windows.h>
#include <shellapi.h>

#include <cstdint>
#include <functional>
#include <optional>
#include <string>
#include <utility>
#include <vector>

// Khay hệ thống, phím tắt toàn máy, chụp màn hình và báo máy bị khoá.
// Chỉ dùng Win32 để chạy thử được mà không cần Flutter (tool/thu-khay.cpp).
class Desktop {
 public:
  // name: "search", "lock", "away", "link" kèm địa chỉ, "copy" kèm mã số của mục
  // vừa chọn trong [SetItems].
  using Event =
      std::function<void(const std::string& name, const std::string& text)>;

  Desktop(HWND window, HICON icon, Event event);
  ~Desktop();
  Desktop(const Desktop&) = delete;
  Desktop& operator=(const Desktop&) = delete;

  // Bật thì đóng cửa sổ chỉ đưa ứng dụng xuống khay.
  void SetTray(bool on, const std::wstring& show, const std::wstring& scan,
               const std::wstring& lock, const std::wstring& quit);
  bool tray() const { return tray_; }

  // Các mục lấy mã nhanh trong bảng chọn ở khay: mã số và tên.
  void SetItems(std::vector<std::pair<std::string, std::wstring>> items);

  // Các việc trong bảng chọn khi bấm chuột phải vào biểu tượng trên thanh tác
  // vụ: tên và địa chỉ, Windows mở ứng dụng lần nữa với địa chỉ đó. Trả về false
  // khi Windows không nhận.
  static bool SetTasks(
      const std::vector<std::pair<std::wstring, std::wstring>>& tasks);

  // Báo ngắn ở khay, không có tiếng.
  void Notice(const std::wstring& text);

  // Hiện cửa sổ ở chỗ và cỡ của lần dùng trước.
  void ShowFirst();
  void Show();
  void Hide();

  // Có giá trị nghĩa là đã xử lý xong, không chuyển cho nơi khác.
  std::optional<LRESULT> Handle(UINT message, WPARAM wparam, LPARAM lparam);

  // Toàn bộ màn hình ở dạng tệp BMP, trừ cửa sổ của ứng dụng. Rỗng khi lỗi.
  std::vector<uint8_t> Capture();

  // Tên họ gói khi chạy từ Microsoft Store, rỗng với bản cài thường.
  static std::string PackageFamily();
  // Gói Store do Windows mở lúc đăng nhập, không kèm được tham số --hidden.
  static bool OpenedAtLogin();
  static bool Autostart();
  static bool SetAutostart(bool on);

  // Đã có cửa sổ đang chạy thì đưa nó lên, chuyển [link] (UTF-8) sang, trả về true.
  static bool ForwardToRunning(const std::string& link);

 private:
  void AddIcon();
  void RemoveIcon();
  void ShowMenu();
  void SavePlacement();

  HWND window_;
  HICON icon_;
  Event event_;
  bool tray_ = false;
  bool placed_ = false;  // Đã đưa cửa sổ về chỗ của lần dùng trước.
  std::wstring show_, scan_, lock_, quit_;
  std::vector<std::pair<std::string, std::wstring>> items_;
};

#endif  // RUNNER_DESKTOP_H_
