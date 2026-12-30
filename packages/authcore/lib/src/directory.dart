/// Dịch vụ hay dùng: tên miền để nhận ra trang web, và nơi bật xác thực hai lớp.
class Service {
  const Service(this.name, this.domains, this.setup, [this.aliases = const []]);
  final String name;

  /// Nơi dịch vụ hỏi mã. Chỉ khớp đúng tên miền, có hoặc không có `www.`; đầu `*.` mới gồm tên miền con.
  /// Tên miền mà người ngoài mở được trang con, như `wordpress.com` hay `sites.google.com`, không được
  /// dùng `*.`: trang giả sẽ được coi là thật.
  final List<String> domains;

  /// Trang cài đặt 2FA.
  final String setup;

  /// Tên khác mà mã QR của dịch vụ có thể mang.
  final List<String> aliases;

  bool ownsHost(String host) => domains.any((d) => d.startsWith('*.')
      ? host == d.substring(2) || host.endsWith(d.substring(1))
      : host == d || host == 'www.$d');

  /// [issuer] là tên trong mã QR, thường viết hoa hoặc thêm chữ tuỳ hứng: `GitHub`, `Amazon Web Services`.
  bool matches(String issuer) {
    final t = _plain(issuer);
    return t.isNotEmpty && (t == _plain(name) || aliases.any((a) => _plain(a) == t) || domains.contains(issuer.trim().toLowerCase()));
  }

  static Service? ofIssuer(String issuer) => services.where((s) => s.matches(issuer)).firstOrNull;
}

