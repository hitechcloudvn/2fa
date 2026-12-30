import 'dart:async';
import 'dart:io';

import 'package:app_links/app_links.dart';
import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';
import 'data/backup.dart';
import 'data/browser.dart';
import 'data/elapsed.dart';
import 'data/quick.dart';
import 'data/settings.dart';
import 'data/sync.dart';
import 'data/vault.dart';
import 'platform/bridge.dart';
import 'platform/device.dart';
import 'ui/account_card.dart';
import 'ui/add_flow.dart';
import 'ui/browser_page.dart';
import 'ui/common.dart';
import 'ui/gate_pages.dart';
import 'ui/home_page.dart';
import 'ui/core_messages.dart';
import 'ui/languages.dart';
import 'ui/nfc_sheet.dart';
import 'ui/password_page.dart';
import 'ui/theme.dart';

class AuthenticatorApp extends StatefulWidget {
  const AuthenticatorApp({super.key, required this.device, required this.vault, required this.settings, this.links});
  final Device device;
  final Vault vault;
  final Settings settings;

  /// Liên kết `otpauth://` mở từ ứng dụng khác.
  final Stream<Uri>? links;

  /// Windows và Linux đưa liên kết vào tham số dòng lệnh [args]; ứng dụng đang chạy sẵn thì nhận qua [Bridge.listen].
  static Stream<Uri>? systemLinks(List<String> args) {
    if (Platform.isWindows || Platform.isLinux) {
      return Stream.fromIterable([for (final a in args) if (a.startsWith(RegExp('otpauth|hitechcloud-2fa://'))) ?Uri.tryParse(a)]);
    }
    return Platform.isAndroid || Platform.isIOS || Platform.isMacOS ? AppLinks().uriLinkStream : null;
  }

  @override
  State<AuthenticatorApp> createState() => _AuthenticatorAppState();
}

class _AuthenticatorAppState extends State<AuthenticatorApp> with WidgetsBindingObserver {
  final _navigator = GlobalKey<NavigatorState>();
  late final SyncService _sync = SyncService(widget.vault);
  late final BackupService _backup = BackupService(widget.vault, widget.settings);
  late final BrowserService _browser = BrowserService(widget.vault, widget.settings)
    ..onUsed = _used
    ..onFound = ((text) {
      _pendingLink = Uri.tryParse(text);
      unawaited(Bridge.showWindow());
      _openPendingLink();
    })
    ..onAsk = (browser, account, site) async {
      // Đang nằm ở khay thì phải hiện lên, không ai thấy câu hỏi là coi như từ chối.
      await Bridge.showWindow();
      final context = _navigator.currentContext;
      return context != null && context.mounted && await askToSend(context, browser, account, site);
    };
  late final QuickAccess _quick = QuickAccess(widget.vault, widget.settings);
  StreamSubscription<Uri>? _links;
  Uri? _pendingLink;

  /// Có ảnh vừa chia sẻ sang đang chờ mở khoá.
  bool _shared = false;
  Timer? _idle;
  Elapsed? _away;
  Timer? _awayTimer;
  Elapsed _lastInput = Elapsed();
  bool _covered = false;
  bool? _secure;
  Object? _tray;
  VaultStatus? _status;

