import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:authcore/authcore.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

Account acc(String issuer, int seed, {String name = 'an', String note = '', List<String> tags = const [], List<RecoveryCode> recovery = const [], int order = 0, bool hidden = false}) =>
    Account(issuer: issuer, name: name, secret: Uint8List.fromList(List.filled(20, seed)), note: note, tags: tags, recovery: recovery, order: order, hidden: hidden);

class Host implements BrowserLinkHost {
  @override
  bool locked = false;
  final list = <LinkedBrowser>[];
  @override
  List<LinkedBrowser> get browsers => list;
  @override
  Future<void> saveBrowser(LinkedBrowser b) async => list
    ..removeWhere((x) => x.id == b.id)
    ..add(b);
  @override
  List<Account> accounts = [acc('GitHub', 1), acc('Google', 2), acc('Kho nội bộ', 3)];
  @override
  final sites = <String, List<String>>{};
  @override
  Future<void> rememberSite(String host, Account a) async => (sites[host] ??= []).add(a.id);
  @override
  Future<void> forgetChoice(String host, String account) async => sites[host]?.remove(account);
  @override
  Future<void> removeBrowser(String id) async => list.removeWhere((b) => b.id == id);
  bool agree = true;
  final asked = <String>[];
  @override
  Future<bool> approve(LinkedBrowser b, Account a, String host) async {
    asked.add('$host ${a.issuer}');
    return agree;
  }

  DateTime time = DateTime.now();
  @override
  DateTime now() => time;
  final images = <Uint8List>[];
  @override
  Future<bool> addFromPage(LinkedBrowser b, Uint8List image) async {
    images.add(image);
    return image.isNotEmpty;
  }
}

/// Đóng vai tiện ích trình duyệt.
class Browser {
  Browser(this.link);
  final BrowserLink link;
  late String id;
  late Uint8List key;
  int n = 0;

  Future<int> pair(String code) async {
    final nonce = randomBytes(16), k = await BrowserLink.pairKey(code, nonce);
    final (status, body) = await link.handle('/v1/pair', jsonEncode({'n': base64.encode(nonce), 'd': await BrowserLink.encode(k, 'pair', {'name': 'Chrome'})}));
    if (status == 200) {
      final j = await BrowserLink.decode(k, 'paired', body);
      id = j['id'] as String;
      key = base64.decode(j['key'] as String);
    }
    return status;
  }

  Future<String> question(Map<String, Object?> q, {String? r, int? t}) async => jsonEncode(
      {'id': id, 'd': await BrowserLink.encode(key, 'ask', {...q, 'r': r ?? 'r${n++}', 't': t ?? DateTime.now().millisecondsSinceEpoch})});

  Future<Map<String, Object?>> ask(Map<String, Object?> q) async {
    final r = 'x${n++}';
    final (status, body) = await link.handle('/v1/ask', await question(q, r: r));
    expect(status, 200);
    return BrowserLink.decode(key, 'answer|$r', body);
  }
}

