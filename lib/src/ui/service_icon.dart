import 'package:flutter/material.dart';
import 'package:simple_icons/simple_icons.dart';

import '../platform/icon_image.dart';

/// Biểu tượng dịch vụ. Khoá là tên viết liền, chữ thường; so khớp với đầu hoặc cả từ trong tên.
const serviceIcons = <String, (IconData, Color)>{
  'google': (SimpleIcons.google, Color(0xFF4285F4)),
  'github': (SimpleIcons.github, Color(0xFF181717)),
  'gitlab': (SimpleIcons.gitlab, Color(0xFFFC6D26)),
  'facebook': (SimpleIcons.facebook, Color(0xFF0866FF)),
  'instagram': (SimpleIcons.instagram, Color(0xFFE4405F)),
  'twitter': (SimpleIcons.x, Color(0xFF000000)),
  'discord': (SimpleIcons.discord, Color(0xFF5865F2)),
  'steam': (SimpleIcons.steam, Color(0xFF171A21)),
  'dropbox': (SimpleIcons.dropbox, Color(0xFF0061FF)),
  'bitwarden': (SimpleIcons.bitwarden, Color(0xFF175DDC)),
  'proton': (SimpleIcons.proton, Color(0xFF6D4AFF)),
  'cloudflare': (SimpleIcons.cloudflare, Color(0xFFF38020)),
  'digitalocean': (SimpleIcons.digitalocean, Color(0xFF0080FF)),
  'docker': (SimpleIcons.docker, Color(0xFF2496ED)),
  'npm': (SimpleIcons.npm, Color(0xFFCB3837)),
  'pypi': (SimpleIcons.pypi, Color(0xFF3775A9)),
  'paypal': (SimpleIcons.paypal, Color(0xFF003087)),
  'stripe': (SimpleIcons.stripe, Color(0xFF635BFF)),
  'binance': (SimpleIcons.binance, Color(0xFFD9A300)),
  'coinbase': (SimpleIcons.coinbase, Color(0xFF0052FF)),
  'okx': (SimpleIcons.okx, Color(0xFF000000)),
  'kucoin': (SimpleIcons.kucoin, Color(0xFF01BC8D)),
  'reddit': (SimpleIcons.reddit, Color(0xFFFF4500)),
  'twitch': (SimpleIcons.twitch, Color(0xFF9146FF)),
  'telegram': (SimpleIcons.telegram, Color(0xFF26A5E4)),
  'whatsapp': (SimpleIcons.whatsapp, Color(0xFF25D366)),
  'zalo': (SimpleIcons.zalo, Color(0xFF0068FF)),
  'tiktok': (SimpleIcons.tiktok, Color(0xFF000000)),
  'snapchat': (SimpleIcons.snapchat, Color(0xFFC9C600)),
  'pinterest': (SimpleIcons.pinterest, Color(0xFFBD081C)),
  'apple': (SimpleIcons.apple, Color(0xFF000000)),
  'atlassian': (SimpleIcons.atlassian, Color(0xFF0052CC)),
  'bitbucket': (SimpleIcons.bitbucket, Color(0xFF0052CC)),
  'trello': (SimpleIcons.trello, Color(0xFF0052CC)),
  'wordpress': (SimpleIcons.wordpress, Color(0xFF21759B)),
  'shopify': (SimpleIcons.shopify, Color(0xFF7AB55C)),
  'notion': (SimpleIcons.notion, Color(0xFF000000)),
  'figma': (SimpleIcons.figma, Color(0xFFF24E1E)),
  'zoom': (SimpleIcons.zoom, Color(0xFF0B5CFF)),
  'okta': (SimpleIcons.okta, Color(0xFF007DC1)),
  'auth0': (SimpleIcons.auth0, Color(0xFFEB5424)),
  'epicgames': (SimpleIcons.epicgames, Color(0xFF313131)),
  'playstation': (SimpleIcons.playstation, Color(0xFF0070D1)),
  'ubisoft': (SimpleIcons.ubisoft, Color(0xFF000000)),
  'roblox': (SimpleIcons.roblox, Color(0xFF000000)),
  'riotgames': (SimpleIcons.riotgames, Color(0xFFEB0029)),
  'namecheap': (SimpleIcons.namecheap, Color(0xFFDE3723)),
  'godaddy': (SimpleIcons.godaddy, Color(0xFF1BDBDB)),
  'ovh': (SimpleIcons.ovh, Color(0xFF123F6D)),
  'hetzner': (SimpleIcons.hetzner, Color(0xFFD50C2D)),
  'vultr': (SimpleIcons.vultr, Color(0xFF007BFC)),
  'netflix': (SimpleIcons.netflix, Color(0xFFE50914)),
  'tailscale': (SimpleIcons.tailscale, Color(0xFF242424)),
  'nextcloud': (SimpleIcons.nextcloud, Color(0xFF0082C9)),
  'synology': (SimpleIcons.synology, Color(0xFF000000)),
  'mega': (SimpleIcons.mega, Color(0xFFD9272E)),
  'evernote': (SimpleIcons.evernote, Color(0xFF00A82D)),
  'zoho': (SimpleIcons.zoho, Color(0xFFE42527)),
  'hubspot': (SimpleIcons.hubspot, Color(0xFFFF7A59)),
  'mailchimp': (SimpleIcons.mailchimp, Color(0xFFC9A200)),
  'wise': (SimpleIcons.wise, Color(0xFF163300)),
  'revolut': (SimpleIcons.revolut, Color(0xFF191C1F)),
  'vercel': (SimpleIcons.vercel, Color(0xFF000000)),
  'netlify': (SimpleIcons.netlify, Color(0xFF00AD9F)),
  'mongodb': (SimpleIcons.mongodb, Color(0xFF47A248)),
  'cisco': (SimpleIcons.cisco, Color(0xFF1BA0D7)),
  'lastpass': (SimpleIcons.lastpass, Color(0xFFD32D27)),
  'nordvpn': (SimpleIcons.nordvpn, Color(0xFF4687FF)),
  'anthropic': (SimpleIcons.anthropic, Color(0xFF191919)),
  'claude': (SimpleIcons.claude, Color(0xFFD97757)),
  'huawei': (SimpleIcons.huawei, Color(0xFFFF0000)),
  'xiaomi': (SimpleIcons.xiaomi, Color(0xFFFF6900)),
  'samsung': (SimpleIcons.samsung, Color(0xFF1428A0)),
  'wechat': (SimpleIcons.wechat, Color(0xFF07C160)),
  'alipay': (SimpleIcons.alipay, Color(0xFF1677FF)),
  'sentry': (SimpleIcons.sentry, Color(0xFF362D59)),
  'grafana': (SimpleIcons.grafana, Color(0xFFF46800)),
  'proxmox': (SimpleIcons.proxmox, Color(0xFFE57000)),
  'cpanel': (SimpleIcons.cpanel, Color(0xFFFF6C2C)),
  'plesk': (SimpleIcons.plesk, Color(0xFF52BBE6)),
};

