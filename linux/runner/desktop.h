#ifndef RUNNER_DESKTOP_H_
#define RUNNER_DESKTOP_H_

#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>

#include <string>
#include <utility>
#include <vector>

// Phần gốc của bản Linux: biểu tượng ở khay (StatusNotifierItem), chụp màn hình
// để tìm mã QR, chép mã không vào lịch sử bộ nhớ tạm, báo máy bị khoá hoặc ngủ.
// Mọi thứ đi qua D-Bus bằng GLib có sẵn trong GTK, không cần thêm thư viện.
class Desktop {
 public:
  // [hidden]: khởi động cùng máy, chỉ hiện cửa sổ khi được gọi hoặc khi khay đã tắt.
  Desktop(GtkApplication* app, GtkWindow* window, FlView* view, bool hidden);
  ~Desktop();
  Desktop(const Desktop&) = delete;
  Desktop& operator=(const Desktop&) = delete;

  void Show();
  // Địa chỉ mở từ ứng dụng khác hoặc từ lần chạy thứ hai.
  void Send(const char* event, const char* text);

 private:
  struct Shot;

  void OnCall(FlMethodCall* call);
  void CopySecret(const char* text);
  void Notice(const char* text);
  void Quit();

  void SetTray(bool on, FlValue* args);
  void StartTray();
  void StopTray();
  void Register();
  void MenuChanged();
  void Chosen(int id);
  GVariant* Layout(int id, int depth);
  GVariant* Properties(int id);
  std::vector<int> Children() const;
  static GVariant* Icons();

  void Capture(FlMethodCall* call);
  static gboolean CaptureHidden(gpointer shot);
  static void CapturePortal(Shot* shot);
  static void FinishShot(Shot* shot, GdkPixbuf* image, const char* error);

  void WatchSystem();
  void LoadSize();
  void SaveSize();

  GtkApplication* app_;
  GtkWindow* window_;
  FlMethodChannel* channel_ = nullptr;
  GDBusConnection* session_ = nullptr;
  GDBusConnection* system_ = nullptr;
  GCancellable* stopped_;
  std::vector<guint> session_signals_, system_signals_;

  bool hidden_, tray_ = false;
  std::string show_, scan_, lock_, quit_;
  std::vector<std::pair<std::string, std::string>> items_;
  guint watch_ = 0, item_ = 0, menu_ = 0, revision_ = 1, notice_ = 0;
};

#endif  // RUNNER_DESKTOP_H_