void main() {
  late Host host;
  late BrowserLink link;
  late Browser chrome;
  setUp(() async {
    host = Host();
    link = BrowserLink(host);
    chrome = Browser(link);
    link.pending = LinkCode();
    expect(await chrome.pair(link.pending!.text), 200);
  });

  test('mã kết nối: chỉ dùng một lần, sai thì từ chối, dò nhiều thì huỷ', () async {
    expect(link.pending, isNull);
    expect(host.browsers.single.name, 'Chrome');
    expect(await Browser(link).pair('0' * 16), 410);
    final code = link.pending = LinkCode();
    expect('$code', matches(RegExp(r'^\w{4}(-\w{4}){3}$')));
    for (var i = 0; i < 20; i++) {
      expect(await Browser(link).pair('SAI$i'), 401);
    }
    expect(await Browser(link).pair(code.text), 410);
  });

  test('đưa mã cho đúng trang, nhớ lựa chọn, không bao giờ lộ khoá', () async {
    var j = await chrome.ask({'op': 'list', 'host': 'github.com'});
    expect([for (final a in j['known'] as List) a['title']], ['GitHub']);
    expect([for (final a in j['others'] as List) a['title']], ['Google', 'Kho nội bộ']);
    expect(jsonEncode(j), isNot(contains('secret')));
    final github = (j['known'] as List).single as Map;
    host.time = DateTime.fromMillisecondsSinceEpoch(1800000010000);
    j = await chrome.ask({'op': 'code', 'host': 'github.com', 'account': github['id']});
    expect(j['code'], generateCode(host.accounts.first, host.time));
    expect(host.sites, isEmpty); // Trang đã biết sẵn thì không cần nhớ.
    // Trang lạ: không gợi ý gì cho tới khi người dùng tự chọn.
    j = await chrome.ask({'op': 'list', 'host': 'www.kho.example'});
    expect(j['known'], isEmpty);
    await chrome.ask({'op': 'code', 'host': 'www.kho.example', 'account': host.accounts[2].id});
    j = await chrome.ask({'op': 'list', 'host': 'kho.example'});
    expect([for (final a in j['known'] as List) a['title']], ['Kho nội bộ']);
    // Chỉ mục do người dùng chọn mới có nút quên, quên xong thì trang thành lạ như trước.
    expect((j['known'] as List).single['chosen'], isTrue);
    expect(((await chrome.ask({'op': 'list', 'host': 'github.com'}))['known'] as List).single, isNot(contains('chosen')));
    expect(await chrome.ask({'op': 'forget', 'host': 'www.kho.example', 'account': host.accounts[2].id}), isEmpty);
    expect((await chrome.ask({'op': 'list', 'host': 'kho.example'}))['known'], isEmpty);
    // Còn dưới 2 giây thì đưa mã kế tiếp.
    host.time = DateTime.fromMillisecondsSinceEpoch(1800000029000);
    j = await chrome.ask({'op': 'code', 'host': 'github.com', 'account': github['id']});
    expect(j['code'], generateCode(host.accounts.first, host.time.add(const Duration(seconds: 2))));
    expect(j['left'] as int, greaterThan(20000));
  });

  test('từ chối, tài khoản đã xoá, đang khoá, trình duyệt đã gỡ', () async {
    final id = host.accounts.first.id;
    host.agree = false;
    expect(await chrome.ask({'op': 'code', 'host': 'github.com', 'account': id}), {'error': 'refused'});
    expect(host.asked, ['github.com GitHub']);
    expect(await chrome.ask({'op': 'code', 'host': 'github.com', 'account': 'khác'}), {'error': 'gone'});
    host.locked = true;
    expect((await link.handle('/v1/ask', await chrome.question({'op': 'list'}))).$1, 423);
    host.locked = false;
    host.list.clear();
    expect((await link.handle('/v1/ask', await chrome.question({'op': 'list'}))).$1, 401);
  });

  test('trình duyệt tự ngắt kết nối: ứng dụng quên nó', () async {
    expect(await chrome.ask({'op': 'bye'}), isEmpty);
    expect(host.browsers, isEmpty);
    expect((await link.handle('/v1/ask', await chrome.question({'op': 'list'}))).$1, 401);
  });

  test('thêm tài khoản từ ảnh trang web: ảnh tới nơi nguyên vẹn, không có mã thì báo', () async {
    final image = randomBytes(300000);
    expect(await chrome.ask({'op': 'add', 'image': base64.encode(image)}), isEmpty);
    expect(host.images.single, image);
    expect(await chrome.ask({'op': 'add', 'image': ''}), {'error': 'noQr'});
    expect(await chrome.ask({'op': 'lạ'}), {'error': 'unsupported'});
  });

  test('gói tin phát lại, quá cũ, sai khoá hoặc hỏng đều bị bỏ', () async {
    final q = await chrome.question({'op': 'list', 'host': ''});
    expect((await link.handle('/v1/ask', q)).$1, 200);
    expect((await link.handle('/v1/ask', q)).$1, 400);
    expect((await link.handle('/v1/ask', await chrome.question({'op': 'list'}, t: DateTime.now().millisecondsSinceEpoch - 600000))).$1, 400);
    chrome.key = randomBytes(32);
    expect((await link.handle('/v1/ask', await chrome.question({'op': 'list'}))).$1, 401);
    for (final bad in ['', '[]', '{}', '{"id":1}']) {
      expect((await link.handle('/v1/ask', bad)).$1, isIn([400, 401]));
    }
  });

  test('trang giả không được gợi ý tài khoản', () {
    final all = [acc('GitHub', 1), acc('Google', 2), acc('WordPress', 3), acc('Slack', 4), acc('AWS', 5), acc('shop.example', 6)];
    List<String> on(String h) => [for (final a in accountsFor(plainHost(h), all, const {})) a.issuer];
    expect(on('github.com'), ['GitHub']);
    expect(on('WWW.GitHub.com'), ['GitHub']);
    for (final h in ['evil.github.io', 'github.com.evil.example', 'g1thub.com', 'notgithub.com', 'sites.google.com', 'docs.google.com', 'evil.wordpress.com', '']) {
      expect(on(h), isEmpty, reason: h);
    }
    expect(on('hitech.slack.com'), ['Slack']);
    expect(on('ap-southeast-1.signin.aws.amazon.com'), ['AWS']);
    expect(on('shop.example'), ['shop.example']);
  });

  test('danh bạ dịch vụ: đúng dạng, không trùng, xếp theo tên', () {
    final names = [for (final s in services) s.name];
    expect(names.toSet(), hasLength(names.length));
    expect(names, [...names]..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase())));
    for (final s in services) {
      expect(Uri.parse(s.setup).scheme, 'https');
      expect(s.domains.every(RegExp(r'^(\*\.)?[a-z0-9.\-]+\.[a-z]+$').hasMatch), isTrue, reason: s.name);
    }
    expect(Service.ofIssuer('Amazon Web Services')?.name, 'AWS');
    expect(Service.ofIssuer('Trello')?.name, 'Atlassian');
    expect(Service.ofIssuer('Không có'), isNull);
  });

  test('cho mượn mã: phủ kín khoảng thời gian, khớp mã thật', () {
    final a = acc('GitHub', 1), from = DateTime.fromMillisecondsSinceEpoch(1800000010000);
    final list = lentCodes(a, from, const Duration(minutes: 5));
    expect(list, hasLength(11)); // Bắt đầu giữa chu kỳ nên thừa ra một mã.
    expect(list.first.$1.isAfter(from), isFalse);
    expect(list.last.$2.isBefore(from.add(const Duration(minutes: 5))), isFalse);
    for (final (start, end, code) in list) {
      expect(code, generateCode(a, start));
      expect(end.difference(start).inSeconds, 30);
    }
    expect(() => lentCodes(Account(issuer: '', name: '', secret: a.secret, type: OtpType.hotp), from, Duration.zero), throwsArgumentError);
  });

  test('gộp mục trùng: không mất nhãn, ghi chú, mã dự phòng', () {
    final a = acc('', 1, name: 'an', note: 'cũ', tags: ['A'], recovery: [const RecoveryCode('x', used: true)]);
    final b = acc('GitHub', 1, note: 'mới', tags: ['B', 'A'], recovery: [const RecoveryCode('x'), const RecoveryCode('y')], order: 5);
    final (keep, extra) = mergeTwins([a, b]);
    expect(keep.id, b.id);
    expect(extra.single.id, a.id);
    expect([keep.tags, keep.note], [['B', 'A'], 'mới\ncũ']);
    expect([for (final r in keep.recovery) (r.code, r.used)], [('x', true), ('y', false)]);
    expect(mergeTwins([acc('G', 1, order: 3), acc('G', 1, order: 1, hidden: true)]).$1.hidden, isTrue);
  });

  test('bản mới', () async {
    expect(isNewer('1.10.0', '1.9.9'), isTrue);
    expect(isNewer('1.3.0', '1.3.0+5'), isFalse);
    expect(isNewer('1.2.1', '1.3'), isFalse);
    Future<(String, String)> ask(String body, [int status = 200]) => latestRelease(MockClient((r) async => http.Response(body, status)));
    expect(await ask('{"tag_name":"v1.3.0","html_url":"https://evil.example"}'), ('1.3.0', 'https://github.com/hitechcloudvn/2fa/releases/tag/v1.3.0'));
    await expectLater(ask('{"tag_name":"v1/../x"}'), throwsFormatException);
    await expectLater(ask('{}', 403), throwsA(isA<http.ClientException>()));
  });

  test('tải bản cập nhật: đúng mã kiểm tra mới giữ lại', () async {
    final dir = await Directory.systemTemp.createTemp(), to = File('${dir.path}/cai.exe');
    addTearDown(() => dir.delete(recursive: true));
    final body = randomBytes(200000), file = installers['windows']!;
    Future<void> get(String sums, {int status = 200}) => downloadInstaller(
        MockClient((r) async {
          expect('${r.url}', startsWith('https://github.com/hitechcloudvn/2fa/releases/download/v1.4.0/'));
          return r.url.path.endsWith('SHA256SUMS') ? http.Response(sums, 200) : http.Response.bytes(body, status);
        }),
        '1.4.0',
        file,
        to);
    await get('${'0' * 64}  khac.exe\n${sha256.convert(body)}  $file\n');
    expect(await to.readAsBytes(), body);
    await expectLater(get('${'0' * 64}  $file\n'), throwsFormatException);
    expect(to.existsSync(), isFalse, reason: 'tệp sai không được nằm lại');
    await expectLater(get('${sha256.convert(body)}  $file.bak\n'), throwsFormatException);
    await expectLater(get('${sha256.convert(body)}  $file\n', status: 404), throwsA(isA<http.ClientException>()));
  });

  test('đối chiếu mã: tìm đúng tài khoản và độ lệch giờ', () {
    final now = DateTime.fromMillisecondsSinceEpoch(1800000000000), github = acc('GitHub', 1);
    final all = [
      github,
      acc('Google', 2),
      Account(issuer: 'Steam', name: '', secret: Uint8List.fromList(List.filled(20, 3)), type: OtpType.steam),
      Account(issuer: 'Ngân hàng', name: '', secret: Uint8List.fromList(List.filled(20, 4)), type: OtpType.hotp, counter: 5),
    ];
    CodeMatch at(Account a, Duration shift) => findCode(all, generateCode(a, now.add(shift)), now).single;
    expect((at(github, Duration.zero).account.issuer, at(github, Duration.zero).onTime), ('GitHub', true));
    final late = at(github, const Duration(minutes: -3));
    expect((late.shift, late.onTime), (const Duration(minutes: -3), false));
    expect(at(all[1], const Duration(minutes: 4)).shift, const Duration(minutes: 4));
    expect(at(github, const Duration(seconds: -30)).onTime, isTrue);
    final code = generateCode(github, now);
    expect(findCode(all, ' ${code.substring(0, 3)} ${code.substring(3)}', now).single.account.issuer, 'GitHub');
    expect(findCode(all, generateCode(all[2], now).toLowerCase(), now).single.account.issuer, 'Steam');
    expect(findCode(all, generateCode(all[3].copyWith(counter: 8), now), now).single.account.issuer, 'Ngân hàng');
    expect(findCode(all, generateCode(github, now.add(const Duration(minutes: 20))), now), isEmpty);
    expect(findCode(all, '', now), isEmpty);
  });
}
