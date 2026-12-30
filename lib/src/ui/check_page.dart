import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';

import 'common.dart';
import 'service_icon.dart';

/// Gõ một mã lấy từ máy khác để biết nó thuộc tài khoản nào và đồng hồ hai máy có lệch không.
class CheckPage extends StatefulWidget {
  const CheckPage({super.key});

  @override
  State<CheckPage> createState() => _CheckPageState();
}

class _CheckPageState extends State<CheckPage> {
  final _code = TextEditingController();

  /// Null là chưa gõ đủ để tìm.
  List<CodeMatch>? _found;

  @override
  void initState() {
    super.initState();
    _code.addListener(_search);
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _search() {
    final s = context.services, text = _code.text.replaceAll(RegExp(r'\s'), '');
    setState(
      () => _found = text.length < 5
          ? null
          // Tài khoản ẩn không được lộ ra ở đây.
          : findCode(
              [
                for (final a in s.vault.accounts)
                  if (!a.hidden) a,
              ],
              text,
              clockOf(s.settings)(),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, c = context.colors, found = _found;
    String about(CodeMatch m) => m.onTime
        ? l.checkOk
        : m.shift.isNegative
        ? l.checkPast(formatWait(m.shift.abs()))
        : l.checkFuture(formatWait(m.shift));
    return Scaffold(
      appBar: AppBar(title: Text(l.checkCode)),
      body: PageBody(
        children: [
          Text(l.checkHelp, style: TextStyle(color: c.onSurfaceVariant, height: 1.5)),
          const SizedBox(height: 18),
          TextField(
            controller: _code,
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            textAlign: TextAlign.center,
            style: context.texts.headlineSmall?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 4),
            decoration: InputDecoration(labelText: l.checkLabel),
          ),
          const SizedBox(height: 22),
          if (found != null && found.isEmpty)
            Text(
              l.checkNone,
              textAlign: TextAlign.center,
              style: TextStyle(color: c.onSurfaceVariant),
            ),
          if (found != null && found.isNotEmpty)
            Section(
              children: [
                for (final m in found)
                  ListTile(
                    leading: ServiceIcon(issuer: m.account.title, icon: m.account.icon, size: 40),
                    title: Text(m.account.issuer.isEmpty || m.account.name.isEmpty ? m.account.title : '${m.account.issuer} (${m.account.name})'),
                    subtitle: Text(about(m)),
                    trailing: Icon(m.onTime ? Icons.check_circle : Icons.schedule, color: m.onTime ? c.primary : c.error),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
