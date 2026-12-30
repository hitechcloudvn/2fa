
import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/app_localizations.dart';
import '../platform/bridge.dart';
import '../platform/icon_image.dart';
import 'add_flow.dart';
import 'code_test.dart';
import 'common.dart';
import 'icon_picker.dart';
import 'service_icon.dart';
import 'tags_page.dart';

/// Nhập khoá thủ công hoặc sửa tài khoản có sẵn.
class EditPage extends StatefulWidget {
  const EditPage({super.key, this.account});
  final Account? account;

  @override
  State<EditPage> createState() => _EditPageState();
}

class _EditPageState extends State<EditPage> {
  final _form = GlobalKey<FormState>();
  late final _old = widget.account;
  late final _issuer = TextEditingController(text: _old?.issuer);
  late final _name = TextEditingController(text: _old?.name);
  final _secret = TextEditingController();
  late final _note = TextEditingController(text: _old?.note);
  late final _tags = TextEditingController(text: _old?.tags.join(', '));
  late final _period = TextEditingController(text: '${_old?.period ?? 30}');
  late final _counter = TextEditingController(text: '${_old?.counter ?? 0}');
  late final _pin = TextEditingController(text: _old?.pin);
  late OtpType _type = _old?.type ?? OtpType.totp;
  late OtpAlgorithm _algorithm = _old?.algorithm ?? OtpAlgorithm.sha1;
  late int _digits = _old?.digits ?? 6;
  late String? _icon = _old?.icon;

  /// Đã xác nhận lại người dùng để đổi khoá và thiết lập mã của tài khoản có sẵn.
  bool _unlocked = false;

  /// Tăng mỗi khi ứng dụng tự điền thiết lập, để các ô chọn dựng lại theo giá trị mới.
  int _filled = 0;

  @override
  void initState() {
    super.initState();
    for (final c in [_secret, _period, _counter, _pin]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in [_issuer, _name, _secret, _note, _tags, _period, _counter, _pin]) {
      c.dispose();
    }
    super.dispose();
  }

  Uint8List _decodeSecret() => _type == OtpType.motp ? hexDecode(_secret.text.trim()) : base32Decode(_secret.text);

  String? _checkSecret(String? text) {
    final l = context.l10n;
    text = text!.trim();
    // Sửa tài khoản có sẵn mà để trống là giữ khoá đang dùng.
    if (text.isEmpty) return _old == null ? l.secretRequired : null;
    // Dán nhầm cả địa chỉ otpauth vào ô khoá: điền giúp các ô còn lại khi lưu.
    if (text.contains('://')) return _fromUri(text) == null ? l.secretInvalid : null;
    try {
      return _decodeSecret().isEmpty ? l.secretInvalid : null;
    } on FormatException {
      return l.secretInvalid;
    }
  }

  static Account? _fromUri(String text) {
    try {
      return parseOtpAuth(text);
    } on FormatException {
      return null;
    }
  }

  /// Tài khoản theo đúng những gì đang nhập, để thử mã trước khi lưu. Null khi chưa đủ hoặc còn sai.
  Account? get _draft {
    final text = _secret.text.trim(), period = int.tryParse(_period.text), counter = int.tryParse(_counter.text);
    if (text.contains('://')) return _fromUri(text);
    if (_type == OtpType.totp && (period == null || period < 1 || period > 86400)) return null;
    try {
      final secret = text.isEmpty ? _old?.secret : _decodeSecret();
      if (secret == null || secret.isEmpty) return null;
      return Account(
          issuer: '',
          name: '',
          secret: secret,
          type: _type,
          algorithm: _algorithm,
          digits: _digits,
          period: _type == OtpType.totp ? period : (_type == _old?.type ? _old!.period : 30),
          counter: counter ?? 0,
          pin: _pin.text);
    } on FormatException {
      return null;
    }
  }