String _plain(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

/// Xếp theo tên.
const services = [
  Service('1Password', ['*.1password.com', '*.1password.eu', '*.1password.ca'], 'https://my.1password.com/profile'),
  Service('Adobe', ['account.adobe.com', 'auth.services.adobe.com'], 'https://account.adobe.com/security', ['Adobe ID']),
  Service('Amazon', ['amazon.com', 'amazon.co.uk', 'amazon.de', 'amazon.co.jp'], 'https://www.amazon.com/a/settings/approval'),
  Service('Atlassian', ['id.atlassian.com', 'trello.com'], 'https://id.atlassian.com/manage-profile/security/two-step-verification', ['Trello', 'Jira']),
  Service('AWS', ['aws.amazon.com', '*.signin.aws.amazon.com', '*.console.aws.amazon.com'], 'https://console.aws.amazon.com/iam/home#/security_credentials', ['Amazon Web Services']),
  Service('Binance', ['binance.com', 'accounts.binance.com'], 'https://www.binance.com/en/my/security', ['Binance.com']),
  Service('Bitbucket', ['bitbucket.org'], 'https://bitbucket.org/account/settings/two-step-verification/manage'),
  Service('Bitwarden', ['vault.bitwarden.com', 'vault.bitwarden.eu'], 'https://vault.bitwarden.com/#/settings/security/two-factor'),
  Service('Bybit', ['bybit.com'], 'https://www.bybit.com/user/accounts/security'),
  Service('Claude', ['claude.ai', 'platform.claude.com'], 'https://claude.ai/settings/account', ['Anthropic']),
  Service('Cloudflare', ['dash.cloudflare.com'], 'https://dash.cloudflare.com/profile/authentication'),
  Service('Coinbase', ['coinbase.com', 'accounts.coinbase.com', 'login.coinbase.com'], 'https://accounts.coinbase.com/security'),
  Service('DigitalOcean', ['cloud.digitalocean.com'], 'https://cloud.digitalocean.com/account/security'),
  Service('Discord', ['discord.com'], 'https://discord.com/channels/@me'),
  Service('Docker', ['app.docker.com', 'login.docker.com', 'hub.docker.com'], 'https://app.docker.com/settings', ['Docker Hub']),
  Service('Dropbox', ['dropbox.com'], 'https://www.dropbox.com/account/security'),
  Service('Epic Games', ['epicgames.com'], 'https://www.epicgames.com/account/password'),
  Service('Facebook', ['facebook.com', 'accountscenter.facebook.com', 'm.facebook.com', 'business.facebook.com'], 'https://accountscenter.facebook.com/password_and_security/two_factor'),
  Service('Figma', ['figma.com'], 'https://www.figma.com/settings'),
  Service('GitHub', ['github.com'], 'https://github.com/settings/security'),
  Service('GitLab', ['gitlab.com'], 'https://gitlab.com/-/profile/two_factor_auth', ['gitlab.com']),
  Service('GoDaddy', ['sso.godaddy.com', 'account.godaddy.com'], 'https://account.godaddy.com/security'),
  Service('Google', ['accounts.google.com', 'myaccount.google.com', 'accounts.youtube.com'], 'https://myaccount.google.com/signinoptions/twosv', ['Gmail', 'YouTube']),
  Service('Heroku', ['id.heroku.com', 'dashboard.heroku.com'], 'https://dashboard.heroku.com/account'),
  Service('Hetzner', ['accounts.hetzner.com', 'robot.hetzner.com', 'console.hetzner.com'], 'https://accounts.hetzner.com/tfa'),
  Service('HiTechCloud', ['hitechcloud.vn', 'my.hitechcloud.vn'], 'https://my.hitechcloud.vn', ['HiTechCloud VN']),
  Service('Instagram', ['instagram.com', 'accountscenter.instagram.com'], 'https://accountscenter.instagram.com/password_and_security/two_factor'),
  Service('Kraken', ['kraken.com', 'id.kraken.com'], 'https://www.kraken.com/u/security'),
  Service('LastPass', ['lastpass.com'], 'https://lastpass.com/?ac=1'),
  Service('LinkedIn', ['linkedin.com'], 'https://www.linkedin.com/mypreferences/d/two-factor-authentication'),
  Service('Mailchimp', ['login.mailchimp.com', 'admin.mailchimp.com'], 'https://admin.mailchimp.com/account/security/'),
  Service('Microsoft', ['login.live.com', 'account.live.com', 'account.microsoft.com', 'login.microsoftonline.com', 'login.microsoft.com', 'mysignins.microsoft.com'], 'https://account.microsoft.com/security', ['Microsoft account', 'Outlook']),
  Service('Namecheap', ['namecheap.com', 'ap.www.namecheap.com'], 'https://ap.www.namecheap.com/settings/security'),
  Service('Netlify', ['app.netlify.com'], 'https://app.netlify.com/user/security'),
  Service('Nintendo', ['accounts.nintendo.com'], 'https://accounts.nintendo.com', ['Nintendo Account']),
  Service('Notion', ['app.notion.com', 'notion.so', 'notion.com'], 'https://www.notion.so/my-account'),
  Service('npm', ['npmjs.com'], 'https://www.npmjs.com/settings/~/profile', ['npmjs', 'npmjs.com']),
  Service('OKX', ['okx.com'], 'https://www.okx.com/account/security'),
  Service('OpenAI', ['auth.openai.com', 'platform.openai.com', 'chatgpt.com'], 'https://chatgpt.com/#settings/Security', ['ChatGPT']),
  Service('OVH', ['*.ovh.com', '*.ovhcloud.com'], 'https://www.ovh.com/manager/#/dedicated/useraccount/security', ['OVHcloud']),
  Service('PayPal', ['paypal.com'], 'https://www.paypal.com/myaccount/security/'),
  Service('PlayStation', ['*.account.sony.com', 'playstation.com'], 'https://www.playstation.com/acct/security', ['PlayStation Network', 'PSN']),
  Service('Proton', ['account.proton.me', 'account.protonvpn.com', 'mail.proton.me'], 'https://account.proton.me/u/0/mail/account-password', ['ProtonMail', 'Proton Mail', 'Proton VPN']),
  Service('PyPI', ['pypi.org'], 'https://pypi.org/manage/account/#two-factor', ['pypi.org']),
  Service('Reddit', ['reddit.com'], 'https://www.reddit.com/settings/account'),
  Service('Roblox', ['roblox.com'], 'https://www.roblox.com/my/account#!/security'),
  Service('Shopify', ['accounts.shopify.com', 'admin.shopify.com'], 'https://accounts.shopify.com/account'),
  Service('Slack', ['*.slack.com'], 'https://my.slack.com/account/settings'),
  Service('Snapchat', ['accounts.snapchat.com'], 'https://accounts.snapchat.com/accounts/welcome'),
  Service('Steam', ['store.steampowered.com', 'steamcommunity.com', 'login.steampowered.com', 'help.steampowered.com'], 'https://store.steampowered.com/twofactor/manage'),
  Service('Stripe', ['dashboard.stripe.com'], 'https://dashboard.stripe.com/settings/user'),
  Service('Tailscale', ['login.tailscale.com'], 'https://login.tailscale.com/admin'),
  Service('TikTok', ['tiktok.com'], 'https://www.tiktok.com/setting'),
  Service('Twitch', ['twitch.tv'], 'https://www.twitch.tv/settings/security'),
  Service('Ubisoft', ['account.ubisoft.com', 'connect.ubisoft.com', 'ubisoft.com'], 'https://account.ubisoft.com/security-settings'),
  Service('Vercel', ['vercel.com'], 'https://vercel.com/account/settings/authentication'),
  Service('Vultr', ['my.vultr.com'], 'https://my.vultr.com/settings/#settingstwofactorauthentication'),
  Service('WhatsApp', ['web.whatsapp.com'], 'https://faq.whatsapp.com/1920866721452534'),
  Service('Wise', ['wise.com'], 'https://wise.com/settings/security'),
  Service('WordPress', ['wordpress.com'], 'https://wordpress.com/me/security/two-step', ['WordPress.com']),
  Service('X', ['x.com', 'twitter.com'], 'https://x.com/settings/account/login_verification', ['Twitter']),
  Service('Yahoo', ['login.yahoo.com'], 'https://login.yahoo.com/myaccount/security/'),
  Service('Zalo', ['chat.zalo.me', 'id.zalo.me'], 'https://chat.zalo.me'),
  Service('Zoho', ['accounts.zoho.com'], 'https://accounts.zoho.com/home#multiTFA/modes'),
  Service('Zoom', ['zoom.us', 'zoom.com'], 'https://zoom.us/profile'),
];
