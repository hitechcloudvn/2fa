import '../messages.dart';
import 'importer.dart';
import 'json_formats.dart';

/// Tệp xuất của các trình quản lý mật khẩu. Chỉ lấy mã 2FA, tên, tài khoản và thư mục; mật khẩu không được giữ lại.
/// Một mục có nhiều mã thì mỗi mã thành một tài khoản.

String _s(Object? v) => v?.toString().trim() ?? '';
List _list(Object? v) => v is List ? v : const [];

void _addAll(ImportCollector c, Iterable<Object?> codes, {required Object? title, required Object? user, bool pinned = false, Object? tag}) {
  for (final code in {for (final x in codes) if (_s(x).isNotEmpty) _s(x)}) {
    c.add(_s(title), () => accountFromTotpField(code, issuer: _s(title), name: _s(user)).copyWith(pinned: pinned, tags: [if (_s(tag).isNotEmpty) _s(tag)]));
  }
}

/// `export.data` trong tệp `.1pux`: https://support.1password.com/1pux-format/.
ImportResult import1Password(Map j) {
  final c = ImportCollector();
  for (final account in _list(j['accounts'])) {
    final vaults = _list((account as Map)['vaults']);
    for (final v in vaults) {
      v as Map;
      // Chỉ một két thì tên két không nói thêm được gì.
      final tag = vaults.length > 1 ? _s((v['attrs'] as Map?)?['name']) : '';
      for (final item in _list(v['items'])) {
        // Bản đời đầu bọc thêm một lớp "item".
        final i = (item as Map)['item'] as Map? ?? item;
        if (i['trashed'] == true || i['state'] == 'archived') continue;
        final details = i['details'] as Map? ?? const {};
        _addAll(
            c,
            [
              for (final s in _list(details['sections']))
                for (final f in _list((s as Map)['fields']))
                  if ((f as Map)['value'] case {'totp': final Object code}) code,
            ],
            title: (i['overview'] as Map?)?['title'],
            user: [for (final f in _list(details['loginFields'])) if ((f as Map)['designation'] == 'username') f['value']].firstOrNull,
            pinned: (i['favIndex'] as num? ?? 0) > 0,
            tag: tag);
      }
    }
  }
  return c.finish('1Password');
}

ImportResult importProtonPass(Map j) {
  if (j['encrypted'] == true) {
    throw FormatException(tr('Hãy xuất lại từ Proton Pass và không mã hoá', 'Export again from Proton Pass without encryption'));
  }
  final c = ImportCollector(), vaults = (j['vaults'] as Map).values;
  for (final v in vaults) {
    v as Map;
    for (final item in _list(v['items'])) {
      item as Map;
      if (item['state'] == 2) continue; // Đang trong thùng rác.
      final data = item['data'] as Map, content = data['content'] as Map? ?? const {};
      _addAll(
          c,
          [
            content['totpUri'],
            for (final f in _list(data['extraFields'])) if ((f as Map)['type'] == 'totp') (f['data'] as Map?)?['totpUri'],
          ],
          title: (data['metadata'] as Map?)?['name'],
          user: _s(content['itemUsername']).isNotEmpty ? content['itemUsername'] : content['itemEmail'],
          pinned: item['pinned'] == true,
          tag: vaults.length > 1 ? v['name'] : null);
    }
  }
  return c.finish('Proton Pass');
}

ImportResult importEnpass(Map j) {
  final c = ImportCollector();
  final folders = {for (final f in _list(j['folders'])) (f as Map)['uuid']: f['title']};
  for (final i in _list(j['items'])) {
    i as Map;
    if (i['trashed'] == 1 || i['archived'] == 1) continue;
    final fields = [for (final f in _list(i['fields'])) if ((f as Map)['deleted'] != 1) f];
    Iterable<Object?> of(String type) => [for (final f in fields) if (f['type'] == type && _s(f['value']).isNotEmpty) f['value']];
    _addAll(c, of('totp'),
        title: i['title'],
        user: of('username').firstOrNull ?? of('email').firstOrNull,
        pinned: i['favorite'] == 1,
        tag: [for (final f in _list(i['folders'])) ?folders[f]].firstOrNull);
  }
  return c.finish('Enpass');
}

/// https://docs.keeper.io/en/user-guides/import-records-1/import-json
ImportResult importKeeper(Map j) {
  final c = ImportCollector();
  for (final r in _list(j['records'])) {
    r as Map;
    final custom = r['custom_fields'] as Map? ?? const {};
    _addAll(
        c,
        [
          for (final e in custom.entries)
            if ('${e.key}'.startsWith(r'$oneTimeCode') || '${e.key}'.startsWith('TFC:')) ...e.value is List ? e.value as List : [e.value],
        ],
        title: r['title'],
        user: r['login'],
        // "Công việc\\Máy chủ": lấy thư mục trong cùng.
        tag: [for (final f in _list(r['folders'])) _s((f as Map)['folder'] ?? f['shared_folder']).split(r'\').last].firstOrNull);
  }
  return c.finish('Keeper');
}
