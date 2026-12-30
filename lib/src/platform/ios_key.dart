/// Chỗ cất khoá của kho trong Keychain của iPhone và iPad.
///
/// Khi cài từ tệp IPA tự ký, mọi ứng dụng ký cùng một chứng chỉ thường dùng chung một vùng Keychain, kể cả bản
/// nhân bản của chính ứng dụng này. Vì thế khoá nằm trong ngăn mang tên gói [bundle], không nằm ở ngăn mặc định
/// của thư viện, nơi ứng dụng khác có thể ghi đè hoặc xoá mất. [service] null là ngăn mặc định đó.
class IosKey {
  const IosKey(this.bundle, {required this.read, required this.write, required this.delete});
  final String bundle;
  final Future<String?> Function(String? service) read;
  final Future<void> Function(String? service, String value) write;
  final Future<void> Function(String? service) delete;

  Future<String?> get() async {
    final mine = await read(bundle);
    if (mine != null) return mine;
    // Bản trước 1.4.0 cất ở ngăn mặc định. Chép sang, chưa xoá: có thể là khoá của một bản nhân bản khác.
    final old = await read(null);
    if (old != null) await write(bundle, old);
    return old;
  }

  Future<void> set(String value) => write(bundle, value);

  /// Chỉ dọn ngăn mặc định khi chắc chắn thứ nằm ở đó là của mình: giống khoá trong ngăn riêng, hoặc giống khoá
  /// [known] mà kho đang mở bằng. Không chắc thì để yên, vì bản nhân bản khác có thể chưa kịp chép khoá của nó đi.
  Future<void> remove({String? known}) async {
    final mine = known ?? await read(bundle);
    if (mine != null && await read(null) == mine) await delete(null);
    await delete(bundle);
  }
}
