import 'package:authcore/authcore.dart';

import '../platform/bridge.dart';
import 'settings.dart';
import 'vault.dart';

/// Tài khoản lấy mã được mà không phải mở cửa sổ: bảng chọn ở khay của máy tính, tiện ích màn hình chính
/// và lối tắt trên biểu tượng của điện thoại. Chỉ tên được đưa ra ngoài, mã luôn do ứng dụng tính.
class QuickAccess {
  QuickAccess(this._vault, this._settings, {this.send = Bridge.setQuick, bool? tray, bool? home})
      : _tray = tray ?? hasTray,
        _home = home ?? hasHomeShortcuts {
    _vault.addListener(_update);
    _settings.addListener(_update);
  }
  final Vault _vault;
  final Settings _settings;
  final Future<void> Function(List<({String id, String title})> items) send;
  final bool _tray, _home;
  String? _sent;

  void dispose() {
    _vault.removeListener(_update);
    _settings.removeListener(_update);
  }

  /// Tài khoản ghim trước, rồi tới tài khoản hay dùng. Tài khoản ẩn thì không bao giờ có mặt.
  static List<Account> choose(List<Account> all, {int limit = 8}) {
    final open = [for (final a in all) if (!a.hidden) a];
    final pinned = [for (final a in open) if (a.pinned) a]..sort((a, b) => a.order.compareTo(b.order));
    final used = [for (final a in open) if (!a.pinned) a]
      ..sort((a, b) => a.usageCount != b.usageCount ? b.usageCount.compareTo(a.usageCount) : a.order.compareTo(b.order));
    return [...pinned, ...used].take(limit).toList();
  }

  static String label(Account a) => a.issuer.isEmpty || a.name.isEmpty ? a.title : '${a.issuer} (${a.name})';

  void _update() {
    final bool on;
    if (_tray) {
      // Đang khoá thì khay không được cho biết bạn có tài khoản nào.
      on = _settings.tray && _vault.status == VaultStatus.unlocked;
    } else if (_home) {
      // Đang khoá thì chưa biết có gì thay đổi, giữ nguyên những tên đã đưa ra.
      if (_settings.quickNames && const {VaultStatus.locked, VaultStatus.loading, VaultStatus.failed}.contains(_vault.status)) return;
      on = _settings.quickNames && _vault.status == VaultStatus.unlocked;
    } else {
      return;
    }
    final items = [if (on) for (final a in choose(_vault.accounts)) (id: a.id, title: label(a))];
    if ('$items' == _sent) return;
    _sent = '$items';
    send(items).ignore();
  }
}
