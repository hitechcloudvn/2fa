#include "desktop.h"

#ifdef GDK_WINDOWING_X11
#include <gdk/gdkx.h>
#endif
#include <gio/gio.h>
#include <glib/gstdio.h>

#include <cstring>

namespace {

constexpr char kTitle[] = "HiTechCloud 2FA";
constexpr char kWatcher[] = "org.kde.StatusNotifierWatcher";
constexpr char kItemPath[] = "/StatusNotifierItem";
constexpr char kMenuPath[] = "/MenuBar";
constexpr char kPortal[] = "org.freedesktop.portal.Desktop";
enum Entry { kShow = 1, kScan, kLock, kQuit, kLine1, kLine2, kItems = 100 };

constexpr char kItemXml[] = R"xml(<node><interface name="org.kde.StatusNotifierItem">
<property name="Category" type="s" access="read"/>
<property name="Id" type="s" access="read"/>
<property name="Title" type="s" access="read"/>
<property name="Status" type="s" access="read"/>
<property name="IconName" type="s" access="read"/>
<property name="IconPixmap" type="a(iiay)" access="read"/>
<property name="ToolTip" type="(sa(iiay)ss)" access="read"/>
<property name="ItemIsMenu" type="b" access="read"/>
<property name="Menu" type="o" access="read"/>
<method name="Activate"><arg type="i" direction="in"/><arg type="i" direction="in"/></method>
<method name="SecondaryActivate"><arg type="i" direction="in"/><arg type="i" direction="in"/></method>
<method name="ContextMenu"><arg type="i" direction="in"/><arg type="i" direction="in"/></method>
<method name="Scroll"><arg type="i" direction="in"/><arg type="s" direction="in"/></method>
</interface></node>)xml";

constexpr char kMenuXml[] = R"xml(<node><interface name="com.canonical.dbusmenu">
<property name="Version" type="u" access="read"/>
<property name="TextDirection" type="s" access="read"/>
<property name="Status" type="s" access="read"/>
<property name="IconThemePath" type="as" access="read"/>
<method name="GetLayout"><arg type="i" direction="in"/><arg type="i" direction="in"/><arg type="as" direction="in"/><arg type="u" direction="out"/><arg type="(ia{sv}av)" direction="out"/></method>
<method name="GetGroupProperties"><arg type="ai" direction="in"/><arg type="as" direction="in"/><arg type="a(ia{sv})" direction="out"/></method>
<method name="GetProperty"><arg type="i" direction="in"/><arg type="s" direction="in"/><arg type="v" direction="out"/></method>
<method name="Event"><arg type="i" direction="in"/><arg type="s" direction="in"/><arg type="v" direction="in"/><arg type="u" direction="in"/></method>
<method name="EventGroup"><arg type="a(isvu)" direction="in"/><arg type="ai" direction="out"/></method>
<method name="AboutToShow"><arg type="i" direction="in"/><arg type="b" direction="out"/></method>
<method name="AboutToShowGroup"><arg type="ai" direction="in"/><arg type="ai" direction="out"/><arg type="ai" direction="out"/></method>
<signal name="LayoutUpdated"><arg type="u"/><arg type="i"/></signal>
</interface></node>)xml";

GDBusInterfaceInfo* Interface(const char* xml) {
  g_autoptr(GDBusNodeInfo) node = g_dbus_node_info_new_for_xml(xml, nullptr);
  return g_dbus_interface_info_ref(node->interfaces[0]);
}

std::string Text(FlValue* args, const char* name) {
  FlValue* v = fl_value_lookup_string(args, name);
  return v && fl_value_get_type(v) == FL_VALUE_TYPE_STRING
             ? fl_value_get_string(v)
             : "";
}

std::string SizeFile() {
  g_autofree gchar* p = g_build_filename(g_get_user_config_dir(),
                                         APPLICATION_ID, "window.ini", nullptr);
  return p;
}

}  // namespace

