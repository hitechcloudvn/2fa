/// Bản dịch thông báo của lõi: câu tiếng Anh thành câu ở ngôn ngữ đang hiển thị. Null là tiếng Việt,
/// rỗng là tiếng Anh.
Map<String, String>? messageCatalog;

/// Thông báo cho người dùng. `{0}`, `{1}`... được thay bằng [args].
String tr(String vi, String en, [List<Object?> args = const []]) {
  final catalog = messageCatalog;
  final text = catalog == null ? vi : catalog[en] ?? en;
  return text.replaceAllMapped(RegExp(r'\{(\d)\}'), (m) => '${args[int.parse(m[1]!)]}');
}
