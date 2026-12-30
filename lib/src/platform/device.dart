import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:authcore/authcore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart' show PlatformException, MissingPluginException;
import 'package:flutter_secure_storage/flutter_secure_storage.dart' as fss;
import 'package:local_auth/local_auth.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'bridge.dart';
import 'ios_key.dart';

/// Mọi thứ ứng dụng cần từ thiết bị. Kiểm thử thay bằng bản giả.
abstract interface class Device {
  Future<Directory> filesDir();

  /// Null khi chưa lưu. Ném lỗi khi kho khoá của máy không dùng được.
  Future<Uint8List?> readKey();
  Future<void> writeKey(Uint8List key);

  /// [known] là khoá kho đang mở bằng, nếu biết.
  Future<void> deleteKey({Uint8List? known});
  Future<bool> canAuthenticate();
  Future<bool> authenticate(String reason);
  Future<Uint8List?> pickFile({bool image = false});

  /// Tên và nội dung của một hoặc nhiều tệp. Rỗng khi người dùng huỷ.
  Future<List<(String, Uint8List)>> pickFiles();

  /// Một hoặc nhiều ảnh. Rỗng khi người dùng huỷ.
  Future<List<Uint8List>> pickImages();

  /// Trả về false khi người dùng huỷ.
  Future<bool> saveFile(String name, Uint8List bytes);
  Future<String?> pickFolder();
  Future<void> openUrl(String url);

  /// Không cho bản sao lưu của hệ điều hành mang theo [file].
  Future<void> excludeFromBackup(File file);
}

class RealDevice implements Device {
  static const _name = 'vault_key';
  static const _storage = fss.FlutterSecureStorage(
    // Mặc định thư viện sẽ xoá khoá khi đọc lỗi, tức là mất kho. Thà báo lỗi để thử lại.
    aOptions: fss.AndroidOptions(resetOnError: false),
    // Kho khoá kiểu mới đòi hồ sơ cấp phép của Apple, bản phát hành ngoài App Store không có.
    mOptions: fss.MacOsOptions(usesDataProtectionKeychain: false),
  );

  late final Future<IosKey> _iosKey = () async {
    fss.IOSOptions at(String? service) => fss.IOSOptions(
        accountName: service ?? fss.AppleOptions.defaultAccountName, accessibility: fss.KeychainAccessibility.unlocked_this_device);
    return IosKey((await PackageInfo.fromPlatform()).packageName,
        read: (s) => _storage.read(key: _name, iOptions: at(s)),
        write: (s, v) => _storage.write(key: _name, value: v, iOptions: at(s)),
        delete: (s) => _storage.delete(key: _name, iOptions: at(s)));
  }();

  @override
  Future<Directory> filesDir() async =>
      isOhos ? Directory(await Bridge.filesDir()) : getApplicationSupportDirectory();

  @override
  Future<Uint8List?> readKey() async {
    final text = isOhos
        ? await Bridge.keyRead()
        : Platform.isIOS
            ? await (await _iosKey).get()
            : await _storage.read(key: _name);
    if (text == null) return null;
    if (!text.startsWith('{')) return base64.decode(text);
    // Bản 1.0 cất yêu cầu xác thực cạnh khoá, chưa ghi trong tệp kho.
    final j = jsonDecode(text) as Map;
    if (j['auth'] == true && !await authenticate(tr('Mở mã xác thực của bạn', 'Unlock your codes'))) {
      throw FormatException(tr('Chưa xác nhận được là bạn', 'Could not confirm it is you'));
    }
    return base64.decode(j['key'] as String);
  }

  @override
  Future<void> writeKey(Uint8List key) async {
    final text = base64.encode(key);
    if (Platform.isIOS) return (await _iosKey).set(text);
    await (isOhos ? Bridge.keyWrite(text) : _storage.write(key: _name, value: text));
  }

  @override
  Future<void> deleteKey({Uint8List? known}) async {
    if (Platform.isIOS) return (await _iosKey).remove(known: known == null ? null : base64.encode(known));
    await (isOhos ? Bridge.keyDelete() : _storage.delete(key: _name));
  }

  @override
  Future<bool> canAuthenticate() async {
    if (isOhos) return Bridge.canAuthenticate();
    if (Platform.isLinux) return false;
    try {
      return await LocalAuthentication().isDeviceSupported();
    } on Exception {
      return false;
    }
  }

  @override
  Future<bool> authenticate(String reason) async {
    if (isOhos) return Bridge.authenticate(reason);
    try {
      return await LocalAuthentication().authenticate(
        localizedReason: reason,
        persistAcrossBackgrounding: true,
      );
    } on LocalAuthException {
      return false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<Uint8List?> pickFile({bool image = false}) async {
    if (isOhos) return Bridge.pickFile(image: image);
    final f = await FilePicker.pickFile(type: image ? FileType.image : FileType.any);
    return f?.readAsBytes();
  }

  @override
  Future<List<(String, Uint8List)>> pickFiles() async {
    if (isOhos) return [if (await Bridge.pickFile() case final b?) ('', b)];
    return [for (final f in await FilePicker.pickFiles()) (f.name, await f.readAsBytes())];
  }

  @override
  Future<List<Uint8List>> pickImages() async {
    if (isOhos) return [?await Bridge.pickFile(image: true)];
    return [for (final f in await FilePicker.pickFiles(type: FileType.image)) await f.readAsBytes()];
  }

  @override
  Future<bool> saveFile(String name, Uint8List bytes) async {
    if (isOhos) return Bridge.saveFile(name, bytes);
    return await FilePicker.saveFile(fileName: name, bytes: bytes) != null;
  }

  @override
  Future<String?> pickFolder() async {
    final path = (await FilePicker.pickDirectory())?.toFilePath();
    if (path != null) await Bridge.keepFolder(path);
    return path;
  }

  @override
  Future<void> openUrl(String url) async {
    if (isOhos) return Bridge.openUrl(url);
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  @override
  Future<void> excludeFromBackup(File file) async {
    if (Platform.isIOS) await Bridge.excludeFromBackup(file.path);
  }
}
