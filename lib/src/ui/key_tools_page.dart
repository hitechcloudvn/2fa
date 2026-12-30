import 'dart:async';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../platform/bridge.dart';
import '../platform/qr_image.dart';
import 'account_menu.dart';
import 'add_flow.dart';
import 'code_test.dart';
import 'common.dart';
import 'service_icon.dart';

/// Xem bên trong một mã QR hoặc địa chỉ otpauth mà không thêm vào kho, và tạo khoá mới cho dịch vụ tự dựng.
class KeyToolsPage extends StatefulWidget {
  const KeyToolsPage({super.key});

  @override
  State<KeyToolsPage> createState() => _KeyToolsPageState();
}

class _KeyToolsPageState extends State<KeyToolsPage> {
  bool _making = false;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l.ctKeyTools)),
      body: PageBody(children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (v, icon, text) in [(false, Icons.manage_search, l.ctReadTab), (true, Icons.add_moderator_outlined, l.ctMakeTab)])
            ChoiceChip(
                avatar: Icon(icon, size: 18), label: Text(text), selected: _making == v, showCheckmark: false, onSelected: (_) => setState(() => _making = v)),
        ]),
        const SizedBox(height: 16),
        // Giữ cả hai phần sống, để đổi qua lại không mất khoá vừa tạo.
        Offstage(offstage: _making, child: TickerMode(enabled: !_making, child: const _Reader())),
        Offstage(offstage: !_making, child: TickerMode(enabled: _making, child: const _Maker())),
      ]),
    );
  }
}

/// Khoá viết thành từng nhóm bốn ký tự cho dễ đọc.
String _grouped(String key) => key.replaceAllMapped(RegExp('.{4}(?=.)'), (m) => '${m[0]} ');

String _keyOf(Account a) => a.type == OtpType.motp ? hexEncode(a.secret) : base32Encode(a.secret);

class _Reader extends StatefulWidget {
  const _Reader();

  @override
  State<_Reader> createState() => _ReaderState();
}

class _ReaderState extends State<_Reader> {
  final _text = TextEditingController();

