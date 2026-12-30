import 'package:authcore/authcore.dart' show foldText;
import 'package:flutter/material.dart';

import '../platform/icon_image.dart';
import 'service_icons.dart';

export 'service_icons.dart';

/// Dịch vụ trong hệ sinh thái HiTechCloud dùng biểu tượng của hãng.
bool isHiTechCloud(String text) => RegExp(r'hi-?tech ?cloud|vmonitor', caseSensitive: false).hasMatch(text);

/// Tên hãng cũng là từ thường gặp, hoặc quá ngắn. Chỉ nhận khi đó là cả tên, không nhận khi lẫn trong tên khác:
/// "Apple ID" là Apple, còn "Apple Tree Cafe" thì không.
const _common = {
  'addy', 'apple', 'audible', 'azure', 'booking', 'box', 'buffer', 'bunny', 'cake', 'canvas', 'chase', 'chess', 'cmc', 'confluence', 'cursor', //
  'dell', 'ea', 'elastic', 'element', 'expo', 'fb', 'flutter', 'framer', 'gate', 'ghost', 'grab', 'gusto', 'hp', 'inet', 'intel', 'intercom',
  'keeper', 'kick', 'ledger', 'lg', 'line', 'linear', 'make', 'matrix', 'medium', 'mega', 'messenger', 'meta', 'monday', 'nike', 'notion', 'oracle',
  'origin', 'paddle', 'pia', 'plex', 'qq', 'railway', 'render', 'replicate', 'resend', 'ring', 'rumble', 'sanity', 'sapo', 'sentry', 'signal',
  'sketch', 'square', 'target', 'tenten', 'tether', 'threads', 'tidal', 'tiki', 'timo', 'tinder', 'ton', 'tor', 'ui', 'unity', 'ups', 'visa', 'vivo',
  'vk', 'wasabi', 'wise', 'x', 'zing', 'zoom',
};

/// Từ đi kèm không nói lên đó là dịch vụ nào.
const _filler = {
  'account', 'accounts', 'id', 'login', 'signin', 'sso', 'auth', 'app', 'com', 'net', 'org', 'io', 'vn', 'co', 'inc', 'ltd', 'llc', 'www', 'my', 'the', 'admin', 'portal', //
  'console', 'dashboard', 'cloud', 'mail', 'email', 'security', '2fa', 'mfa', 'otp', 'totp', 'web', 'online', 'business', 'pro', 'team', 'personal', 'work', 'support', 'user', 'bank',
  'tai', 'khoan', 'ngan', 'hang', 'dang', 'nhap', 'ca', 'nhan', 'cong', 'viec', 'cua', 'toi', 'vi',
};

/// Đoán biểu tượng theo tên dịch vụ. Trả về khoá trong [serviceIcons], hoặc null.
String? guessIcon(String issuer) {
  String? find(String w) => serviceIcons.containsKey(w) ? w : serviceAliases[w];
  final text = foldText(issuer.trim());
  // Tên miền: phần ngay trước đuôi là tên hãng, `sso.godaddy.com` hay `vietcombank.com.vn`.
  if (RegExp(r'^([a-z0-9\-]+\.)+[a-z]{2,}$').hasMatch(text)) {
    final parts = text.split('.')..removeLast();
    if (parts.length > 1 && const {'com', 'co', 'net', 'org', 'gov', 'edu'}.contains(parts.last)) parts.removeLast();
    return find(parts.last.replaceAll('-', '')) ?? find(text.replaceAll(RegExp(r'[^a-z0-9]'), ''));
  }
  final words = text.split(RegExp(r'[^a-z0-9]+')).where((w) => w.isNotEmpty).toList();
  if (find(words.join()) case final k?) return k;
  final telling = [for (final w in words) if (!_filler.contains(w)) w];
  if (find(telling.join()) case final k?) return k;
  // "Notion (nhóm An)", "Wise: tiết kiệm": phần trước dấu ngăn cách là tên hãng.
  final head = text.split(RegExp(r'\s+[-–|·]\s+|\s*[(:\[/]')).first;
  if (head.length < text.length) {
    if (find(head.replaceAll(RegExp(r'[^a-z0-9]'), '')) case final k?) return k;
  }
  // Tên nhiều từ nằm trong tên dài hơn: "Riot Games của An".
  for (final n in [3, 2]) {
    for (var i = 0; i + n <= words.length; i++) {
      if (find(words.sublist(i, i + n).join()) case final k?) return k;
    }
  }
  for (final w in telling) {
    if (_common.contains(w)) continue;
    if (find(w) case final k? when w.length > 2) return k;
  }
  return null;
}

