import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'health.dart' show foldText;

/// Điều làm một mật khẩu dễ đoán, để giải thích bằng lời.
enum PasswordFlaw { short, common, sequence, keyboard, repeated, date, onlyDigits }

/// Thời gian đoán ra khi kẻ gian lấy được bản băm của mật khẩu và dò trên máy mạnh.
enum CrackTime { instant, hours, months, years, centuries }

class PasswordReport {
  const PasswordReport(this.bits, this.flaws);

  /// Số lần đoán cần thiết, tính theo luỹ thừa của 2.
  final double bits;
  final Set<PasswordFlaw> flaws;

  /// Dò 10 tỉ lần mỗi giây, trung bình trúng ở nửa chặng.
  CrackTime get crackTime {
    final seconds = pow(2, min(bits, 200) - 1) / 1e10;
    return switch (seconds) {
      < 60 => CrackTime.instant,
      < 86400 * 7 => CrackTime.hours,
      < 86400 * 365 => CrackTime.months,
      < 86400 * 365 * 100 => CrackTime.years,
      _ => CrackTime.centuries,
    };
  }
}

/// Từ hay gặp nhất trong các đợt lộ mật khẩu, thêm từ người Việt hay đặt. Xếp theo độ phổ biến.
const _words = [
  'password', 'qwerty', 'admin', 'welcome', 'iloveyou', 'letmein', 'monkey', 'dragon', 'football', 'baseball', 'master', 'login', 'princess', 'sunshine', //
  'shadow', 'superman', 'batman', 'hello', 'freedom', 'whatever', 'trustno', 'michael', 'jordan', 'hunter', 'killer', 'soccer', 'charlie', 'andrew', 'daniel',
  'jessica', 'thomas', 'pepper', 'ginger', 'summer', 'winter', 'spring', 'autumn', 'google', 'facebook', 'computer', 'internet', 'samsung', 'secret', 'access',
  'root', 'user', 'test', 'guest', 'default', 'changeme', 'pass', 'passwd', 'love', 'baby', 'angel', 'flower', 'cookie', 'chocolate', 'liverpool', 'chelsea',
  'arsenal', 'pokemon', 'naruto', 'starwars', 'minecraft', 'anhyeuem', 'emyeuanh', 'yeuem', 'yeuanh', 'matkhau', 'khongbiet', 'khongco', 'vietnam', 'hanoi',
  'saigon', 'hochiminh', 'danang', 'haiphong', 'nguyen', 'tran', 'pham', 'hoang', 'huynh', 'phan', 'dang', 'minh', 'tuan', 'hung', 'dung', 'linh', 'trang', 'huong',
  'thao', 'ngoc', 'phuong', 'thanh', 'quang', 'long', 'nam', 'anh', 'lan', 'mai', 'gia', 'dinh', 'giadinh', 'concho', 'conmeo', 'congty', 'taikhoan', 'zalo',
];
const _rows = ['qwertyuiop', 'asdfghjkl', 'zxcvbnm', '1234567890', '1qaz2wsx3edc4rfv5tgb', 'qazwsxedcrfvtgb'];
const _leet = {'0': 'o', '1': 'i', '3': 'e', '4': 'a', '5': 's', '7': 't', '@': 'a', r'$': 's', '!': 'i'};