struct Desktop::Shot {
  Desktop* desktop;
  FlMethodCall* call;
  bool visible;
  guint signal = 0, timeout = 0;
};

Desktop::Desktop(GtkApplication* app, GtkWindow* window, FlView* view,
                 bool hidden)
    : app_(app), window_(window), stopped_(g_cancellable_new()),
      hidden_(hidden) {
  LoadSize();
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  channel_ = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "vn.hitechcloud.authenticator/platform", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(
      channel_,
      [](FlMethodChannel*, FlMethodCall* call, gpointer self) {
        static_cast<Desktop*>(self)->OnCall(call);
      },
      this, nullptr);
  // Trước Flutter: đang bật khay thì đóng cửa sổ chỉ là ẩn đi.
  g_signal_connect(
      window_, "delete-event",
      G_CALLBACK(+[](GtkWidget* w, GdkEvent*, gpointer data) -> gboolean {
        auto* self = static_cast<Desktop*>(data);
        self->SaveSize();
        if (!self->tray_) return FALSE;
        gtk_widget_hide(w);
        return TRUE;
      }),
      this);
  WatchSystem();
}

Desktop::~Desktop() {
  g_cancellable_cancel(stopped_);
  StopTray();
  if (notice_) g_source_remove(notice_);
  for (guint id : session_signals_) {
    g_dbus_connection_signal_unsubscribe(session_, id);
  }
  for (guint id : system_signals_) {
    g_dbus_connection_signal_unsubscribe(system_, id);
  }
  g_clear_object(&session_);
  g_clear_object(&system_);
  g_clear_object(&channel_);
  g_clear_object(&stopped_);
}

void Desktop::Show() {
  hidden_ = false;
  gtk_window_present(window_);
}

// Huỷ cửa sổ để Flutter dừng luồng vẽ trước, rồi GTK tự thoát vì hết cửa sổ. Gọi
// thẳng g_application_quit thì thỉnh thoảng sập, do luồng vẽ còn chạy lúc thoát.
void Desktop::Quit() {
  SaveSize();
  g_idle_add(
      [](gpointer window) -> gboolean {
        gtk_widget_destroy(GTK_WIDGET(window));
        return G_SOURCE_REMOVE;
      },
      window_);
}

void Desktop::Send(const char* event, const char* text) {
  g_autoptr(FlValue) value = fl_value_new_string(text);
  fl_method_channel_invoke_method(channel_, event, value, nullptr, nullptr,
                                  nullptr);
}

void Desktop::OnCall(FlMethodCall* call) {
  const std::string method = fl_method_call_get_name(call);
  FlValue* args = fl_method_call_get_args(call);
  const FlValueType type = fl_value_get_type(args);
  if (method == "captureScreen") return Capture(call);
  if (method == "copySecret") {
    CopySecret(Text(args, "text").c_str());
  } else if (method == "setTray") {
    FlValue* on = fl_value_lookup_string(args, "on");
    SetTray(on && fl_value_get_bool(on), args);
  } else if (method == "setQuick") {
    FlValue* ids = fl_value_lookup_string(args, "ids");
    FlValue* titles = fl_value_lookup_string(args, "titles");
    items_.clear();
    for (size_t i = 0; ids && titles && i < fl_value_get_length(ids); i++) {
      items_.emplace_back(fl_value_get_string(fl_value_get_list_value(ids, i)),
                          fl_value_get_string(fl_value_get_list_value(titles, i)));
    }
    MenuChanged();
  } else if (method == "notice" && type == FL_VALUE_TYPE_STRING) {
    Notice(fl_value_get_string(args));
  } else if (method == "showWindow") {
    Show();
  } else if (method == "minimize") {
    tray_ ? gtk_widget_hide(GTK_WIDGET(window_)) : gtk_window_iconify(window_);
  } else if (method == "quit") {
    Quit();
  } else {
    fl_method_call_respond_not_implemented(call, nullptr);
    return;
  }
  fl_method_call_respond_success(call, nullptr, nullptr);
}