/// Bảng màu cho dịch vụ không có biểu tượng, đủ đậm để chữ trắng đọc rõ.
const letterPalette = [
  Color(0xFF0B5CD6), Color(0xFF0F766E), Color(0xFF7C3AED), Color(0xFFB4325A), //
  Color(0xFFB45309), Color(0xFF15803D), Color(0xFF4F46E5), Color(0xFF0E7490),
];

/// Hai chữ đại diện cho tên không có biểu tượng: chữ đầu của hai từ đầu, hoặc hai chữ đầu của tên một từ.
/// Nhờ vậy "Mạng nội bộ" và "Máy chủ" không cùng hiện một chữ M.
String iconLetters(String name) {
  final words = name.split(RegExp(r'[\s\-_.:/@()]+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return '?';
  final first = words.first.characters;
  return words.length > 1
      ? '${first.first}${words[1].characters.first}'.toUpperCase()
      : first.length > 1
          ? '${first.first.toUpperCase()}${first.elementAt(1).toLowerCase()}'
          : first.first.toUpperCase();
}

/// Tỉ số tương phản theo WCAG.
double contrast(Color a, Color b) {
  final x = a.computeLuminance() + .05, y = b.computeLuminance() + .05;
  return x > y ? x / y : y / x;
}

/// Màu hãng, chỉnh sáng tối vừa đủ để hình nổi trên [surface]. Màu đã rõ thì giữ nguyên.
Color readableInk(Color brand, Color surface) {
  final dark = surface.computeLuminance() < .18, hsl = HSLColor.fromColor(brand);
  // Đen, xám đậm trên nền tối: đổi hẳn sang trắng, vì tăng sáng chỉ ra màu xám đục.
  if (dark && brand.computeLuminance() < .05 && hsl.saturation < .45) return Colors.white;
  var ink = brand, light = hsl.lightness;
  while (contrast(ink, surface) < 3.2 && (dark ? light < 1 : light > 0)) {
    light += dark ? .02 : -.02;
    ink = hsl.withLightness(light.clamp(0, 1)).toColor();
  }
  return ink;
}

class ServiceIcon extends StatelessWidget {
  const ServiceIcon({super.key, required this.issuer, this.icon, this.size = 42});
  final String issuer;
  final String? icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final picture = iconBytes(icon);
    if (picture == null) return _drawn(context);
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size * .3),
        child: Image.memory(picture,
            width: size, height: size, fit: BoxFit.cover, gaplessPlayback: true, errorBuilder: (context, _, _) => _drawn(context)),
      ),
    );
  }

  Widget _drawn(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final own = icon == 'hitechcloud' || (icon == null && isHiTechCloud(issuer));
    final mark = own || icon == 'letter' ? null : serviceIcons[icon ?? guessIcon(issuer)];
    final Widget child;
    final Color background;
    Widget letters(String text) => Padding(
          padding: EdgeInsets.symmetric(horizontal: size * .1),
          child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(text,
                  // Cỡ chữ đi theo cỡ biểu tượng, không theo cỡ chữ hệ thống, để không tràn ô.
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(color: Colors.white, fontSize: size * .38, height: 1.1, fontWeight: FontWeight.w700))),
        );
    if (own) {
      background = dark ? const Color(0xFFF1F6FF) : const Color(0xFFEAF2FF);
      child = Image.asset('assets/mark.png', width: size * .7, height: size * .7, filterQuality: FilterQuality.medium);
    } else if (mark?.icon case final data?) {
      final surface = Theme.of(context).colorScheme.surfaceContainerLow, ink = readableInk(mark!.color, surface);
      background = Color.alphaBlend(ink.withValues(alpha: dark ? .16 : .10), surface);
      child = Icon(data, size: size * .52, color: readableInk(ink, background));
    } else if (mark != null) {
      background = mark.color;
      child = letters(mark.text!);
    } else {
      background = letterPalette[issuer.toLowerCase().codeUnits.fold(0, (h, c) => (h * 31 + c) & 0xFFFF) % letterPalette.length];
      child = letters(iconLetters(issuer));
    }
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(size * .3)),
        child: child,
      ),
    );
  }
}