const _aliases = {'x': 'twitter', 'youtube': 'google', 'gmail': 'google', 'icloud': 'apple', 'meta': 'facebook', 'jira': 'atlassian'};

/// Dịch vụ trong hệ sinh thái HiTechCloud dùng biểu tượng của hãng.
bool isHiTechCloud(String text) => RegExp(r'hi-?tech ?cloud|vmonitor', caseSensitive: false).hasMatch(text);

/// Đoán biểu tượng theo tên dịch vụ. Trả về khoá trong [serviceIcons], hoặc null.
String? guessIcon(String issuer) {
  final words = issuer.toLowerCase().split(RegExp(r'[^a-z0-9]+')).where((w) => w.isNotEmpty).toList();
  for (final w in [words.join(), ...words]) {
    final k = _aliases[w] ?? w;
    if (serviceIcons.containsKey(k)) return k;
  }
  return null;
}

/// Bảng màu cho dịch vụ không có biểu tượng, đủ đậm để chữ trắng đọc rõ.
const _palette = [
  Color(0xFF0B5CD6), Color(0xFF0F766E), Color(0xFF7C3AED), Color(0xFFB4325A),
  Color(0xFFB45309), Color(0xFF15803D), Color(0xFF4F46E5), Color(0xFF0E7490),
];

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
    final entry = own || icon == 'letter' ? null : serviceIcons[icon ?? guessIcon(issuer)];
    final Widget child;
    final Color background;
    if (own) {
      background = dark ? const Color(0xFFF1F6FF) : const Color(0xFFEAF2FF);
      child = Image.asset('assets/mark.png', width: size * .7, height: size * .7, filterQuality: FilterQuality.medium);
    } else if (entry != null) {
      final (data, color) = entry;
      // Biểu tượng màu tối chìm trên nền tối nên đổi sang trắng.
      final ink = dark && color.computeLuminance() < .12 ? Colors.white : color;
      background = ink.withValues(alpha: dark ? .18 : .10);
      child = Icon(data, size: size * .52, color: ink);
    } else {
      background = _palette[issuer.toLowerCase().codeUnits.fold(0, (h, c) => (h * 31 + c) & 0xFFFF) % _palette.length];
      final t = issuer.trim();
      child = Text(t.isEmpty ? '?' : t.characters.first.toUpperCase(),
          style: TextStyle(color: Colors.white, fontSize: size * .42, fontWeight: FontWeight.w600));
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