  /// Khoá đang hiện chữ, theo thứ tự trong danh sách.
  final _shown = <int>{};

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(_shown.clear));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    final text = await scanText(context, (_) => true);
    if (text != null && mounted) _text.text = text;
  }

  Future<void> _image() async {
    final s = context.services, bytes = await s.vault.withoutAutoLock(() => s.device.pickFile(image: true));
    if (bytes == null) return;
    final text = await decodeQrImage(bytes);
    if (!mounted) return;
    text == null ? context.toast(context.l10n.noQrInImage) : _text.text = text;
  }

  Future<void> _paste() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim() ?? '';
    if (!mounted) return;
    text.isEmpty ? context.toast(context.l10n.clipboardEmpty) : _text.text = text;
  }

  /// Các tài khoản đọc được, và phần của loạt mã Google Authenticator nếu có.
  (List<Account>, MigrationBatch?) _read(String text) {
    try {
      if (isMigrationUri(text)) {
        final b = parseMigration(text);
        return (b.accounts, b);
      }
      return (importUriList(text).accounts, null);
    } on FormatException {
      return (const [], null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, c = context.colors, text = _text.text.trim();
    final (list, batch) = _read(text);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(l.ctReadHelp, style: TextStyle(color: c.onSurfaceVariant, height: 1.5)),
      const SizedBox(height: 14),
      TextField(
          controller: _text,
          minLines: 2,
          maxLines: 5,
          autocorrect: false,
          enableSuggestions: false,
          keyboardType: TextInputType.multiline,
          decoration: InputDecoration(
              labelText: l.ctReadLabel,
              hintText: 'otpauth://totp/…',
              suffixIcon: text.isEmpty ? null : IconButton(tooltip: l.clear, icon: const Icon(Icons.close), onPressed: _text.clear))),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (canScanCamera) ActionChip(avatar: const Icon(Icons.qr_code_scanner, size: 18), label: Text(l.scanQrShort), onPressed: () => unawaited(_scan())),
        ActionChip(avatar: const Icon(Icons.image_outlined, size: 18), label: Text(l.qrImageShort), onPressed: () => unawaited(_image())),
        ActionChip(avatar: const Icon(Icons.content_paste, size: 18), label: Text(l.ctPaste), onPressed: () => unawaited(_paste())),
      ]),
      const SizedBox(height: 18),
      if (batch != null)
        Padding(
            padding: const EdgeInsets.fromLTRB(6, 0, 6, 12),
            child: Text([
              l.ctReadBatch(batch.index + 1, batch.size),
              if (batch.skipped > 0) l.skippedTitle(batch.skipped),
            ].join('\n'))),
      if (text.isNotEmpty && list.isEmpty)
        Section(title: l.notOtpQr, children: [
          Padding(
              padding: const EdgeInsets.all(18), child: Align(alignment: Alignment.centerLeft, child: SelectableText(text.length > 2000 ? text.substring(0, 2000) : text))),
        ]),
      // Tệp dán vào có thể dài hàng trăm dòng: chỉ mở chi tiết những mục đầu.
      for (final (i, a) in list.take(30).indexed) _card(context, i, a, list.length == 1),
      if (list.isNotEmpty)
        FilledButton.icon(onPressed: () => unawaited(addAccounts(context, list, review: true)), icon: const Icon(Icons.add), label: Text(l.addCount(list.length))),
    ]);
  }

  Widget _card(BuildContext context, int i, Account a, bool open) {
    final l = context.l10n, c = context.colors, v = context.services.vault, shown = _shown.contains(i);
    final notes = [
      if (a.secret.length < 10) l.ctReadWeak,
      if (v.accounts.any((x) => !x.hidden && x.sameSecretAs(a))) l.duplicate,
      if (!canMigrateToGoogle(a) || a.algorithm != OtpAlgorithm.sha1 || a.digits != 6) l.ctReadSpecial,
    ];
    return Section(children: [
      ExpansionTile(
        initiallyExpanded: open,
        shape: const Border(),
        leading: ServiceIcon(issuer: a.title, size: 40),
        title: Text(a.title.isEmpty ? l.unnamed : a.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: a.issuer.isEmpty || a.name.isEmpty ? null : Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        children: [
          ListTile(title: Text(l.codeType), subtitle: Text(describeCode(l, a))),
          ListTile(
            title: Text('${l.secret} · ${a.secret.length * 8} bit'),
            subtitle: Text(shown ? _grouped(_keyOf(a)) : '••••••••'),
            trailing: IconButton(
                tooltip: shown ? l.hidePassword : l.showPassword,
                icon: Icon(shown ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                onPressed: () => setState(() => shown ? _shown.remove(i) : _shown.add(i))),
          ),
          for (final n in notes) ListTile(dense: true, leading: Icon(Icons.info_outline, color: c.tertiary), title: Text(n)),
          Padding(padding: const EdgeInsets.fromLTRB(14, 8, 14, 0), child: CodeTest(account: a)),
        ],
      ),
    ]);
  }
}

class _Maker extends StatefulWidget {
  const _Maker();

  @override
  State<_Maker> createState() => _MakerState();
}

class _MakerState extends State<_Maker> {
  final _issuer = TextEditingController(), _name = TextEditingController();
  OtpAlgorithm _algorithm = OtpAlgorithm.sha1;
  int _digits = 6, _period = 30;
  late Uint8List _secret = _fresh();

  /// Khoá dài bằng đầu ra của hàm băm, theo khuyến nghị của RFC 4226.
  Uint8List _fresh() => randomBytes(switch (_algorithm) { OtpAlgorithm.sha1 => 20, OtpAlgorithm.sha256 => 32, OtpAlgorithm.sha512 => 64 });

  @override
  void initState() {
    super.initState();
    for (final x in [_issuer, _name]) {
      x.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    _issuer.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _copy(String text) async {
    await copyCode(context.services.settings, text);
    if (mounted) context.toast(context.l10n.ctCopied);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, c = context.colors;
    final a = Account(
        issuer: _issuer.text.trim(), name: _name.text.trim(), secret: _secret, algorithm: _algorithm, digits: _digits, period: _period);
    Widget pick<T>(String label, T value, Map<T, String> options, ValueChanged<T> onChanged) => DropdownButtonFormField<T>(
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [for (final e in options.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
        onChanged: (x) => setState(() => onChanged(x as T)));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(l.ctMakeHelp, style: TextStyle(color: c.onSurfaceVariant, height: 1.5)),
      const SizedBox(height: 14),
      TextField(controller: _issuer, decoration: InputDecoration(labelText: l.issuer)),
      const SizedBox(height: 14),
      TextField(controller: _name, autocorrect: false, decoration: InputDecoration(labelText: l.accountName)),
      const SizedBox(height: 14),
      ExpansionTile(
        title: Text(l.advanced),
        subtitle: Text(describeCode(l, a)),
        shape: const Border(),
        tilePadding: const EdgeInsets.symmetric(horizontal: 4),
        childrenPadding: const EdgeInsets.only(top: 8, bottom: 14),
        children: [
          pick(l.algorithm, _algorithm, {for (final x in OtpAlgorithm.values) x: x.label}, (x) {
            _algorithm = x;
            _secret = _fresh();
          }),
          const SizedBox(height: 14),
          pick(l.digits, _digits, const {6: '6', 8: '8'}, (x) => _digits = x),
          const SizedBox(height: 14),
          pick(l.period, _period, const {30: '30', 60: '60'}, (x) => _period = x),
        ],
      ),
      const SizedBox(height: 8),
      if (a.title.isEmpty)
        Padding(padding: const EdgeInsets.all(12), child: Text(l.ctMakeName, textAlign: TextAlign.center, style: TextStyle(color: c.onSurfaceVariant)))
      else ...[
        Center(child: QrBox(toOtpAuth(a), size: 240)),
        const SizedBox(height: 10),
        Text(l.qrWarning, textAlign: TextAlign.center, style: context.texts.bodySmall),
        const SizedBox(height: 14),
        Section(children: [
          ListTile(
              title: Text(l.secret),
              subtitle: SelectableText(_grouped(base32Encode(_secret))),
              trailing: IconButton(tooltip: l.copy, icon: const Icon(Icons.copy), onPressed: () => unawaited(_copy(base32Encode(_secret))))),
          ListTile(
              leading: const Icon(Icons.link), title: Text(l.ctCopyLink), onTap: () => unawaited(_copy(toOtpAuth(a)))),
          ListTile(leading: const Icon(Icons.refresh), title: Text(l.ctNewKey), onTap: () => setState(() => _secret = _fresh())),
        ]),
        CodeTest(account: a),
        FilledButton.icon(onPressed: () => unawaited(addAccounts(context, [a])), icon: const Icon(Icons.add), label: Text(l.addCount(1))),
      ],
    ]);
  }
}