// Kèm dấu hiệu "đây là mật khẩu" mà Klipper của KDE và nhiều trình lưu lịch sử
// bộ nhớ tạm khác nhận ra để bỏ qua.
void Desktop::CopySecret(const char* text) {
  static const char kHint[] = "x-kde-passwordManagerHint";
  enum { kText, kSecret };
  GtkTargetList* list = gtk_target_list_new(nullptr, 0);
  gtk_target_list_add_text_targets(list, kText);
  gtk_target_list_add(list, gdk_atom_intern_static_string(kHint), 0, kSecret);
  gint n = 0;
  GtkTargetEntry* targets = gtk_target_table_new_from_list(list, &n);
  gtk_clipboard_set_with_data(
      gtk_clipboard_get(GDK_SELECTION_CLIPBOARD), targets, n,
      [](GtkClipboard*, GtkSelectionData* out, guint info, gpointer data) {
        if (info == kSecret) {
          gtk_selection_data_set(
              out, gdk_atom_intern_static_string(kHint), 8,
              reinterpret_cast<const guchar*>("secret"), 6);
        } else {
          gtk_selection_data_set_text(out, static_cast<char*>(data), -1);
        }
      },
      [](GtkClipboard*, gpointer data) { g_free(data); }, g_strdup(text));
  gtk_target_table_free(targets, n);
  gtk_target_list_unref(list);
}

void Desktop::Notice(const char* text) {
  g_autoptr(GNotification) n = g_notification_new(kTitle);
  g_notification_set_body(n, text);
  g_application_send_notification(G_APPLICATION(app_), "notice", n);
  if (notice_) g_source_remove(notice_);
  notice_ = g_timeout_add_seconds(
      4,
      [](gpointer data) -> gboolean {
        auto* self = static_cast<Desktop*>(data);
        self->notice_ = 0;
        g_application_withdraw_notification(G_APPLICATION(self->app_),
                                            "notice");
        return G_SOURCE_REMOVE;
      },
      this);
}

// Khay hệ thống.

void Desktop::SetTray(bool on, FlValue* args) {
  show_ = Text(args, "show");
  scan_ = Text(args, "scan");
  lock_ = Text(args, "lock");
  quit_ = Text(args, "quit");
  const bool alone = !on && (tray_ || hidden_);
  if (on != tray_) {
    tray_ = on;
    on ? StartTray() : StopTray();
  }
  // Đang ẩn mà không còn khay thì phải hiện, nếu không sẽ chẳng ai thấy.
  if (alone && !gtk_widget_get_visible(GTK_WIDGET(window_))) Show();
  MenuChanged();
}

