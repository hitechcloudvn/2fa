import 'package:flutter/widgets.dart';

/// Tên mỗi ngôn ngữ viết bằng chính ngôn ngữ đó. Khoá trùng với tên tệp trong `lib/l10n/`.
const languageNames = {
  'vi': 'Tiếng Việt',
  'en': 'English',
  'zh': '简体中文',
  'zh_Hant': '繁體中文',
  'ja': '日本語',
  'ko': '한국어',
  'th': 'ไทย',
  'id': 'Bahasa Indonesia',
  'hi': 'हिन्दी',
  'fr': 'Français',
  'de': 'Deutsch',
  'es': 'Español',
  'pt': 'Português',
  'it': 'Italiano',
  'ru': 'Русский',
  'tr': 'Türkçe',
};

Locale parseLocale(String key) {
  final [language, ...script] = key.split('_');
  return Locale.fromSubtags(languageCode: language, scriptCode: script.firstOrNull);
}

String localeKey(Locale l) => l.scriptCode == null ? l.languageCode : '${l.languageCode}_${l.scriptCode}';

/// Chọn ngôn ngữ gần nhất với danh sách của máy. Không có thì dùng tiếng Anh.
Locale resolveLocale(List<Locale>? wanted) {
  for (final l in wanted ?? const <Locale>[]) {
    if (l.languageCode == 'zh') {
      final traditional = l.scriptCode == 'Hant' || (l.scriptCode == null && const {'TW', 'HK', 'MO'}.contains(l.countryCode));
      return parseLocale(traditional ? 'zh_Hant' : 'zh');
    }
    if (languageNames.containsKey(l.languageCode)) return Locale(l.languageCode);
  }
  return const Locale('en');
}
