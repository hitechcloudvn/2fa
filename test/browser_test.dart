import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:authcore/authcore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hitechcloud_2fa/src/data/activity.dart';
import 'package:hitechcloud_2fa/src/data/browser.dart';
import 'package:hitechcloud_2fa/src/data/settings.dart';
import 'package:hitechcloud_2fa/src/data/vault.dart';
import 'package:hitechcloud_2fa/src/platform/icon_image.dart';
import 'package:image/image.dart' as img;
import 'package:qr/qr.dart';

import 'fake_device.dart';

Account acc(String issuer, int seed, {bool hidden = false}) =>
    Account(issuer: issuer, name: 'an@hitechcloud.vn', secret: Uint8List.fromList([seed, 2, 3, 4, 5, 6, 7, 8, 9, 10]), hidden: hidden);

Future<int> post(Map<String, String> headers, {String method = 'POST', String body = '{}'}) async {
  final client = HttpClient();
  try {
    final r = await client.openUrl(method, Uri.parse('http://127.0.0.1:${BrowserService.ports.first}/v1/ask'));
    headers.forEach(r.headers.set);
    r.write(body);
    return (await r.close()).statusCode;
  } finally {
    client.close(force: true);
  }
}

/// Ảnh PNG của một mã QR, mỗi ô 8 điểm ảnh, có viền trắng.
Future<Uint8List> qrPng(String text) async {
  final qr = QrImage(QrCode.fromData(data: text, errorCorrectLevel: QrErrorCorrectLevel.M));
  final im = img.Image(width: (qr.moduleCount + 8) * 8, height: (qr.moduleCount + 8) * 8);
  for (final p in im) {
    final x = p.x ~/ 8 - 4, y = p.y ~/ 8 - 4, inside = x >= 0 && y >= 0 && x < qr.moduleCount && y < qr.moduleCount;
    final v = inside && qr.isDark(y, x) ? 0 : 255;
    p.setRgb(v, v, v);
  }
  return img.encodePng(im);
}

