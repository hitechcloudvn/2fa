import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

enum SortMode { manual, name, recent, mostUsed }

/// Cách chia danh sách thành từng nhóm.
enum ListGroup { none, tag, service }

/// Màu nhấn của giao diện. [custom] lấy từ [Settings.customAccent].
enum Accent { ocean, jade, violet, rose, graphite, indigo, lagoon, forest, amber, brick, plum, custom }

/// Kiểu hiện mỗi tài khoản trong danh sách.
enum CardLayout { normal, compact, grid }

/// Chạm vào một tài khoản thì làm gì.
enum TapAction { copy, view, doubleTap }

enum SwipeAction { none, copyNext, pin, edit, trash }

/// Cách hiện thời gian còn lại của mã.
enum TimerStyle { ring, bar, number }

/// Tuỳ chọn hiển thị, không bí mật nên lưu dạng JSON thường.
class Settings extends ChangeNotifier {
  Settings(this._file);
  final File _file;
  Map<String, Object?> _m = {};
  Future<void> _writing = Future.value();
  bool _queued = false;

  /// Xong khi mọi thay đổi tới lúc này đã nằm trên đĩa.
  Future<void> get saved => _writing;

  static Future<Settings> load(Directory dir) async {
    final s = Settings(File(p.join(dir.path, 'settings.json')));
    try {
      s._m = (jsonDecode(await s._file.readAsString()) as Map).cast();
    } on Object {
      s._m = {}; // Chưa có hoặc hỏng thì dùng mặc định.
    }
    return s;
  }

  void _set(String key, Object? value) {
    if (_m[key] == value) return;
    _m[key] = value;
    notifyListeners();
    // Lần ghi đang chờ sẽ mang cả thay đổi này. Mỗi thay đổi một lần ghi thì đĩa chậm bị dồn hàng, số lần nhập sai tới muộn.
    if (_queued) return;
    _queued = true;
    _writing = _writing
        .then((_) async {
          _queued = false;
          // Ghi ra tệp tạm rồi mới thay: mất điện giữa chừng mà hỏng tệp là mất hết tuỳ chọn, kể cả số lần nhập sai.
          final tmp = await File('${_file.path}.tmp').writeAsString(jsonEncode(_m), flush: true);
          await tmp.rename(_file.path);
        })
        .then((_) {}, onError: (Object e) => debugPrint('Không lưu được tuỳ chọn: $e'));
  }

  T _get<T>(String key, T fallback) => _m[key] is T ? _m[key] as T : fallback;

  ThemeMode get theme => ThemeMode.values.asNameMap()[_m['theme']] ?? ThemeMode.system;
  set theme(ThemeMode v) => _set('theme', v.name);

  /// Null là theo hệ điều hành.
  String? get language => _get<String?>('language', null);
  set language(String? v) => _set('language', v);

  SortMode get sort => SortMode.values.asNameMap()[_m['sort']] ?? SortMode.manual;
  set sort(SortMode v) => _set('sort', v.name);

  Accent get accent => Accent.values.asNameMap()[_m['accent']] ?? Accent.ocean;
  set accent(Accent v) => _set('accent', v.name);

  /// Nền đen tuyền khi dùng giao diện tối.
  bool get pureBlack => _get('pureBlack', false);
  set pureBlack(bool v) => _set('pureBlack', v);

  /// Màu người dùng tự chọn, dạng ARGB. Độ sáng được chỉnh lại khi dùng, xem `accentPair`.
  int get customAccent => _get('customAccent', 0xFF0560E8);
  set customAccent(int v) => _set('customAccent', v);

  /// Chữ và viền đậm hơn. Hệ điều hành đang bật tương phản cao thì ứng dụng tự theo.
  bool get highContrast => _get('highContrast', false);
  set highContrast(bool v) => _set('highContrast', v);

  /// Bản trước 1.6 chỉ có `compact`.
  CardLayout get layout =>
      CardLayout.values.asNameMap()[_m['layout']] ?? (_get('compact', false) ? CardLayout.compact : CardLayout.normal);
  set layout(CardLayout v) => _set('layout', v.name);

  /// Thẻ một hàng, xem được nhiều mã hơn.
  bool get compact => layout == CardLayout.compact;
  set compact(bool v) => layout = v ? CardLayout.compact : CardLayout.normal;