  Vault get _vault => widget.vault;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.settings.addListener(_applySettings);
    _vault.addListener(_onVault);
    _applySettings();
    // Khởi tạo sớm để chúng kịp nghe sự kiện mở khoá.
    _sync;
    _backup;
    _browser;
    _quick;
    _status = _vault.status;
    _links = widget.links?.listen(_open);
    if (hasTray || hasHomeShortcuts) Bridge.listen(_onSystem);
    if (Platform.isAndroid) _onSystem('shared', '');
    if (Platform.isIOS) unawaited(_takeLink());
    if (isDesktop) HardwareKeyboard.instance.addHandler(_onKey);
    if (isDesktop) _idle = Timer.periodic(const Duration(seconds: 5), (_) => _checkIdle());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.settings.removeListener(_applySettings);
    _vault.removeListener(_onVault);
    _links?.cancel();
    HardwareKeyboard.instance.removeHandler(_onKey);
    _idle?.cancel();
    _awayTimer?.cancel();
    _quick.dispose();
    _browser.dispose();
    _backup.dispose();
    _sync.dispose();
    super.dispose();
  }

  /// Lối tắt mở ứng dụng từ đầu thì tới trước khi có ai nghe.
  Future<void> _takeLink() async {
    try {
      if (await Bridge.takeLink() case final link?) _onSystem('link', link);
    } on MissingPluginException {
      // Môi trường kiểm thử không có phần mã gốc.
    }
  }

  /// Chép mã của một tài khoản chọn ở khay, không mở cửa sổ.
  Future<void> _copyFromTray(String id) async {
    final a = _find(id), context = _navigator.currentContext;
    if (a == null || context == null) return;
    _used();
    final notice = context.l10n.quickCopied(a.title);
    await takeCode(widget.settings, _vault, a);
    await Bridge.notice(notice);
  }

  Account? _find(String? id) =>
      _vault.status == VaultStatus.unlocked ? _vault.accounts.where((a) => a.id == id && !a.hidden).firstOrNull : null;

  /// Mở một địa chỉ. Đang khoá thì chờ tới khi mở khoá, trừ lệnh khoá.
  void _open(Uri? link) {
    if (link?.scheme == 'hitechcloud-2fa' && link?.host == 'lock') {
      if (_vault.status == VaultStatus.unlocked) unawaited(_vault.lock());
      if (Platform.isAndroid) unawaited(Bridge.minimize());
      return;
    }
    _pendingLink = link;
    _openPendingLink();
  }

  /// Việc phần gốc báo sang, xem [Bridge.listen].
  void _onSystem(String event, String text) {
    switch (event) {
      case 'search':
        if (_vault.status != VaultStatus.unlocked) return;
        _navigator.currentState?.popUntil((r) => r.isFirst);
        searchRequests.value++;
      case 'lock':
        unawaited(_vault.lock());
      case 'away':
        if (widget.settings.lockWithSystem) unawaited(_vault.lock());
      case 'copy':
        unawaited(_copyFromTray(text));
      case 'shared':
        _shared = true;
        _openPendingLink();
      case 'link':
        _open(Uri.tryParse(text));
    }
  }

  /// Trình duyệt vừa lấy mã: người dùng vẫn ngồi ở máy, tính lại giờ khoá kể cả khi cửa sổ đang ẩn.
  void _used() {
    _lastInput = Elapsed();
    if (!(_awayTimer?.isActive ?? false)) return;
    _awayTimer!.cancel();
    _away = Elapsed();
    _awayTimer = Timer(_lockAfter, () => unawaited(_vault.lock()));
  }

  void _syncTray(AppLocalizations l) {
    final wanted = (widget.settings.tray, l.localeName);
    if (_tray == wanted) return;
    _tray = wanted;
    if (hasTray) unawaited(Bridge.setTray(wanted.$1, show: l.trayOpen, scan: l.fromScreen, password: l.passwordMaker, lock: l.lockNow, quit: l.trayQuit));
    unawaited(Bridge.setActions([
      (link: 'hitechcloud-2fa://scan', title: l.scanQr, icon: 'qrcode.viewfinder'),
      (link: 'hitechcloud-2fa://password', title: l.passwordMaker, icon: 'textformat.abc.dottedunderline'),
      (link: 'hitechcloud-2fa://lock', title: l.lockNow, icon: 'lock'),
    ]));
  }

  void _applySettings() {
    final secure = widget.settings.blockScreenshots;
    if (_secure == secure) return;
    _secure = secure;
    unawaited(Bridge.setSecure(secure).catchError((Object e) => debugPrint('setSecure: $e')));
  }

  void _onVault() {
    if (_vault.status == _status) return;
    _status = _vault.status;
    // Khoá kho thì đóng mọi trang và hộp thoại đang mở.
    if (_status != VaultStatus.unlocked) {
      _navigator.currentState?.popUntil((r) => r.isFirst);
      // Thông báo mang tên tài khoản và nút Hoàn tác cũng phải biến mất.
      if (_navigator.currentContext case final context?) ScaffoldMessenger.of(context).clearSnackBars();
    }
    setState(() {});
    if (_status == VaultStatus.unlocked) WidgetsBinding.instance.addPostFrameCallback((_) => _openPendingLink());
  }

  void _openPendingLink() {
    final link = _pendingLink, context = _navigator.currentContext;
    if (context == null || _vault.status != VaultStatus.unlocked) return;
    if (_shared) {
      _shared = false;
      unawaited(addShared(context));
    }
    if (link == null) return;
    _pendingLink = null;
    // Lối tắt trên biểu tượng ứng dụng và tiện ích màn hình chính, xem res/xml/shortcuts.xml, QuickAccess.kt
    // và tool/dong-goi-deb.sh.
    if (link.scheme == 'hitechcloud-2fa') {
      switch (link.host) {
        case 'copy':
          if (_find(link.pathSegments.firstOrNull) case final a?) unawaited(copyAccountCode(context, a, leave: true));
        case 'scan':
          unawaited(scanAndAdd(context));
        case 'screen':
          unawaited(screenAndAdd(context));
        case 'password':
          unawaited(context.push<void>(const PasswordPage()));
      }
      return;
    }
    // Chạm vào máy đang hiện mã ghép, hoặc thẻ có mảnh khôi phục.
    if (link.scheme == 'htc2fa') return unawaited(openTagText(context, '$link'));
    if (!const {'otpauth', 'otpauth-migration'}.contains(link.scheme)) return;
    // Không thêm thẳng, vì trang web nào cũng có thể mở loại liên kết này.
    unawaited(addFromText(context, '$link', review: true));
  }

  Duration get _lockAfter {
    final chosen = Duration(seconds: widget.settings.lockAfter), pause = _vault.pauseLimit;
    return pause > chosen ? pause : chosen;
  }

  /// Gõ phím cũng là đang dùng máy: đang nhập dở mà bị khoá là mất hết.
  bool _onKey(KeyEvent _) {
    _lastInput = Elapsed();
    return false;
  }

  void _checkIdle() {
    if (_vault.status != VaultStatus.unlocked || !_vault.hasLock) return;
    const least = Duration(minutes: 1);
    if (_lastInput.value >= (_lockAfter < least ? least : _lockAfter)) unawaited(_vault.lock());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final away = state != AppLifecycleState.resumed;
    // iOS chụp màn hình cho danh sách ứng dụng ngay khi chuyển sang inactive.
    if (Platform.isIOS && away != _covered) setState(() => _covered = away);
    final gone = state == AppLifecycleState.hidden || state == AppLifecycleState.paused;
    if (gone && _away == null) {
      _away = Elapsed();
      // Hết giờ thì khoá luôn khi còn ở nền, để khoá giải mã không nằm lại trong bộ nhớ. Hệ điều hành
      // có thể cho ứng dụng ngủ trước lúc đó, nên khi quay lại vẫn kiểm tra lần nữa.
      if (_lockAfter == Duration.zero) {
        unawaited(_vault.lock());
      } else {
        _awayTimer = Timer(_lockAfter, () => unawaited(_vault.lock()));
      }
    } else if (!away) {
      _awayTimer?.cancel();
      final left = _away?.value;
      _away = null;
      if (left == null) return;
      if (left >= _lockAfter && _vault.hasLock) {
        unawaited(_vault.lock());
      } else if (left > const Duration(minutes: 1)) {
        unawaited(_sync.auto());
      }
    }
  }

  @override
  Widget build(BuildContext context) => Services(
        vault: _vault,
        settings: widget.settings,
        sync: _sync,
        backup: _backup,
        browser: _browser,
        device: widget.device,
        child: Listener(
          onPointerDown: (_) => _lastInput = Elapsed(),
          onPointerHover: (_) => _lastInput = Elapsed(),
          onPointerMove: (_) => _lastInput = Elapsed(),
          onPointerSignal: (_) => _lastInput = Elapsed(),
          onPointerPanZoomUpdate: (_) => _lastInput = Elapsed(),
          child: ListenableBuilder(
            listenable: widget.settings,
            builder: (context, _) => MaterialApp(
              navigatorKey: _navigator,
              title: 'HiTechCloud 2FA',
              debugShowCheckedModeBanner: false,
              theme: themeOf(widget.settings, Brightness.light),
              darkTheme: themeOf(widget.settings, Brightness.dark),
              highContrastTheme: themeOf(widget.settings, Brightness.light, highContrast: true),
              highContrastDarkTheme: themeOf(widget.settings, Brightness.dark, highContrast: true),
              themeMode: widget.settings.theme,
              locale: widget.settings.language == null ? null : parseLocale(widget.settings.language!),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              localeListResolutionCallback: (wanted, _) => resolveLocale(wanted),
              builder: (context, child) {
                messageCatalog = coreMessages[localeKey(Localizations.localeOf(context))];
                _syncTray(AppLocalizations.of(context));
                return Stack(children: [
                  child!,
                  if (_covered)
                    Positioned.fill(
                      child: ColoredBox(
                          color: Theme.of(context).colorScheme.surface,
                          child: Center(child: Image.asset('assets/mark.png', height: 110))),
                    ),
                ]);
              },
              home: Builder(
                builder: (context) => switch (_vault.status) {
                  VaultStatus.loading => const Scaffold(body: Center(child: CircularProgressIndicator())),
                  VaultStatus.setup || VaultStatus.lost || VaultStatus.failed => const WelcomePage(),
                  VaultStatus.locked => const LockPage(),
                  VaultStatus.unlocked => const HomePage(),
                },
              ),
            ),
          ),
        ),
      );
}

/// Ứng dụng tối giản khi đã có một cửa sổ khác đang giữ kho.
class AlreadyRunningApp extends StatelessWidget {
  const AlreadyRunningApp({super.key, required this.settings});
  final Settings settings;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'HiTechCloud 2FA',
        debugShowCheckedModeBanner: false,
        theme: themeOf(settings, Brightness.light),
        darkTheme: themeOf(settings, Brightness.dark),
        highContrastTheme: themeOf(settings, Brightness.light, highContrast: true),
        highContrastDarkTheme: themeOf(settings, Brightness.dark, highContrast: true),
        themeMode: settings.theme,
        locale: settings.language == null ? null : parseLocale(settings.language!),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        localeListResolutionCallback: (wanted, _) => resolveLocale(wanted),
        home: const AlreadyRunningPage(),
      );
}