void Desktop::StartTray() {
  if (!session_) return;  // Không có D-Bus thì mở lại ứng dụng để hiện cửa sổ.
  static const GDBusInterfaceVTable item = {
      [](GDBusConnection*, const gchar*, const gchar*, const gchar*,
         const gchar* method, GVariant*, GDBusMethodInvocation* call,
         gpointer data) {
        auto* self = static_cast<Desktop*>(data);
        g_dbus_method_invocation_return_value(call, nullptr);
        if (!g_strcmp0(method, "Activate")) self->Show();
      },
      [](GDBusConnection*, const gchar*, const gchar*, const gchar*,
         const gchar* name, GError**, gpointer) -> GVariant* {
        const std::string n = name;
        if (n == "Category") return g_variant_new_string("ApplicationStatus");
        if (n == "Id") return g_variant_new_string(APPLICATION_ID);
        if (n == "Title") return g_variant_new_string(kTitle);
        if (n == "Status") return g_variant_new_string("Active");
        if (n == "IconName") return g_variant_new_string("");
        if (n == "IconPixmap") return Icons();
        if (n == "ItemIsMenu") return g_variant_new_boolean(FALSE);
        if (n == "Menu") return g_variant_new_object_path(kMenuPath);
        return g_variant_new("(s@a(iiay)ss)", "", Icons(), kTitle, "");
      },
      nullptr,
      {}};
  static const GDBusInterfaceVTable menu = {
      [](GDBusConnection*, const gchar*, const gchar*, const gchar*,
         const gchar* name, GVariant* args, GDBusMethodInvocation* call,
         gpointer data) {
        auto* self = static_cast<Desktop*>(data);
        const std::string method = name;
        GVariant* out = nullptr;
        int chosen = 0;
        if (method == "GetLayout") {
          gint id, depth;
          g_variant_get_child(args, 0, "i", &id);
          g_variant_get_child(args, 1, "i", &depth);
          out = g_variant_new("(u@(ia{sv}av))", self->revision_,
                              self->Layout(id, depth));
        } else if (method == "GetGroupProperties") {
          GVariantBuilder b;
          g_variant_builder_init(&b, G_VARIANT_TYPE("a(ia{sv})"));
          g_autoptr(GVariant) ids = g_variant_get_child_value(args, 0);
          std::vector<int> wanted;
          for (gsize i = 0; i < g_variant_n_children(ids); i++) {
            gint id;
            g_variant_get_child(ids, i, "i", &id);
            wanted.push_back(id);
          }
          // Danh sách rỗng nghĩa là hỏi tất cả.
          for (int id : wanted.empty() ? self->Children() : wanted) {
            g_variant_builder_add(&b, "(i@a{sv})", id, self->Properties(id));
          }
          out = g_variant_new("(a(ia{sv}))", &b);
        } else if (method == "GetProperty") {
          gint id;
          const gchar* key;
          g_variant_get(args, "(i&s)", &id, &key);
          g_autoptr(GVariant) all =
              g_variant_ref_sink(self->Properties(id));
          g_autoptr(GVariant) value =
              g_variant_lookup_value(all, key, nullptr);
          out = g_variant_new("(v)", value ? value : g_variant_new_string(""));
        } else if (method == "Event") {
          const gchar* kind;
          gint id;
          g_variant_get_child(args, 0, "i", &id);
          g_variant_get_child(args, 1, "&s", &kind);
          if (!g_strcmp0(kind, "clicked")) chosen = id;
        } else if (method == "EventGroup") {
          g_autoptr(GVariant) events = g_variant_get_child_value(args, 0);
          for (gsize i = 0; i < g_variant_n_children(events); i++) {
            const gchar* kind;
            gint id;
            g_variant_get_child(events, i, "(i&svu)", &id, &kind, nullptr,
                                nullptr);
            if (!g_strcmp0(kind, "clicked")) chosen = id;
          }
          out = g_variant_new("(@ai)", g_variant_new("ai", nullptr));
        } else if (method == "AboutToShow") {
          out = g_variant_new("(b)", FALSE);
        } else {
          out = g_variant_new("(@ai@ai)", g_variant_new("ai", nullptr),
                              g_variant_new("ai", nullptr));
        }
        g_dbus_method_invocation_return_value(call, out);
        if (chosen) self->Chosen(chosen);
      },
      [](GDBusConnection*, const gchar*, const gchar*, const gchar*,
         const gchar* name, GError**, gpointer) -> GVariant* {
        const std::string n = name;
        if (n == "Version") return g_variant_new_uint32(3);
        if (n == "TextDirection") return g_variant_new_string("ltr");
        if (n == "Status") return g_variant_new_string("normal");
        return g_variant_new("as", nullptr);
      },
      nullptr,
      {}};
  static GDBusInterfaceInfo* item_info = Interface(kItemXml);
  static GDBusInterfaceInfo* menu_info = Interface(kMenuXml);
  item_ = g_dbus_connection_register_object(session_, kItemPath, item_info,
                                            &item, this, nullptr, nullptr);
  menu_ = g_dbus_connection_register_object(session_, kMenuPath, menu_info,
                                            &menu, this, nullptr, nullptr);
  // Thanh công cụ khởi động lại, hoặc lên sau ứng dụng, thì đăng ký lần nữa.
  watch_ = g_bus_watch_name_on_connection(
      session_, kWatcher, G_BUS_NAME_WATCHER_FLAGS_AUTO_START,
      [](GDBusConnection*, const gchar*, const gchar*, gpointer self) {
        static_cast<Desktop*>(self)->Register();
      },
      nullptr, this, nullptr);
}