  TapAction get tap => TapAction.values.asNameMap()[_m['tap']] ?? TapAction.copy;
  set tap(TapAction v) => _set('tap', v.name);

  SwipeAction get swipeRight => SwipeAction.values.asNameMap()[_m['swipeRight']] ?? SwipeAction.copyNext;
  set swipeRight(SwipeAction v) => _set('swipeRight', v.name);

  SwipeAction get swipeLeft => SwipeAction.values.asNameMap()[_m['swipeLeft']] ?? SwipeAction.edit;
  set swipeLeft(SwipeAction v) => _set('swipeLeft', v.name);

  /// Mã còn dưới chừng này giây thì chép luôn mã kế tiếp, vì dán xong là hết hạn. 0 là không bao giờ.
  int get nextEarly => _get('nextEarly', 2);
  set nextEarly(int v) => _set('nextEarly', v);

  bool get haptic => _get('haptic', true);
  set haptic(bool v) => _set('haptic', v);

  TimerStyle get timerStyle => TimerStyle.values.asNameMap()[_m['timerStyle']] ?? TimerStyle.ring;
  set timerStyle(TimerStyle v) => _set('timerStyle', v.name);

  /// Vạch màu của dịch vụ ở mép thẻ.
  bool get brandColor => _get('brandColor', false);
  set brandColor(bool v) => _set('brandColor', v);

  /// Che cả mã lẫn tên. Lưu lại để mở ứng dụng lần sau vẫn đang che.
  bool get privacy => _get('privacy', false);
  set privacy(bool v) => _set('privacy', v);

  /// Khung chi tiết bên phải trên cửa sổ rộng.
  bool get detailPane => _get('detailPane', true);
  set detailPane(bool v) => _set('detailPane', v);

  ListGroup get listGroup => ListGroup.values.asNameMap()[_m['listGroup']] ?? ListGroup.none;
  set listGroup(ListGroup v) => _set('listGroup', v.name);

  /// Cỡ mã trong danh sách, tính theo phần trăm cỡ thường.
  int get codeSize => _get('codeSize', 100);
  set codeSize(int v) => _set('codeSize', v);

  /// Đã có trình duyệt kết nối: mở cổng cho tiện ích ngay khi ứng dụng chạy.
  bool get browserLink => _get('browserLink', false);
  set browserLink(bool v) => _set('browserLink', v);

  /// Hỏi trong ứng dụng trước mỗi lần đưa mã cho trình duyệt.
  bool get browserAsk => _get('browserAsk', false);
  set browserAsk(bool v) => _set('browserAsk', v);

  /// Đóng cửa sổ thì chạy tiếp ở khay hệ thống.
  bool get tray => _get('tray', false);
  set tray(bool v) => _set('tray', v);

  /// Đưa tên tài khoản hay dùng ra màn hình chính và biểu tượng của điện thoại.
  bool get quickNames => _get('quickNames', false);
  set quickNames(bool v) => _set('quickNames', v);

  /// Khoá ứng dụng ngay khi máy tính bị khoá hoặc ngủ.
  bool get lockWithSystem => _get('lockWithSystem', true);
  set lockWithSystem(bool v) => _set('lockWithSystem', v);

  /// Số chữ số mỗi nhóm khi hiện mã. 0 là không chia.
  int get grouping => _get('grouping', 3);
  set grouping(int v) => _set('grouping', v);

  /// Thu nhỏ ứng dụng ngay sau khi chép mã. Android, và máy tính đang chạy ở khay.
  bool get minimizeOnCopy => _get('minimizeOnCopy', false);
  set minimizeOnCopy(bool v) => _set('minimizeOnCopy', v);

  bool get hideCodes => _get('hideCodes', false);
  set hideCodes(bool v) => _set('hideCodes', v);

  bool get showNext => _get('showNext', true);
  set showNext(bool v) => _set('showNext', v);

  bool get blockScreenshots => _get('blockScreenshots', true);
  set blockScreenshots(bool v) => _set('blockScreenshots', v);

  /// Giây trước khi xoá mã khỏi bộ nhớ tạm, 0 là không xoá.
  int get clearClipboard => _get('clearClipboard', 30);
  set clearClipboard(int v) => _set('clearClipboard', v);

  /// Giây rời ứng dụng trước khi tự khoá.
  int get lockAfter => _get('lockAfter', 60);
  set lockAfter(int v) => _set('lockAfter', v);