void main() {
  late Directory dir;
  late Vault vault;
  late Settings settings;
  late BrowserService browser;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('htc2fa');
    vault = Vault(FakeDevice(dir), dir);
    await vault.init();
    await vault.create();
    await vault.add([acc('GitHub', 1), acc('Google', 2), acc('Ẩn', 3, hidden: true)]);
    settings = await Settings.load(dir);
    browser = BrowserService(vault, settings);
  });
  tearDown(() async {
    browser.dispose();
    // Tuỳ chọn được ghi ở nền, chờ nó ghi xong rồi mới xoá thư mục.
    await Future<void>.delayed(const Duration(milliseconds: 100));
    dir.deleteSync(recursive: true);
  });

  test('cổng cho trình duyệt: chỉ mở khi cần, chặn trang web và tên miền lạ', () async {
    await expectLater(post({}), throwsA(isA<SocketException>()));
    expect(await browser.invite(), isTrue);
    expect(await post({'origin': 'https://trang-la.example'}), 403);
    expect(await post({'origin': 'null'}), 403);
    expect(await post({'host': 'trang-la.example:47280'}), 403);
    expect(await post({'origin': 'chrome-extension://abc'}, method: 'PUT'), 405);
    expect(await post({'origin': 'chrome-extension://abc'}), 401);
    expect(await post({}, body: 'x' * 70000), 400);
    // Ảnh lớn thì nhận, lớn quá mức thì ngắt.
    expect(await post({}, body: jsonEncode({'id': 'a', 'd': 'x' * (9 << 20)})), 401);
    // Không trình duyệt nào kết nối thì đóng lại.
    await browser.cancelInvite();
    await expectLater(post({}), throwsA(isA<SocketException>()));
  });

  test('khoá kho là bỏ mã kết nối đang chờ và không trả lời gì', () async {
    await vault.setLock(password: 'mật khẩu', deviceAuth: false);
    await browser.saveBrowser(LinkedBrowser(id: 'a', name: 'Chrome', key: Uint8List(32), added: 1));
    await browser.invite();
    await vault.lock();
    expect(browser.pending, isNull);
    expect(await post({'origin': 'moz-extension://abc'}, body: jsonEncode({'id': 'a', 'd': ''})), 423);
  });

  test('tài khoản ẩn không ra khỏi ứng dụng; nhật ký ghi lượt kết nối; gỡ thì tắt cổng', () async {
    expect([for (final a in browser.accounts) a.issuer], ['GitHub', 'Google']);
    await browser.saveBrowser(LinkedBrowser(id: 'a', name: 'Chrome', key: Uint8List(32), added: 1));
    expect(vault.activity.first, isA<(DateTime, Event, String)>().having((e) => (e.$2, e.$3), 'ghi', (Event.browser, 'Chrome')));
    expect(settings.browserLink, isTrue);
    await browser.removeBrowser('a');
    expect([settings.browserLink, browser.browsers], [false, isEmpty]);
  });

  test('quên một lựa chọn: các tài khoản khác của trang còn nguyên', () async {
    final [a, b, _] = vault.accounts;
    await browser.rememberSite('kho.example', a);
    await browser.rememberSite('kho.example', b);
    await browser.forgetChoice('kho.example', a.id);
    expect(browser.sites, {'kho.example': [b.id]});
    await browser.forgetChoice('la.example', b.id);
    await browser.forgetChoice('kho.example', b.id);
    expect(browser.sites, isEmpty);
  });

  test('thêm tài khoản từ ảnh chụp trang: chỉ nhận mã 2FA, không tự thêm vào kho', () async {
    final found = <String>[], b = LinkedBrowser(id: 'a', name: 'Chrome', key: Uint8List(32), added: 1);
    browser.onFound = found.add;
    final link = toOtpAuth(acc('Kho', 9));
    expect(await browser.addFromPage(b, await qrPng('https://trang-la.example')), isFalse);
    expect(await browser.addFromPage(b, utf8.encode('không phải ảnh')), isFalse);
    expect(await browser.addFromPage(b, await qrPng(link)), isTrue);
    expect(found, [link]);
    expect(vault.accounts, hasLength(3));
  });

  test('biểu tượng từ ảnh: thu nhỏ thành hình vuông, bỏ ảnh hỏng hoặc khổng lồ', () async {
    final icon = await makeIcon(img.encodeJpg(img.Image(width: 900, height: 400)));
    final small = img.decodePng(iconBytes(icon)!)!;
    expect([small.width, small.height], [96, 96]);
    expect(icon!.length, lessThan(30000));
    expect(await makeIcon(utf8.encode('không phải ảnh')), isNull);
    expect([for (final x in [null, 'github', 'png:', 'png:%%', 'png:${base64.encode(Uint8List(8))}']) iconBytes(x)], everyElement(isNull));
    expect(iconBytes('png:${base64.encode(img.encodePng(img.Image(width: 2000, height: 10)))}'), isNull);
  });

  // Cần Node và Playwright: THU_TIEN_ICH=1 flutter test test/browser_test.dart
  test('tiện ích thật trong Chromium: kết nối, điền mã, nhớ trang, từ chối', () async {
    settings.browserAsk = true;
    final answers = [true, false], asked = <String>[];
    browser.onAsk = (name, a, site) async {
      asked.add('${a.issuer} $site');
      return answers.removeAt(0);
    };
    final found = <String>[], link = toOtpAuth(acc('Kho', 9));
    browser.onFound = found.add;
    await browser.invite();
    final r = await Process.run('node', ['tool/thu-tien-ich.js', '${browser.pending}'], environment: {
      for (final a in vault.accounts.where((a) => !a.hidden)) 'MA_${a.issuer.toUpperCase()}': base32Encode(a.secret),
      'ANH_QR': base64.encode(await qrPng(link)),
    });
    printOnFailure('${r.stdout}${r.stderr}');
    expect(r.exitCode, 0);
    // Lượt điền sau nằm trong một phút đã đồng ý nên không hỏi lại; tài khoản khác thì hỏi.
    expect(asked, ['GitHub 127.0.0.1', 'Google 127.0.0.1']);
    // Cuối bài thử, tiện ích bấm quên trang rồi tự ngắt kết nối.
    expect(browser.sites, isEmpty);
    expect(vault.activity.where((e) => e.$2 == Event.browser).single.$3, 'Chromium');
    expect([browser.browsers, settings.browserLink], [isEmpty, false]);
    expect(found, [link]);
  }, skip: Platform.environment['THU_TIEN_ICH'] == null, timeout: const Timeout(Duration(minutes: 2)));
}
