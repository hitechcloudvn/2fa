import 'dart:io';

import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pasteboard/pasteboard.dart';

import '../platform/bridge.dart';
import '../platform/qr_image.dart';
import 'common.dart';
import 'devices_page.dart';
import 'edit_page.dart';
import 'import_page.dart';
import 'nfc_sheet.dart';
import 'review_page.dart';
import 'scan_page.dart';

/// Bảng chọn cách thêm tài khoản.
Future<void> showAddSheet(BuildContext context) {
  final l = context.l10n;
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 520),
    builder: (sheet) {
      Widget item(IconData icon, String title, String subtitle, VoidCallback go) => ListTile(
            leading: CircleAvatar(
                backgroundColor: context.colors.primaryContainer,
                foregroundColor: context.colors.onPrimaryContainer,
                child: Icon(icon)),
            title: Text(title),
            subtitle: Text(subtitle),
            onTap: () {
              Navigator.pop(sheet);
              go();
            },
          );
      return SafeArea(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (canScanCamera) item(Icons.qr_code_scanner, l.scanQr, l.scanQrHint, () => scanAndAdd(context)),
            item(Icons.keyboard_outlined, l.enterKey, l.enterKeyHint, () => context.push(const EditPage())),
            if (isDesktop) item(Icons.screenshot_monitor, l.fromScreen, l.fromScreenHint, () => screenAndAdd(context)),
            item(Icons.image_outlined, l.fromImage, l.fromImageHint, () => imageAndAdd(context)),
            item(Icons.content_paste, l.fromClipboard, l.fromClipboardHint, () => pasteAndAdd(context)),
            IfNfc(child: item(Icons.nfc, l.nfcRead, l.nfcReadHint, () => tagAndAdd(context))),
            item(Icons.devices_outlined, l.pairTitle, l.pairHint, () => context.push(const DevicesPage())),
            item(Icons.file_download_outlined, l.importFromOther, l.importHint, () => context.push(const ImportPage())),
            const SizedBox(height: 12),
          ]),
        ),
      );
    },
  );
}

Future<void> scanAndAdd(BuildContext context) async {
  final v = context.services.vault;
  if (isOhos) {
    final text = await v.withoutAutoLock(Bridge.scan);
    if (text != null && context.mounted) await addFromText(context, text);
    return;
  }
  final found = await context.push<Object>(const ScanPage());
  if (!context.mounted) return;
  if (found is String) return addFromText(context, found);
  if (found is List<Account>) await addAccounts(context, found);
}

/// Quét một mã QR và trả về nội dung nếu [accept] nhận.
Future<String?> scanText(BuildContext context, bool Function(String) accept) async {
  if (!isOhos) return await context.push<Object>(ScanPage(accept: accept)) as String?;
  final text = await context.services.vault.withoutAutoLock(Bridge.scan);
  if (text == null || accept(text)) return text;
  if (context.mounted) context.toast(context.l10n.wrongQr);
  return null;
}

Future<void> imageAndAdd(BuildContext context) async {
  final s = context.services;
  final images = await s.vault.withoutAutoLock(s.device.pickImages);
  if (images.isEmpty || !context.mounted) return;
  if (images.length == 1) return _addFromImage(context, images.single);
  // Google Authenticator chia danh sách dài thành nhiều mã: đọc hết rồi cho xem lại một lần.
  final found = <Account>[], l = context.l10n;
  var bad = 0;
  for (final x in images) {
    try {
      final text = await decodeQrImage(x);
      final part = text == null ? const <Account>[] : isMigrationUri(text) ? parseMigration(text).accounts : importUriList(text).accounts;
      part.isEmpty ? bad++ : found.addAll([for (final a in part) if (!found.any(a.sameSecretAs)) a]);
    } on FormatException {
      bad++;
    }
  }
  if (!context.mounted) return;
  if (bad > 0) context.toast(l.imagesSkipped(bad, images.length));
  if (found.isNotEmpty) await addAccounts(context, found, review: true);
}

/// Ảnh chia sẻ sang từ ứng dụng khác. Luôn cho xem lại, vì ứng dụng nào cũng gửi sang được.
Future<void> addShared(BuildContext context) async {
  final Uint8List? image;
  try {
    image = await Bridge.takeShared();
  } on Exception {
    return; // Ứng dụng kia không cho đọc ảnh, hoặc đang chạy thử không có phần gốc.
  }
  if (image != null && context.mounted) await _addFromImage(context, image, review: true);
}

