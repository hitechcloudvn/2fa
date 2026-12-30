
import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../platform/icon_image.dart';
import 'common.dart';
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
    if (text.isEmpty) return l.secretRequired;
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

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final v = context.services.vault, l = context.l10n;
    final uri = _secret.text.contains('://') ? _fromUri(_secret.text) : null;
    final issuer = _issuer.text.trim(), name = _name.text.trim();
    if (_old != null) {
      // Chỉ thay những gì trang này cho sửa. Mã dự phòng, trạng thái ẩn, bộ đếm... giữ theo bản đang nằm trong kho.
      await v.edit([_old], (x) => x.copyWith(issuer: issuer, name: name, note: _note.text.trim(), tags: parseTags(_tags.text), icon: () => _icon));
      if (!mounted) return;
      context.toast(l.saved);
      return Navigator.pop(context);
    }
    final base = uri ??
        Account(
          issuer: '',
          name: '',
          secret: _decodeSecret(),
          type: _type,
          algorithm: _algorithm,
          digits: _digits,
          // Ô của loại mã khác có thể đang bỏ trống.
          period: int.tryParse(_period.text) ?? 30,
          counter: int.tryParse(_counter.text) ?? 0,
          pin: _pin.text,
        );
    final a = base.copyWith(
      issuer: issuer.isEmpty && uri != null ? null : issuer,
      name: name.isEmpty && uri != null ? null : name,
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

  Future<void> _pickIcon() async {
    final choice = await showDialog<String>(context: context, builder: (_) => _IconPicker(_issuer.text));
    if (choice == null || !mounted) return;
    if (choice != 'image') return setState(() => _icon = choice == 'auto' ? null : choice);
    final s = context.services, l = context.l10n;
    final bytes = await s.vault.withoutAutoLock(() => s.device.pickFile(image: true));
    if (bytes == null) return;
    final icon = await makeIcon(bytes);
    if (!mounted) return;
    icon == null ? context.toast(l.iconBad) : setState(() => _icon = icon);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n, isNew = _old == null;
    final custom = _type == OtpType.totp || _type == OtpType.hotp;
    String? positive(String? s, int max) {
      final n = int.tryParse(s ?? '');
      return n == null || n < 1 || n > max ? l.numberInvalid : null;
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(isNew ? l.enterKey : l.editTitle),
        actions: [
          Padding(padding: const EdgeInsets.only(right: 12), child: TextButton(onPressed: _save, child: Text(l.save))),
        ],
      ),
      body: Form(
        key: _form,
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
                DropdownButtonFormField(
                    initialValue: _type,
                    decoration: InputDecoration(labelText: l.codeType),
                    items: [
                      DropdownMenuItem(value: OtpType.totp, child: Text(l.typeTotp)),
                      DropdownMenuItem(value: OtpType.hotp, child: Text(l.typeHotp)),
                      const DropdownMenuItem(value: OtpType.steam, child: Text('Steam Guard')),
                      const DropdownMenuItem(value: OtpType.motp, child: Text('mOTP')),
                      const DropdownMenuItem(value: OtpType.yandex, child: Text('Yandex Key')),
                    ],
                    onChanged: (v) => setState(() => _type = v!)),
                if (custom) ...[
                  const SizedBox(height: 14),
                  Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 12, children: [
                    Expanded(
                      child: DropdownButtonFormField(
                          initialValue: _algorithm,
                          isExpanded: true,
                          decoration: InputDecoration(labelText: l.algorithm),
                          items: [for (final a in OtpAlgorithm.values) DropdownMenuItem(value: a, child: Text(a.label))],
                          onChanged: (v) => _algorithm = v!),
                    ),
                    Expanded(
                      child: DropdownButtonFormField(
                          initialValue: _digits,
                          isExpanded: true,
                          decoration: InputDecoration(labelText: l.digits),
                          items: [for (final d in [6, 7, 8]) DropdownMenuItem(value: d, child: Text('$d'))],
                          onChanged: (v) => _digits = v!),
                    ),
                  ]),
                  const SizedBox(height: 14),
                  if (_type == OtpType.totp)
                    TextFormField(
                        controller: _period,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        validator: (s) => positive(s, 86400),
                        decoration: InputDecoration(labelText: l.period))
                  else
                    TextFormField(
                        controller: _counter,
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
              ],
            ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _save, child: Text(isNew ? l.add : l.save)),
        ]),
      ),
    );
  }
}

class _IconPicker extends StatefulWidget {
  const _IconPicker(this.issuer);
  final String issuer;

  @override
  State<_IconPicker> createState() => _IconPickerState();
}

class _IconPickerState extends State<_IconPicker> {
  String _filter = '';

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final keys = ['hitechcloud', 'letter', ...serviceIcons.keys].where((k) => k.contains(_filter)).toList();
    return AlertDialog(
      title: Text(l.changeIcon),
      content: SizedBox(
        width: 420,
        height: 420,
        child: Column(children: [
          TextField(
              decoration: InputDecoration(hintText: l.search, prefixIcon: const Icon(Icons.search)),
              onChanged: (s) => setState(() => _filter = s.toLowerCase().replaceAll(' ', ''))),
          const SizedBox(height: 14),
          Expanded(
            child: GridView.builder(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 68, mainAxisSpacing: 8, crossAxisSpacing: 8),
              itemCount: keys.length,
              itemBuilder: (_, i) => Tooltip(
                message: keys[i],
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => Navigator.pop(context, keys[i]),
                  child: Center(child: ServiceIcon(issuer: widget.issuer, icon: keys[i], size: 48)),
                ),
              ),
            ),
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, 'image'), child: Text(l.iconImage)),
        TextButton(onPressed: () => Navigator.pop(context, 'auto'), child: Text(l.iconAuto)),
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
      ],
    );
  }
}