  /// Điền thiết lập dò được vào các ô. Khoá đang dán ở dạng địa chỉ otpauth thì tách ra, vì địa chỉ đó mang thiết lập sai.
  void _apply(Account a) {
    if (_secret.text.contains('://')) {
      final uri = _fromUri(_secret.text);
      if (_issuer.text.trim().isEmpty) _issuer.text = uri?.issuer ?? '';
      if (_name.text.trim().isEmpty) _name.text = uri?.name ?? '';
      _secret.text = base32Encode(a.secret);
    }
    setState(() {
      _type = a.type;
      _algorithm = a.algorithm;
      _digits = a.digits;
      _period.text = '${a.period}';
      _counter.text = '${a.counter}';
      _filled++;
    });
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_old != null) return _saveOld(_old);
    final v = context.services.vault, l = context.l10n, draft = _draft;
    if (draft == null) return context.toast(l.numberInvalid);
    final issuer = _issuer.text.trim(), name = _name.text.trim(), uri = _secret.text.contains('://') ? _fromUri(_secret.text) : null;
    final a = draft.copyWith(
      issuer: issuer.isEmpty ? uri?.issuer : issuer,
      name: name.isEmpty ? uri?.name : name,
      note: _note.text.trim(),
      tags: parseTags(_tags.text),
      icon: () => _icon,
    );
    if (v.isDuplicate(a) && !await confirm(context, title: l.duplicateTitle, body: l.duplicateBody, action: l.addAnyway)) return;
    await v.add([a]);
    if (!mounted) return;
    context.toast(l.added(a.title));
    Navigator.pop(context);
  }

  Future<void> _saveOld(Account old) async {
    final v = context.services.vault, l = context.l10n;
    // Lấy bản đang nằm trong kho: trong lúc sửa, bộ đếm có thể đã tăng hoặc máy khác vừa đồng bộ sang.
    final now = v.find(old.id);
    if (now == null) return Navigator.pop(context);
    final a = now.copyWith(
        issuer: _issuer.text.trim(), name: _name.text.trim(), note: _note.text.trim(), tags: parseTags(_tags.text), icon: () => _icon);
    final draft = _unlocked ? _draft : null;
    if (_unlocked && draft == null) return context.toast(l.numberInvalid);
    if (draft != null && (!draft.sameSecretAs(old) || _counter.text != '${old.counter}')) {
      if (!await confirm(context, title: l.ctKeyChangeTitle, body: l.ctKeyChangeBody, action: l.ctKeyChange)) return;
      await v.replaceKey(
          now,
          a.copyWith(
              secret: draft.secret,
              type: draft.type,
              algorithm: draft.algorithm,
              digits: draft.digits,
              period: draft.period,
              counter: _counter.text == '${old.counter}' ? now.counter : draft.counter,
              pin: draft.pin));
    } else {
      await v.update(a);
    }
    if (!mounted) return;
    context.toast(l.saved);
    Navigator.pop(context);
  }

  Future<void> _unlock() async {
    if (await reauthenticate(context) && mounted) setState(() => _unlocked = true);
  }

  Future<void> _scanSecret() async {
    final text = await scanText(context, (t) => _fromUri(t) != null);
    if (text != null && mounted) _secret.text = text;
  }

  Future<void> _pickIcon() async {
    final choice = await showDialog<String>(context: context, builder: (_) => IconPicker(_issuer.text));
    if (choice == null || !mounted) return;
    if (choice != 'image') return setState(() => _icon = choice == 'auto' ? null : choice);
    final s = context.services, l = context.l10n;
    final bytes = await s.vault.withoutAutoLock(() => s.device.pickFile(image: true));
    if (bytes == null) return;
    final icon = await makeIcon(bytes);
    if (!mounted) return;
    icon == null ? context.toast(l.iconBad) : setState(() => _icon = icon);
  }

  /// Loại mã, thuật toán, số chữ số, chu kỳ: dùng chung cho tài khoản mới và khi đổi tài khoản có sẵn.
  List<Widget> _codeFields(AppLocalizations l) {
    final custom = _type == OtpType.totp || _type == OtpType.hotp;
    String? positive(String? s, int max) {
      final n = int.tryParse(s ?? '');
      return n == null || n < 1 || n > max ? l.numberInvalid : null;
    }

    return [
      DropdownButtonFormField(
          key: ValueKey(('type', _filled)),
          initialValue: _type,
          decoration: InputDecoration(labelText: l.codeType),
          items: [
            DropdownMenuItem(value: OtpType.totp, child: Text(l.typeTotp)),
            DropdownMenuItem(value: OtpType.hotp, child: Text(l.typeHotp)),
            const DropdownMenuItem(value: OtpType.steam, child: Text('Steam Guard')),
            const DropdownMenuItem(value: OtpType.motp, child: Text('mOTP')),
            const DropdownMenuItem(value: OtpType.yandex, child: Text('Yandex Key')),
          ],
          onChanged: (v) => setState(() {
                _type = v!;
                // Steam 5 ký tự, Yandex 8 chữ cái: đổi sang loại thường thì trở về 6 chữ số.
                if (_digits < 6 || _digits > 8) _digits = 6;
              })),
      if (custom) ...[
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
          Expanded(
            child: DropdownButtonFormField(
                key: ValueKey(('algorithm', _filled)),
                initialValue: _algorithm,
                isExpanded: true,
                decoration: InputDecoration(labelText: l.algorithm),
                items: [for (final a in OtpAlgorithm.values) DropdownMenuItem(value: a, child: Text(a.label))],
                onChanged: (v) => setState(() => _algorithm = v!)),
          ),
          Expanded(
            child: DropdownButtonFormField(
                key: ValueKey(('digits', _filled, _digits)),
                initialValue: _digits,
                isExpanded: true,
                decoration: InputDecoration(labelText: l.digits),
                items: [for (final d in {6, 7, 8, _digits}.toList()..sort()) DropdownMenuItem(value: d, child: Text('$d'))],
                onChanged: (v) => setState(() => _digits = v!)),
          ),
        ]),
        const SizedBox(height: 14),
        if (_type == OtpType.totp)
          TextFormField(
              controller: _period,
              autovalidateMode: AutovalidateMode.onUserInteractionIfError,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              validator: (s) => positive(s, 86400),
              decoration: InputDecoration(labelText: l.period))
        else
          TextFormField(
              controller: _counter,
              autovalidateMode: AutovalidateMode.onUserInteractionIfError,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              validator: (s) => int.tryParse(s ?? '') == null ? l.numberInvalid : null,
              decoration: InputDecoration(labelText: l.counter)),
      ],
      if (_type == OtpType.motp || _type == OtpType.yandex) ...[
        const SizedBox(height: 14),
        TextFormField(
            controller: _pin,
            obscureText: true,
            decoration:
                InputDecoration(labelText: 'PIN', helperText: _type == OtpType.yandex ? l.yandexPinHelp : null)),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, isNew = _old == null, draft = isNew || _unlocked ? _draft : null;
    return Scaffold(
      appBar: AppBar(
        title: Text(isNew ? l.enterKey : l.editTitle),
        actions: [
          Padding(padding: const EdgeInsets.only(right: 12), child: TextButton(onPressed: _save, child: Text(l.save))),
        ],
      ),
      body: Form(
        key: _form,
        // Rời ô mới báo sai, còn đang sửa ô sai thì hết sai là hết báo ngay.
        autovalidateMode: AutovalidateMode.onUnfocus,
        child: PageBody(children: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: Tooltip(
                message: l.changeIcon,
                child: InkWell(
                  borderRadius: BorderRadius.circular(24),
                  onTap: _pickIcon,
                  child: ListenableBuilder(
                      listenable: _issuer, builder: (_, _) => ServiceIcon(issuer: _issuer.text, icon: _icon, size: 72)),
                ),
              ),
            ),
          ),
          TextFormField(
              controller: _issuer,
              autovalidateMode: AutovalidateMode.onUserInteractionIfError,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: l.issuer, hintText: 'HiTechCloud, Google, GitHub…'),
              validator: (s) =>
                  s!.trim().isEmpty && _name.text.trim().isEmpty && !_secret.text.contains('://') ? l.nameRequired : null),
          const SizedBox(height: 14),
          TextFormField(
              controller: _name,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: InputDecoration(labelText: l.accountName, hintText: 'ten@congty.vn')),
          if (isNew) ...[
            const SizedBox(height: 14),
            TextFormField(
                controller: _secret,
                autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                autocorrect: false,
                enableSuggestions: false,
                validator: _checkSecret,
                decoration: InputDecoration(labelText: l.secret, helperText: l.secretHelp, helperMaxLines: 2)),
          ],
          const SizedBox(height: 14),
          TextFormField(controller: _tags, decoration: InputDecoration(labelText: l.tags, helperText: l.tagsHelp)),
          // Nhãn đã có: chạm để thêm hoặc bỏ, đỡ phải gõ lại.
          if (context.services.vault.tags.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: ListenableBuilder(
                listenable: _tags,
                builder: (context, _) {
                  final chosen = parseTags(_tags.text);
                  return Wrap(spacing: 8, runSpacing: 4, children: [
                    for (final t in context.services.vault.tags)
                      FilterChip(
                          label: Text(t),
                          selected: chosen.contains(t),
                          onSelected: (on) => _tags.text = (on ? [...chosen, t] : (chosen..remove(t))).join(', ')),
                  ]);
                },
              ),
            ),
          const SizedBox(height: 14),
          TextFormField(
              controller: _note, minLines: 1, maxLines: 5, decoration: InputDecoration(labelText: l.note)),
          const SizedBox(height: 8),
          if (isNew)
            ExpansionTile(
              title: Text(l.advanced),
              subtitle: Text(l.advancedHelp),
              shape: const Border(),
              tilePadding: const EdgeInsets.symmetric(horizontal: 4),
              childrenPadding: const EdgeInsets.only(top: 8),
              children: [
                ..._codeFields(l),
              ],
            ),
          if (!isNew && !_unlocked)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              leading: const Icon(Icons.lock_outline),
              title: Text(l.ctKeySettings),
              subtitle: Text(describeCode(l, _old)),
              trailing: const Icon(Icons.chevron_right),
              onTap: _unlock,
            ),
          if (!isNew && _unlocked) ...[
            const SizedBox(height: 8),
            Text(l.ctKeySettings, style: context.texts.titleSmall?.copyWith(color: context.colors.primary, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Text(l.ctKeyWarning, style: context.texts.bodySmall?.copyWith(color: context.colors.onSurfaceVariant)),
            const SizedBox(height: 14),
            TextFormField(
                controller: _secret,
                autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                autocorrect: false,
                enableSuggestions: false,
                validator: _checkSecret,
                decoration: InputDecoration(
                    labelText: l.ctKeyNew,
                    helperText: l.ctKeyNewHelp,
                    helperMaxLines: 3,
                    suffixIcon: canScanCamera
                        ? IconButton(tooltip: l.scanQr, icon: const Icon(Icons.qr_code_scanner), onPressed: _scanSecret)
                        : null)),
            const SizedBox(height: 14),
            ..._codeFields(l),
          ],
          if (draft != null) ...[const SizedBox(height: 18), CodeTest(account: draft, onApply: _apply)],
          const SizedBox(height: 16),
          FilledButton(onPressed: _save, child: Text(isNew ? l.add : l.save)),
        ]),
      ),
    );
  }
}