/// Tìm mã QR đang hiện ở bất cứ đâu trên màn hình. Cửa sổ ứng dụng tự ẩn đi trong lúc chụp.
Future<void> screenAndAdd(BuildContext context) async {
  final Uint8List? image;
  try {
    image = await context.services.vault.withoutAutoLock(Bridge.captureScreen);
  } on PlatformException {
    if (context.mounted) context.toast(Platform.isMacOS ? context.l10n.screenDeniedMac : context.l10n.screenDenied);
    return;
  }
  if (!context.mounted) return;
  final text = image == null ? null : await decodeQrImage(image);
  if (!context.mounted) return;
  text == null ? context.toast(context.l10n.noQrOnScreen) : await addFromText(context, text);
}

/// Một tệp được thả vào cửa sổ: ảnh thì tìm mã QR, còn lại coi là tệp sao lưu.
Future<void> addFromFile(BuildContext context, Uint8List bytes) =>
    _isImage(bytes) ? _addFromImage(context, bytes) : importFile(context, bytes);

bool _isImage(Uint8List b) {
  bool starts(List<int> magic) => b.length > magic.length && [for (final (i, m) in magic.indexed) b[i] == m].every((x) => x);
  return starts(const [0x89, 0x50, 0x4E, 0x47]) ||
      starts(const [0xFF, 0xD8, 0xFF]) ||
      starts('GIF8'.codeUnits) ||
      starts('BM'.codeUnits) ||
      (starts('RIFF'.codeUnits) && b.length > 12 && String.fromCharCodes(b, 8, 12) == 'WEBP');
}

Future<void> _addFromImage(BuildContext context, Uint8List bytes, {bool review = false}) async {
  final text = await decodeQrImage(bytes);
  if (!context.mounted) return;
  text == null ? context.toast(context.l10n.noQrInImage) : await addFromText(context, text, review: review);
}

/// Bộ nhớ tạm có thể chứa địa chỉ `otpauth://` hoặc ảnh chụp mã QR.
Future<void> pasteAndAdd(BuildContext context) async {
  final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim() ?? '';
  if (text.isNotEmpty) {
    if (context.mounted) await addFromText(context, text);
    return;
  }
  Uint8List? image;
  if (!isOhos) {
    try {
      image = await Pasteboard.image;
    } on Exception {
      image = null;
    }
  }
  if (!context.mounted) return;
  image == null ? context.toast(context.l10n.clipboardEmpty) : await _addFromImage(context, image);
}

/// Thêm từ nội dung mã QR hoặc văn bản. [review] buộc người dùng xem lại, dùng cho liên kết mở từ
/// ứng dụng khác.
Future<void> addFromText(BuildContext context, String text, {bool review = false}) async {
  // Mã ghép máy lọt vào đây khi người dùng quét nhầm chỗ: dẫn sang đúng chỗ, vẫn phải so mã và đồng ý.
  if (PairingOffer.looksLike(text) && !review) return joinDevice(context, code: text);
  final List<Account> accounts;
  try {
    if (isMigrationUri(text)) {
      final b = parseMigration(text);
      accounts = b.accounts;
      if (b.size > 1) context.toast(context.l10n.migrationPart(b.index + 1, b.size));
    } else {
      final r = importUriList(text);
      if (r.accounts.isEmpty && r.errors.isNotEmpty) throw FormatException(context.l10n.notOtpQr);
      accounts = r.accounts;
    }
  } on FormatException catch (e) {
    context.toast(e.message);
    return;
  }
  await addAccounts(context, accounts, review: review);
}

/// Một tài khoản mới thì thêm luôn, nhiều hơn hoặc bị trùng thì cho xem lại.
Future<void> addAccounts(BuildContext context, List<Account> accounts, {bool review = false}) async {
  final v = context.services.vault, l = context.l10n;
  if (accounts.isEmpty) return context.toast(l.nothingToAdd);
  if (accounts.length == 1 && !review && !v.isDuplicate(accounts.single)) {
    await v.add(accounts);
    if (context.mounted) context.toast(l.added(accounts.single.title));
    return;
  }
  await context.push<void>(ReviewPage(accounts: accounts));
}