/// Ước lượng độ mạnh ngay trên máy: chia mật khẩu thành những đoạn dễ đoán nhất rồi cộng lại.
PasswordReport estimatePassword(String password) {
  final n = min(password.length, 128), text = password.substring(0, n), low = text.toLowerCase();
  if (n == 0) return const PasswordReport(0, {});
  final leet = low.split('').map((c) => _leet[c] ?? c).join(), plain = foldText(low);
  final pool = [
    if (RegExp('[a-z]').hasMatch(text)) 26,
    if (RegExp('[A-Z]').hasMatch(text)) 26,
    if (RegExp('[0-9]').hasMatch(text)) 10,
    if (RegExp(r'[^a-zA-Z0-9]').hasMatch(text)) 33,
  ].fold(0, (a, b) => a + b);
  final each = log(pool) / ln2;

  // Quy hoạch động: best[i] là số bit nhỏ nhất để đoán ra i ký tự đầu, from[i] là đoạn cuối đã dùng.
  final best = List.filled(n + 1, double.infinity)..[0] = 0;
  final from = List<(int, PasswordFlaw?)>.filled(n + 1, (0, null));
  void offer(int start, int end, double bits, PasswordFlaw? flaw) {
    if (best[start] + bits >= best[end]) return;
    best[end] = best[start] + bits;
    from[end] = (start, flaw);
  }

  double lg(num x) => log(x) / ln2;
  final alphabet = RegExp('[a-z0-9]');
  for (var i = 0; i < n; i++) {
    offer(i, i + 1, each, null);
    for (final (rank, w) in _words.indexed) {
      for (final s in {low, leet, plain}) {
        if (!s.startsWith(w, i)) continue;
        // Viết hoa hay thay chữ bằng số chỉ thêm rất ít công đoán.
        final twisted = text.substring(i, i + w.length) != w;
        offer(i, i + w.length, lg(rank + 2) + (twisted ? 2 : 0) + 1, PasswordFlaw.common);
      }
    }
    // Dãy tăng hoặc giảm đều, và ký tự lặp.
    for (final step in [1, -1, 0]) {
      var j = i + 1;
      while (j < n && low.codeUnitAt(j) - low.codeUnitAt(j - 1) == step && (step == 0 || alphabet.hasMatch(low[j]) && alphabet.hasMatch(low[j - 1]))) {
        j++;
        if (j - i >= 3) offer(i, j, (step == 0 ? each : 4) + lg(j - i), step == 0 ? PasswordFlaw.repeated : PasswordFlaw.sequence);
      }
    }
    // Đoạn liền trước lặp lại: `abcabc`.
    for (var len = 2; i + 2 * len <= n; len++) {
      if (low.substring(i, i + len) == low.substring(i + len, i + 2 * len)) offer(i + len, i + 2 * len, 1, PasswordFlaw.repeated);
    }
    for (final row in _rows) {
      for (final r in [row, row.split('').reversed.join()]) {
        final at = r.indexOf(low[i]);
        if (at < 0) continue;
        var j = 0;
        while (i + j < n && at + j < r.length && r[at + j] == low[i + j]) {
          j++;
        }
        for (var k = 4; k <= j; k++) {
          offer(i, i + k, 6 + lg(k), PasswordFlaw.keyboard);
        }
      }
    }
    if (RegExp(r'(19[3-9]\d|20[0-3]\d)').matchAsPrefix(text, i) != null) offer(i, i + 4, 6.5, PasswordFlaw.date);
    if (RegExp(r'(0[1-9]|[12]\d|3[01])(0[1-9]|1[0-2])((19|20)\d\d|\d\d)?').matchAsPrefix(text, i) case final m?) {
      offer(i, m.end, m[3] == null ? 8.6 : 15, PasswordFlaw.date);
    }
  }
  final flaws = <PasswordFlaw>{};
  for (var i = n; i > 0; i = from[i].$1) {
    if (from[i].$2 case final f?) flaws.add(f);
  }
  if (n < 12) flaws.add(PasswordFlaw.short);
  if (RegExp(r'^\d+$').hasMatch(text)) flaws.add(PasswordFlaw.onlyDigits);
  return PasswordReport(best[n], flaws);
}

/// Số lần [password] xuất hiện trong các vụ lộ dữ liệu mà Have I Been Pwned thu thập, 0 là chưa thấy.
///
/// Chỉ 5 ký tự đầu của bản băm SHA-1 rời khỏi máy. Máy chủ trả về vài trăm phần đuôi có cùng 5 ký tự ấy
/// (thêm dòng giả để kích thước câu trả lời cũng không nói lên gì) và việc so khớp diễn ra ở đây.
Future<int> breachCount(http.Client client, String password) async {
  final hash = '${sha1.convert(utf8.encode(password))}'.toUpperCase(), tail = hash.substring(5);
  final r = await client.get(Uri.parse('https://api.pwnedpasswords.com/range/${hash.substring(0, 5)}'),
      headers: const {'add-padding': 'true'}).timeout(const Duration(seconds: 12));
  if (r.statusCode != 200) throw http.ClientException('HTTP ${r.statusCode}');
  for (final line in const LineSplitter().convert(r.body)) {
    if (line.startsWith('$tail:')) return int.tryParse(line.substring(tail.length + 1).trim()) ?? 0;
  }
  return 0;
}