void Desktop::StopTray() {
  if (watch_) g_bus_unwatch_name(watch_);
  if (item_) {
    g_dbus_connection_unregister_object(session_, item_);
    // Khay chỉ bỏ biểu tượng khi thấy tên biến mất, mà tên này còn dùng cho việc
    // khác: báo trạng thái để nó ẩn đi.
    g_dbus_connection_emit_signal(
        session_, nullptr, kItemPath, "org.kde.StatusNotifierItem",
        "NewStatus", g_variant_new("(s)", "Passive"), nullptr);
  }
  if (menu_) g_dbus_connection_unregister_object(session_, menu_);
  watch_ = item_ = menu_ = 0;
}

void Desktop::Register() {
  g_dbus_connection_call(
      session_, kWatcher, "/StatusNotifierWatcher", kWatcher,
      "RegisterStatusNotifierItem",
      g_variant_new("(s)", g_dbus_connection_get_unique_name(session_)),
      nullptr, G_DBUS_CALL_FLAGS_NONE, -1, stopped_, nullptr, nullptr);
  g_dbus_connection_emit_signal(session_, nullptr, kItemPath,
                                "org.kde.StatusNotifierItem", "NewStatus",
                                g_variant_new("(s)", "Active"), nullptr);
}

void Desktop::MenuChanged() {
  if (!menu_) return;
  g_dbus_connection_emit_signal(
      session_, nullptr, kMenuPath, "com.canonical.dbusmenu", "LayoutUpdated",
      g_variant_new("(ui)", ++revision_, 0), nullptr);
}

void Desktop::Chosen(int id) {
  if (id >= kItems && static_cast<size_t>(id - kItems) < items_.size()) {
    Send("copy", items_[id - kItems].first.c_str());
  }
  if (id == kShow) Show();
  if (id == kScan) {
    Show();
    Send("link", "hitechcloud-2fa://screen");
  }
  if (id == kLock) Send("lock", "");
  if (id == kQuit) Quit();
}

std::vector<int> Desktop::Children() const {
  std::vector<int> all;
  for (size_t i = 0; i < items_.size(); i++) all.push_back(kItems + i);
  if (!items_.empty()) all.push_back(kLine1);
  for (int id : {kShow, kScan, kLock, kLine2, kQuit}) all.push_back(id);
  return all;
}

GVariant* Desktop::Properties(int id) {
  GVariantBuilder b;
  g_variant_builder_init(&b, G_VARIANT_TYPE_VARDICT);
  if (id == 0) {
    g_variant_builder_add(&b, "{sv}", "children-display",
                          g_variant_new_string("submenu"));
  } else if (id == kLine1 || id == kLine2) {
    g_variant_builder_add(&b, "{sv}", "type",
                          g_variant_new_string("separator"));
  } else {
    const size_t at = static_cast<size_t>(id) - kItems;
    const std::string text = id == kShow   ? show_
                             : id == kScan ? scan_
                             : id == kLock ? lock_
                             : id == kQuit ? quit_
                             : id >= kItems && at < items_.size()
                                 ? items_[at].second
                                 : "";
    std::string label;
    for (char c : text) {
      label += c;
      if (c == '_') label += c;  // Một dấu _ là gạch chân chữ đứng sau.
    }
    g_variant_builder_add(&b, "{sv}", "label",
                          g_variant_new_string(label.c_str()));
  }
  return g_variant_builder_end(&b);
}

