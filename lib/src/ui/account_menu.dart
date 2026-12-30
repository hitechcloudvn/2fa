import 'dart:async';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../data/activity.dart';
import 'common.dart';
import 'code_page.dart';
import 'devices_page.dart';
import 'edit_page.dart';
import 'lend_page.dart';
import 'recovery_page.dart';
import 'service_icon.dart';

/// Các thao tác trên một tài khoản.
Future<void> showAccountMenu(BuildContext context, Account a, {VoidCallback? onSelect}) {
  final l = context.l10n, v = context.services.vault;
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 520),
    builder: (sheet) {
      Widget item(IconData icon, String text, VoidCallback go, {Color? color}) => ListTile(
            leading: Icon(icon, color: color),
            title: Text(text, style: TextStyle(color: color)),
            onTap: () {
              Navigator.pop(sheet);
              go();
            },
          );
      return SafeArea(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(
              leading: ServiceIcon(issuer: a.title, icon: a.icon),
              title: Text(a.title.isEmpty ? l.unnamed : a.title, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: a.name.isEmpty ? null : Text(a.name),
            ),
            if (a.note.isNotEmpty)
              Padding(
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
                  child: Align(alignment: Alignment.centerLeft, child: SelectableText(a.note))),
            const Divider(height: 1),
            item(Icons.open_in_full, l.enlarge, () => context.push(CodePage(id: a.id))),
            item(Icons.vpn_key_outlined,
                a.recovery.isEmpty
                    ? l.recovery
                    : '${l.recovery} · ${l.recoveryLeft(a.recovery.where((r) => !r.used).length, a.recovery.length)}', () async {
              if (await reauthenticate(context) && context.mounted) await context.push<void>(RecoveryPage(id: a.id));
            }),
            item(a.pinned ? Icons.push_pin : Icons.push_pin_outlined, a.pinned ? l.unpin : l.pin,
                () => unawaited(v.edit([a], (x) => x.copyWith(pinned: !a.pinned)))),
            item(Icons.edit_outlined, l.edit, () => context.push(EditPage(account: a))),
            item(Icons.qr_code_2, l.showQr, () async {
              if (!await reauthenticate(context)) return;
              await v.record(Event.qrShown, a.title);
              if (context.mounted) await showAccountQr(context, a);
            }),
            item(a.hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined, a.hidden ? l.unhide : l.hide, () async {
              await v.edit([a], (x) => x.copyWith(hidden: !a.hidden));
              if (context.mounted) context.toast(a.hidden ? l.unhidden(a.title) : l.hiddenDone(a.title));
            }),
            item(Icons.send_to_mobile_outlined, l.sendToDevice, () => unawaited(inviteDevice(context, only: [a]))),
            if (a.isTimeBased)
              item(Icons.schedule_send_outlined, l.lend, () async {
                if (await reauthenticate(context) && context.mounted) await context.push<void>(LendPage(account: a));
              }),
            if (onSelect != null) item(Icons.checklist, l.select, onSelect),
            item(Icons.delete_outline, l.moveToTrash, () => unawaited(trashWithUndo(context, [a])), color: context.colors.error),
            const SizedBox(height: 8),
          ]),
        ),
      );
    },
  );
}

/// Trả về true nếu người dùng đồng ý.
Future<bool> trashWithUndo(BuildContext context, List<Account> items) async {
  final l = context.l10n, v = context.services.vault, one = items.length == 1 ? items.first.title : null;
  final ok = await confirm(context,
      title: one != null ? l.trashTitle(one) : l.trashManyTitle(items.length), body: l.trashBody, action: l.moveToTrash, danger: true);
  if (!ok) return false;
  await v.moveToTrash(items);
  if (!context.mounted) return true;
  context.toast(one != null ? l.movedToTrash(one) : l.movedManyToTrash(items.length),
      action: SnackBarAction(label: l.undo, onPressed: () => unawaited(v.restoreFromTrash(items))));
  return true;
}

Future<void> showAccountQr(BuildContext context, Account a) => showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        title: Text(a.title),
        content: SizedBox(
          width: 280,
          child: Column(mainAxisSize: MainAxisSize.min, spacing: 14, children: [
            QrBox(toOtpAuth(a), size: 260),
            Text(c.l10n.qrWarning, textAlign: TextAlign.center, style: c.texts.bodySmall),
          ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: Text(c.l10n.close))],
      ),
    );

/// Mã QR trên nền trắng, để quét được cả khi giao diện tối.
class QrBox extends StatelessWidget {
  const QrBox(this.data, {super.key, required this.size});
  final String data;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
        child: QrImageView(data: data, padding: EdgeInsets.zero, errorCorrectionLevel: QrErrorCorrectLevel.L),
      );
}
