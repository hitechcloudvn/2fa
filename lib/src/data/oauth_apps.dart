import 'dart:async';
import 'dart:io';

import 'package:authcore/authcore.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';

import '../platform/bridge.dart';
import '../platform/device.dart';

/// Mã ứng dụng OAuth, truyền lúc dựng bằng `--dart-define-from-file=config/oauth.json`.
/// Để trống thì nhà cung cấp tương ứng hiện là chưa khả dụng. Xem `docs/OAUTH.md`.
const _googleAndroid = String.fromEnvironment('GOOGLE_CLIENT_ID_ANDROID');
const _googleIos = String.fromEnvironment('GOOGLE_CLIENT_ID_IOS');
const _googleDesktop = String.fromEnvironment('GOOGLE_CLIENT_ID_DESKTOP');
const _googleDesktopSecret = String.fromEnvironment('GOOGLE_CLIENT_SECRET_DESKTOP');
const _microsoft = String.fromEnvironment('MICROSOFT_CLIENT_ID');
const _dropbox = String.fromEnvironment('DROPBOX_APP_KEY');

const _scheme = 'vn.hitechcloud.authenticator';

/// Null nếu bản dựng này chưa khai báo mã cho [provider].
OAuthConfig? oauthConfig(String provider) {
  // Chưa có cách nhận địa chỉ trả về trên HarmonyOS.
  if (isOhos) return null;
  final config = switch (provider) {
    'google' when Platform.isAndroid => OAuthConfig.google(_googleAndroid),
    'google' when Platform.isIOS => OAuthConfig.google(_googleIos),
    'google' => OAuthConfig.google(_googleDesktop, clientSecret: _googleDesktopSecret),
    'onedrive' => OAuthConfig.microsoft(_microsoft),
    'dropbox' => OAuthConfig.dropbox(_dropbox),
    _ => null,
  };
  return config == null || config.clientId.isEmpty ? null : config;
}

/// Mở trình duyệt để người dùng đăng nhập, rồi đổi lấy mã truy cập.
Future<OAuthToken> signIn(String provider, Device device, {required String donePage}) async {
  final config = oauthConfig(provider)!;
  if (isDesktop) return _loopback(config, device, donePage);
  // Mỗi nhà cung cấp quy định một dạng địa chỉ trả về cho ứng dụng di động.
  final (scheme, redirect) = switch (provider) {
    'google' => () {
        final s = config.clientId.split('.').reversed.join('.');
        return (s, '$s:/oauth2redirect');
      }(),
    'dropbox' => ('db-${config.clientId}', 'db-${config.clientId}://2/token'),
    _ => (_scheme, '$_scheme://oauth'),
  };
  final request = OAuthRequest(config, redirect);
  final result =
      await FlutterWebAuth2.authenticate(url: '${request.url}', callbackUrlScheme: scheme);
  return request.finish(Uri.parse(result));
}

/// Máy tính: mở một cổng tạm trên 127.0.0.1 để nhận kết quả (RFC 8252).
Future<OAuthToken> _loopback(OAuthConfig config, Device device, String donePage) async {
  // Dropbox và Microsoft đòi địa chỉ đăng ký trước; Microsoft bỏ qua số cổng, Dropbox thì không.
  final fixed = config.authorizeUrl.contains('dropbox');
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, fixed ? 53682 : 0);
  final host = config.authorizeUrl.contains('microsoft') ? 'localhost' : '127.0.0.1';
  try {
    final request = OAuthRequest(config, 'http://$host:${server.port}/');
    await device.openUrl('${request.url}');
    await for (final r in server.timeout(const Duration(minutes: 5))) {
      // Trang web nào cũng gọi được cổng này, nên yêu cầu không mang đúng mã thì bỏ qua và chờ tiếp.
      final ok = r.uri.queryParameters['state'] == request.state;
      r.response
        ..statusCode = ok ? 200 : 404
        ..headers.contentType = ContentType.html;
      if (ok) {
        r.response.write('<!doctype html><meta charset="utf-8"><title>HiTechCloud 2FA</title>'
            '<p style="font:18px system-ui;text-align:center;margin-top:20vh">$donePage</p>');
      }
      await r.response.close();
      if (ok) return await request.finish(r.uri);
    }
    throw RemoteException('cancelled');
  } on TimeoutException {
    throw RemoteException(tr('Hết thời gian chờ đăng nhập', 'Sign-in timed out'));
  } finally {
    await server.close(force: true);
  }
}