GVariant* Desktop::Layout(int id, int depth) {
  GVariantBuilder children;
  g_variant_builder_init(&children, G_VARIANT_TYPE("av"));
  if (id == 0 && depth != 0) {
    for (int child : Children()) {
      g_variant_builder_add(&children, "v", Layout(child, 0));
    }
  }
  return g_variant_new("(i@a{sv}av)", id, Properties(id), &children);
}

// Biểu tượng ở dạng ARGB, byte cao trước, vì ứng dụng có thể chạy mà chưa cài.
GVariant* Desktop::Icons() {
  GVariantBuilder b;
  g_variant_builder_init(&b, G_VARIANT_TYPE("a(iiay)"));
  g_autofree gchar* self = g_file_read_link("/proc/self/exe", nullptr);
  g_autofree gchar* folder = g_path_get_dirname(self ? self : ".");
  g_autofree gchar* path = g_build_filename(
      folder, "data", "flutter_assets", "assets", "mark.png", nullptr);
  for (int size : {24, 48}) {
    g_autoptr(GdkPixbuf) image =
        gdk_pixbuf_new_from_file_at_size(path, size, size, nullptr);
    if (!image || gdk_pixbuf_get_n_channels(image) != 4) continue;
    const int w = gdk_pixbuf_get_width(image), h = gdk_pixbuf_get_height(image);
    const int stride = gdk_pixbuf_get_rowstride(image);
    const guint8* from = gdk_pixbuf_read_pixels(image);
    std::vector<guint8> out;
    out.reserve(w * h * 4);
    for (int y = 0; y < h; y++) {
      for (const guint8* p = from + y * stride; p < from + y * stride + w * 4;
           p += 4) {
        out.insert(out.end(), {p[3], p[0], p[1], p[2]});
      }
    }
    g_variant_builder_add(
        &b, "(ii@ay)", w, h,
        g_variant_new_fixed_array(G_VARIANT_TYPE_BYTE, out.data(), out.size(),
                                  1));
  }
  return g_variant_builder_end(&b);
}

// Chụp màn hình.

void Desktop::Capture(FlMethodCall* call) {
  auto* shot = new Shot();
  shot->desktop = this;
  shot->call = FL_METHOD_CALL(g_object_ref(call));
  shot->visible = gtk_widget_get_visible(GTK_WIDGET(window_));
  gtk_widget_hide(GTK_WIDGET(window_));
  // Chờ hiệu ứng ẩn cửa sổ chạy xong.
  g_timeout_add(350, CaptureHidden, shot);
}

gboolean Desktop::CaptureHidden(gpointer data) {
  auto* shot = static_cast<Shot*>(data);
#ifdef GDK_WINDOWING_X11
  // Trong phiên Wayland thì màn hình gốc của X11 chỉ là một khoảng đen.
  if (GDK_IS_X11_DISPLAY(gdk_display_get_default()) &&
      !g_getenv("WAYLAND_DISPLAY")) {
    GdkWindow* root = gdk_get_default_root_window();
    g_autoptr(GdkPixbuf) image =
        gdk_pixbuf_get_from_window(root, 0, 0, gdk_window_get_width(root),
                                   gdk_window_get_height(root));
    FinishShot(shot, image, nullptr);
    return G_SOURCE_REMOVE;
  }
#endif
  CapturePortal(shot);
  return G_SOURCE_REMOVE;
}

