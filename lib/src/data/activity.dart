import 'vault.dart';

/// Việc liên quan tới bảo mật, ghi lại để người dùng soát xem có ai khác đã dùng máy.
enum Event { failedUnlock, lockChanged, exported, exportedPlain, qrShown, imported, restored, deleted, syncOn, syncOff, backupPassword, paired, sharesMade, browser, lent }

/// Nhật ký nằm trong kho mã hoá, chỉ ở máy này, không đồng bộ.
extension Activity on Vault {
  static const _key = 'activity', _max = 200;

  /// Mới nhất trước. [detail] là số lượng hoặc tên, tuỳ loại.
  List<(DateTime, Event, String)> get activity => [
        for (final e in (localValue(_key) as List? ?? const []).reversed)
          if (e case {'t': final int t, 'e': final String name} when Event.values.asNameMap()[name] != null)
            (DateTime.fromMillisecondsSinceEpoch(t), Event.values.byName(name), e['d'] as String? ?? ''),
      ];

  Future<void> record(Event event, [Object? detail]) async {
    if (status != VaultStatus.unlocked) return;
    final list = [
      ...localValue(_key) as List? ?? const [],
      {'t': DateTime.now().millisecondsSinceEpoch, 'e': event.name, 'd': ?detail?.toString()},
    ];
    await setLocal(_key, list.length > _max ? list.sublist(list.length - _max) : list);
  }
}
