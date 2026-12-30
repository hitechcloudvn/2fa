import 'dart:async';
import 'dart:io';

import 'package:app_links/app_links.dart';
import 'package:authcore/authcore.dart';
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'data/backup.dart';
import 'data/settings.dart';
import 'data/sync.dart';
import 'data/vault.dart';
import 'platform/bridge.dart';
import 'platform/device.dart';
import 'ui/add_flow.dart';
import 'ui/common.dart';
import 'ui/gate_pages.dart';
import 'ui/home_page.dart';
import 'ui/theme.dart';

class AuthenticatorApp extends StatefulWidget {
  const AuthenticatorApp({super.key, required this.device, required this.vault, required this.settings, this.links});
  final Device device;
  final Vault vault;
  final Settings settings;

  /// Liên kết `otpauth://` mở từ ứng dụng khác.
  final Stream<Uri>? links;

  static Stream<Uri>? systemLinks() =>
      Platform.isAndroid || Platform.isIOS || Platform.isMacOS ? AppLinks().uriLinkStream : null;

  @override
  State<AuthenticatorApp> createState() => _AuthenticatorAppState();
}

class _AuthenticatorAppState extends State<AuthenticatorApp> with WidgetsBindingObserver {
  final _navigator = GlobalKey<NavigatorState>();
  late final SyncService _sync = SyncService(widget.vault);
  late final BackupService _backup = BackupService(widget.vault, widget.settings);
  StreamSubscription<Uri>? _links;
  Uri? _pendingLink;
  Timer? _idle;
  DateTime? _leftAt;
  DateTime _lastInput = DateTime.now();
  bool _covered = false;
  bool? _secure;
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
    _status = _vault.status;
    _links = widget.links?.listen((u) {
      _pendingLink = u;
      _openPendingLink();
    });
    if (isDesktop) _idle = Timer.periodic(const Duration(seconds: 5), (_) => _checkIdle());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.settings.removeListener(_applySettings);
    _vault.removeListener(_onVault);
    _links?.cancel();
    _idle?.cancel();
    _backup.dispose();
    _sync.dispose();
    super.dispose();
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
    if (_status != VaultStatus.unlocked) _navigator.currentState?.popUntil((r) => r.isFirst);
    setState(() {});
    if (_status == VaultStatus.unlocked) WidgetsBinding.instance.addPostFrameCallback((_) => _openPendingLink());
  }

  void _openPendingLink() {
    final link = _pendingLink, context = _navigator.currentContext;
    if (link == null || context == null || _vault.status != VaultStatus.unlocked) return;
    if (!const {'otpauth', 'otpauth-migration'}.contains(link.scheme)) return;
    _pendingLink = null;
    // Không thêm thẳng, vì trang web nào cũng có thể mở loại liên kết này.
    unawaited(addFromText(context, '$link', review: true));
  }

  void _checkIdle() {
    if (_vault.autoLockPaused || _vault.status != VaultStatus.unlocked || !_vault.hasLock) return;
    final limit = widget.settings.lockAfter < 60 ? 60 : widget.settings.lockAfter;
    if (DateTime.now().difference(_lastInput).inSeconds >= limit) unawaited(_vault.lock());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final away = state != AppLifecycleState.resumed;
    // iOS chụp màn hình cho danh sách ứng dụng ngay khi chuyển sang inactive.
    if (Platform.isIOS && away != _covered) setState(() => _covered = away);
    final gone = state == AppLifecycleState.hidden || state == AppLifecycleState.paused;
    if (gone && _leftAt == null) {
      _leftAt = DateTime.now();
      if (widget.settings.lockAfter == 0 && !_vault.autoLockPaused) unawaited(_vault.lock());
    } else if (!away) {
      final left = _leftAt;
      _leftAt = null;
      if (left == null) return;
      final seconds = DateTime.now().difference(left).inSeconds;
      if (!_vault.autoLockPaused && seconds >= widget.settings.lockAfter && _vault.hasLock) {
        unawaited(_vault.lock());
      } else if (seconds > 60) {
        unawaited(_sync.run());
      }
    }
  }

  @override
  Widget build(BuildContext context) => Services(
        vault: _vault,
        settings: widget.settings,
        sync: _sync,
        backup: _backup,
        device: widget.device,
        child: Listener(
          onPointerDown: (_) => _lastInput = DateTime.now(),
          onPointerHover: (_) => _lastInput = DateTime.now(),
          child: ListenableBuilder(
            listenable: widget.settings,
            builder: (context, _) => MaterialApp(
              navigatorKey: _navigator,
              title: 'HiTechCloud 2FA',
              debugShowCheckedModeBanner: false,
              theme: buildTheme(Brightness.light),
              darkTheme: buildTheme(Brightness.dark),
              themeMode: widget.settings.theme,
              locale: widget.settings.language == null ? null : Locale(widget.settings.language!),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              // Máy dùng ngôn ngữ khác thì hiện tiếng Anh.
              localeResolutionCallback: (l, _) => l?.languageCode == 'vi' ? const Locale('vi') : const Locale('en'),
              builder: (context, child) {
                messagesInEnglish = Localizations.localeOf(context).languageCode == 'en';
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
                  VaultStatus.setup || VaultStatus.lost => const WelcomePage(),
                  VaultStatus.locked => const LockPage(),
                  VaultStatus.unlocked => const HomePage(),
                },
              ),
            ),
          ),
        ),
      );
}