// Wayland chỉ cho chụp qua cổng xdg-desktop-portal, lần đầu có hỏi người dùng.
void Desktop::CapturePortal(Shot* shot) {
  GDBusConnection* bus = shot->desktop->session_;
  if (!bus) return FinishShot(shot, nullptr, "no portal");
  static int serial = 0;
  g_autofree gchar* token = g_strdup_printf("htc%d", ++serial);
  g_autofree gchar* sender =
      g_strdelimit(g_strdup(g_dbus_connection_get_unique_name(bus) + 1), ".",
                   '_');
  g_autofree gchar* path = g_strdup_printf(
      "/org/freedesktop/portal/desktop/request/%s/%s", sender, token);
  // Nghe trước khi hỏi, vì câu trả lời có thể tới ngay.
  shot->signal = g_dbus_connection_signal_subscribe(
      bus, kPortal, "org.freedesktop.portal.Request", "Response", path,
      nullptr, G_DBUS_SIGNAL_FLAGS_NONE,
      [](GDBusConnection*, const gchar*, const gchar*, const gchar*,
         const gchar*, GVariant* answer, gpointer data) {
        auto* shot = static_cast<Shot*>(data);
        guint32 code = 2;
        g_autoptr(GVariant) details = nullptr;
        g_variant_get(answer, "(u@a{sv})", &code, &details);
        const gchar* uri = nullptr;
        if (code != 0 || !g_variant_lookup(details, "uri", "&s", &uri)) {
          return FinishShot(shot, nullptr, "refused");
        }
        g_autofree gchar* file = g_filename_from_uri(uri, nullptr, nullptr);
        g_autoptr(GdkPixbuf) image =
            file ? gdk_pixbuf_new_from_file(file, nullptr) : nullptr;
        // Ảnh có thể chứa khoá bí mật ở dạng mã QR: không để lại trên máy.
        if (file) g_unlink(file);
        FinishShot(shot, image, nullptr);
      },
      shot, nullptr);
  shot->timeout = g_timeout_add_seconds(
      120,
      [](gpointer data) -> gboolean {
        auto* shot = static_cast<Shot*>(data);
        shot->timeout = 0;
        FinishShot(shot, nullptr, "timeout");
        return G_SOURCE_REMOVE;
      },
      shot);
  GVariantBuilder options;
  g_variant_builder_init(&options, G_VARIANT_TYPE_VARDICT);
  g_variant_builder_add(&options, "{sv}", "handle_token",
                        g_variant_new_string(token));
  g_variant_builder_add(&options, "{sv}", "interactive",
                        g_variant_new_boolean(FALSE));
  g_dbus_connection_call(
      bus, kPortal, "/org/freedesktop/portal/desktop",
      "org.freedesktop.portal.Screenshot", "Screenshot",
      g_variant_new("(sa{sv})", "", &options), nullptr, G_DBUS_CALL_FLAGS_NONE,
      -1, shot->desktop->stopped_,
      [](GObject* source, GAsyncResult* result, gpointer data) {
        g_autoptr(GError) error = nullptr;
        g_autoptr(GVariant) ok = g_dbus_connection_call_finish(
            G_DBUS_CONNECTION(source), result, &error);
        // Được nhận thì chờ tín hiệu Response. Bị huỷ là ứng dụng đang thoát.
        if (ok || g_error_matches(error, G_IO_ERROR, G_IO_ERROR_CANCELLED)) {
          return;
        }
        FinishShot(static_cast<Shot*>(data), nullptr, "no portal");
      },
      shot);
}

void Desktop::FinishShot(Shot* shot, GdkPixbuf* image, const char* error) {
  Desktop* self = shot->desktop;
  if (shot->signal) {
    g_dbus_connection_signal_unsubscribe(self->session_, shot->signal);
  }
  if (shot->timeout) g_source_remove(shot->timeout);
  if (shot->visible) self->Show();
  gchar* bytes = nullptr;
  gsize size = 0;
  if (image) {
    gdk_pixbuf_save_to_buffer(image, &bytes, &size, "png", nullptr,
                              "compression", "1", nullptr);
  }
  if (error) {
    fl_method_call_respond_error(shot->call, "denied", error, nullptr, nullptr);
  } else {
    g_autoptr(FlValue) value = fl_value_new_uint8_list(
        reinterpret_cast<const uint8_t*>(bytes), bytes ? size : 0);
    fl_method_call_respond_success(shot->call, value, nullptr);
  }
  g_free(bytes);
  g_object_unref(shot->call);
  delete shot;
}

