import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

enum SortMode { manual, name, recent, mostUsed }

/// Tuỳ chọn hiển thị, không bí mật nên lưu dạng JSON thường.
class Settings extends ChangeNotifier {
  Settings(this._file);
  final File _file;
  Map<String, Object?> _m = {};
  Future<void> _writing = Future.value();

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
    final text = jsonEncode(_m);
    _writing = _writing
        .then((_) => _file.writeAsString(text, flush: true))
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

  int get lastBackup => _get('lastBackup', 0);
  set lastBackup(int v) => _set('lastBackup', v);

  /// Thư mục sao lưu tự chọn trên máy tính. Null là thư mục riêng của ứng dụng.
  String? get backupFolder => _get<String?>('backupFolder', null);
  set backupFolder(String? v) => _set('backupFolder', v);

  bool get hideBackupHint => _get('hideBackupHint', false);
  set hideBackupHint(bool v) => _set('hideBackupHint', v);
}
