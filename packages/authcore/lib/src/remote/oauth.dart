import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import '../account.dart';
import '../messages.dart';
import 'remote_store.dart';

/// Cấu hình OAuth 2.0 của một nhà cung cấp. Ứng dụng là client công khai nên dùng PKCE.
class OAuthConfig {
  const OAuthConfig({
    required this.authorizeUrl,
    required this.tokenUrl,
    required this.clientId,
    required this.scope,
    this.clientSecret = '',
    this.extra = const {},
  });

  final String authorizeUrl, tokenUrl, clientId, scope;

  /// Google phát "secret" cho ứng dụng máy tính nhưng coi đó là giá trị công khai.
  final String clientSecret;
  final Map<String, String> extra;

  static OAuthConfig google(String clientId, {String clientSecret = ''}) => OAuthConfig(
        authorizeUrl: 'https://accounts.google.com/o/oauth2/v2/auth',
        tokenUrl: 'https://oauth2.googleapis.com/token',
        clientId: clientId,
        clientSecret: clientSecret,
        // Chỉ thấy thư mục riêng của ứng dụng, không đọc được tệp khác trong Drive.
        scope: 'https://www.googleapis.com/auth/drive.appdata',
        extra: const {'access_type': 'offline', 'prompt': 'consent'},
      );

  static OAuthConfig microsoft(String clientId) => OAuthConfig(
        authorizeUrl: 'https://login.microsoftonline.com/common/oauth2/v2.0/authorize',
        tokenUrl: 'https://login.microsoftonline.com/common/oauth2/v2.0/token',
        clientId: clientId,
        scope: 'Files.ReadWrite.AppFolder offline_access',
      );

  static OAuthConfig dropbox(String clientId) => OAuthConfig(
        authorizeUrl: 'https://www.dropbox.com/oauth2/authorize',
        tokenUrl: 'https://api.dropboxapi.com/oauth2/token',
        clientId: clientId,
        scope: 'files.content.read files.content.write',
        extra: const {'token_access_type': 'offline'},
      );
}

/// Một lượt đăng nhập đang chờ người dùng xác nhận trên trình duyệt.
class OAuthRequest {
  OAuthRequest(this.config, this.redirectUri)
      : verifier = _b64(randomBytes(48)),
        state = _b64(randomBytes(16));

  final OAuthConfig config;
  final String redirectUri, verifier, state;

  static String _b64(List<int> b) => base64Url.encode(b).replaceAll('=', '');

  Uri get url => Uri.parse(config.authorizeUrl).replace(queryParameters: {
        'response_type': 'code',
        'client_id': config.clientId,
        'redirect_uri': redirectUri,
        'scope': config.scope,
        'state': state,
        'code_challenge': _b64(sha256.convert(ascii.encode(verifier)).bytes),
        'code_challenge_method': 'S256',
        ...config.extra,
      });

  /// Đổi địa chỉ trả về lấy mã truy cập.
  Future<OAuthToken> finish(Uri callback, {http.Client? client}) async {
    final q = callback.queryParameters;
    if (q['state'] != state) throw RemoteException(tr('Phản hồi đăng nhập không khớp, hãy thử lại', 'The sign-in response does not match, please try again'));
    final code = q['code'];
    if (code == null) throw RemoteException(tr('Đăng nhập bị từ chối: ${q['error'] ?? 'không rõ lý do'}', 'Sign-in was refused: ${q['error'] ?? 'unknown reason'}'));
    return OAuthToken._request(client ?? http.Client(), config, {
      'grant_type': 'authorization_code',
      'code': code,
      'redirect_uri': redirectUri,
      'code_verifier': verifier,
    });
  }
}

class OAuthToken {
  OAuthToken(this.accessToken, this.refreshToken, this.expiresAt);
  final String accessToken, refreshToken;
  final int expiresAt;

  bool get expired => DateTime.now().millisecondsSinceEpoch > expiresAt - 60000;

  Map<String, Object?> toJson() =>
      {'access': accessToken, 'refresh': refreshToken, 'expiresAt': expiresAt};

  factory OAuthToken.fromJson(Map<String, Object?> j) =>
      OAuthToken(j['access'] as String, j['refresh'] as String, j['expiresAt'] as int);

  Future<OAuthToken> refresh(http.Client client, OAuthConfig config) => _request(
      client, config, {'grant_type': 'refresh_token', 'refresh_token': refreshToken}, refreshToken);

  static Future<OAuthToken> _request(http.Client client, OAuthConfig c, Map<String, String> form,
      [String oldRefresh = '']) async {
    final r = await send(
        client,
        http.Request('POST', Uri.parse(c.tokenUrl))
          ..bodyFields = {
            ...form,
            'client_id': c.clientId,
            if (c.clientSecret.isNotEmpty) 'client_secret': c.clientSecret,
          },
        accept: {400});
    if (r.statusCode == 400) {
      throw RemoteException(tr('Phiên đăng nhập đám mây đã hết hạn, hãy kết nối lại', 'The cloud sign-in has expired, please connect again'), status: 401);
    }
    final j = jsonDecode(r.body) as Map;
    return OAuthToken(
        j['access_token'] as String,
        j['refresh_token'] as String? ?? oldRefresh,
        DateTime.now().millisecondsSinceEpoch + ((j['expires_in'] as num?)?.toInt() ?? 3600) * 1000);
  }
}

/// Gắn mã truy cập vào mỗi yêu cầu và tự làm mới khi sắp hết hạn.
class OAuthSession {
  OAuthSession(this.config, this.token, {this.onRefresh, http.Client? client})
      : client = client ?? http.Client();
  final OAuthConfig config;
  OAuthToken token;

  /// Gọi khi có mã mới, để lưu lại.
  final Future<void> Function(OAuthToken)? onRefresh;
  final http.Client client;

  Future<http.Response> request(String method, Uri url,
      {Map<String, String> headers = const {}, List<int>? body, Set<int> accept = const {}}) async {
    if (token.expired) await _refresh();
    Future<http.Response> go() => send(client,
        bodyRequest(method, url, {...headers, 'authorization': 'Bearer ${token.accessToken}'}, body),
        accept: {...accept, 401});
    var r = await go();
    if (r.statusCode == 401) {
      await _refresh();
      r = await go();
      if (r.statusCode == 401) throw RemoteException(tr('Máy chủ từ chối đăng nhập (401)', 'The server refused the sign-in (401)'), status: 401);
    }
    return r;
  }

  Future<void> _refresh() async {
    token = await token.refresh(client, config);
    await onRefresh?.call(token);
  }
}