// Máy bị khoá hoặc ngủ.

void Desktop::WatchSystem() {
  session_ = g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, nullptr);
  if (session_) {
    // Mỗi môi trường làm việc một tên riêng, nhưng cùng một tín hiệu.
    for (const char* name :
         {"org.freedesktop.ScreenSaver", "org.gnome.ScreenSaver",
          "org.cinnamon.ScreenSaver", "org.mate.ScreenSaver",
          "org.xfce.ScreenSaver"}) {
      session_signals_.push_back(g_dbus_connection_signal_subscribe(
          session_, nullptr, name, "ActiveChanged", nullptr, nullptr,
          G_DBUS_SIGNAL_FLAGS_NONE,
          [](GDBusConnection*, const gchar*, const gchar*, const gchar*,
             const gchar*, GVariant* args, gpointer data) {
            gboolean on = FALSE;
            if (g_variant_is_of_type(args, G_VARIANT_TYPE("(b)"))) {
              g_variant_get(args, "(b)", &on);
            }
            if (on) static_cast<Desktop*>(data)->Send("away", "");
          },
          this, nullptr));
    }
  }
  g_bus_get(
      G_BUS_TYPE_SYSTEM, stopped_,
      [](GObject*, GAsyncResult* result, gpointer data) {
        g_autoptr(GError) error = nullptr;
        GDBusConnection* bus = g_bus_get_finish(result, &error);
        if (!bus) return;  // Không có, hoặc ứng dụng đang thoát.
        auto* self = static_cast<Desktop*>(data);
        self->system_ = bus;
        self->system_signals_.push_back(g_dbus_connection_signal_subscribe(
            bus, "org.freedesktop.login1", "org.freedesktop.login1.Manager",
            "PrepareForSleep", "/org/freedesktop/login1", nullptr,
            G_DBUS_SIGNAL_FLAGS_NONE,
            [](GDBusConnection*, const gchar*, const gchar*, const gchar*,
               const gchar*, GVariant* args, gpointer data) {
              gboolean sleeping = FALSE;
              g_variant_get(args, "(b)", &sleeping);
              if (sleeping) static_cast<Desktop*>(data)->Send("away", "");
            },
            self, nullptr));
      },
      this);
}

// Cỡ cửa sổ của lần dùng trước. Wayland không cho biết và không cho đặt vị trí.

void Desktop::LoadSize() {
  g_autoptr(GKeyFile) f = g_key_file_new();
  g_key_file_load_from_file(f, SizeFile().c_str(), G_KEY_FILE_NONE, nullptr);
  const int w = g_key_file_get_integer(f, "window", "width", nullptr);
  const int h = g_key_file_get_integer(f, "window", "height", nullptr);
  const bool known = w >= 320 && h >= 320;
  gtk_window_set_default_size(window_, known ? w : 1100, known ? h : 760);
  if (g_key_file_get_boolean(f, "window", "maximized", nullptr)) {
    gtk_window_maximize(window_);
  }
}

void Desktop::SaveSize() {
  if (!gtk_widget_get_visible(GTK_WIDGET(window_))) return;
  const std::string path = SizeFile();
  g_autofree gchar* folder = g_path_get_dirname(path.c_str());
  g_mkdir_with_parents(folder, 0700);
  g_autoptr(GKeyFile) f = g_key_file_new();
  g_key_file_load_from_file(f, path.c_str(), G_KEY_FILE_NONE, nullptr);
  const bool maximized = gtk_window_is_maximized(window_);
  g_key_file_set_boolean(f, "window", "maximized", maximized);
  if (!maximized) {
    int w, h;
    gtk_window_get_size(window_, &w, &h);
    g_key_file_set_integer(f, "window", "width", w);
    g_key_file_set_integer(f, "window", "height", h);
  }
  g_key_file_save_to_file(f, path.c_str(), nullptr);
}