  /// Mili giây cộng thêm khi đồng hồ máy chạy sai.
  int get clockOffset => _get('clockOffset', 0);
  set clockOffset(int v) => _set('clockOffset', v);

  /// Lần cuối xuất tệp sao lưu ra ngoài.
  int get lastExport => _get('lastExport', 0);
  set lastExport(int v) => _set('lastExport', v);

  int get lastBackup => _get('lastBackup', 0);
  set lastBackup(int v) => _set('lastBackup', v);

  /// Thư mục sao lưu tự chọn trên máy tính. Null là thư mục riêng của ứng dụng.
  String? get backupFolder => _get<String?>('backupFolder', null);
  set backupFolder(String? v) => _set('backupFolder', v);

  /// Thư mục thứ hai, nhận cùng một bản. Null là không dùng.
  String? get backupFolder2 => _get<String?>('backupFolder2', null);
  set backupFolder2(String? v) => _set('backupFolder2', v);

  int get lastBackup2 => _get('lastBackup2', 0);
  set lastBackup2(int v) => _set('lastBackup2', v);

  /// Số bản sao lưu tự động được giữ.
  int get backupKeep => _get('backupKeep', 10);
  set backupKeep(int v) => _set('backupKeep', v);

  /// Số ngày giữa hai lần tự sao lưu. 0 là mỗi khi có thay đổi.
  int get backupDays => _get('backupDays', 0);
  set backupDays(int v) => _set('backupDays', v);

  /// Số ngày trước khi nhắc xuất lại bản sao ra nơi khác. 0 là không nhắc.
  int get copyRemind => _get('copyRemind', 90);
  set copyRemind(int v) => _set('copyRemind', v);

  /// Số ngày giữa hai lần hỏi còn nhớ mật khẩu sao lưu không. 0 là không hỏi.
  int get passwordRemind => _get('passwordRemind', 90);
  set passwordRemind(int v) => _set('passwordRemind', v);

  /// Lần cuối người dùng gõ đúng mật khẩu sao lưu.
  int get passwordKnown => _get('passwordKnown', 0);
  set passwordKnown(int v) => _set('passwordKnown', v);

  /// Mốc để đếm ngày nhắc khi chưa từng xuất tệp, và mốc hoãn khi bấm Để sau.
  int get remindFrom => _get('remindFrom', 0);
  set remindFrom(int v) => _set('remindFrom', v);
  int get remindSnooze => _get('remindSnooze', 0);
  set remindSnooze(int v) => _set('remindSnooze', v);

  /// Số lần nhập sai mật khẩu liên tiếp. Lưu lại để tắt mở ứng dụng không xoá được.
  int get failures => _get('failures', 0);

  /// Còn phải chờ bao lâu mới được thử mật khẩu tiếp.
  Duration get retryIn {
    final left = _get('retryAt', 0) - DateTime.now().millisecondsSinceEpoch;
    // Đồng hồ bị chỉnh lùi thì không bắt chờ lâu hơn mức cao nhất.
    return Duration(milliseconds: left.clamp(0, _waits.last * 1000));
  }

  static const _waits = [30, 60, 120, 300, 900];

  void passwordFailed() {
    final n = failures + 1;
    _set('failures', n);
    if (n >= 5) {
      final wait = _waits[(n - 5).clamp(0, _waits.length - 1)];
      _set('retryAt', DateTime.now().millisecondsSinceEpoch + wait * 1000);
    }
  }

  void passwordAccepted() {
    _set('failures', 0);
    _set('retryAt', 0);
  }

  /// Xoá kho khi nhập sai mật khẩu quá [wipeLimit] lần liên tiếp.
  bool get wipeAfterFailures => _get('wipeAfterFailures', false);
  set wipeAfterFailures(bool v) => _set('wipeAfterFailures', v);
  static const wipeLimit = 10;

  /// Máy chủ chuyển tiếp người dùng tự điền. Null là dùng máy chủ của bản dựng, nếu có.
  String? get relayUrl => _get<String?>('relayUrl', null);
  set relayUrl(String? v) => _set('relayUrl', v);

  /// Tên máy này khi ghép với máy khác. Null là tên hệ điều hành đặt.
  String? get deviceName => _get<String?>('deviceName', null);
  set deviceName(String? v) => _set('deviceName', v);

  bool get hideBackupHint => _get('hideBackupHint', false);
  set hideBackupHint(bool v) => _set('hideBackupHint', v);
}
