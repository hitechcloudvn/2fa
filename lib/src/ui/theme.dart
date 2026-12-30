import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import '../data/settings.dart';

/// Màu nhấn cho giao diện sáng và tối, đều đạt tương phản 4,5:1 trên nền thẻ.
const accentColors = <Accent, (Color light, Color dark)>{
  Accent.ocean: (Color(0xFF0560E8), Color(0xFF8AB6FF)),
  Accent.jade: (Color(0xFF0B7A6B), Color(0xFF6FD8C4)),
  Accent.violet: (Color(0xFF5B4BDB), Color(0xFFB9B0FF)),
  Accent.rose: (Color(0xFFB83260), Color(0xFFFFB0C8)),
  Accent.graphite: (Color(0xFF334155), Color(0xFFC3CEDD)),
};

ThemeData buildTheme(Brightness brightness, {Accent accent = Accent.ocean, bool pureBlack = false}) {
  final dark = brightness == Brightness.dark;
  final (light, darkInk) = accentColors[accent]!;
  final black = dark && pureBlack;
  final scheme = ColorScheme.fromSeed(
    seedColor: light,
    brightness: brightness,
    primary: dark ? darkInk : light,
    onPrimary: dark ? const Color(0xFF0B1220) : Colors.white,
    surface: black ? Colors.black : dark ? const Color(0xFF0D121C) : const Color(0xFFF7F8FB),
    surfaceContainerLowest: black ? Colors.black : dark ? const Color(0xFF090D15) : Colors.white,
    surfaceContainerLow: black ? const Color(0xFF0C0E12) : dark ? const Color(0xFF151C29) : Colors.white,
    surfaceContainer: black ? const Color(0xFF13161C) : dark ? const Color(0xFF1A2231) : const Color(0xFFEFF2F7),
    surfaceContainerHigh: black ? const Color(0xFF1B1F27) : dark ? const Color(0xFF222B3C) : const Color(0xFFE6EAF2),
    surfaceContainerHighest: black ? const Color(0xFF232831) : dark ? const Color(0xFF2A3447) : const Color(0xFFDDE3ED),
    outline: dark ? const Color(0xFF7C889C) : const Color(0xFF8793A6),
    onSurface: dark ? const Color(0xFFE8ECF4) : const Color(0xFF131A26),
    onSurfaceVariant: dark ? const Color(0xFFA3AEC0) : const Color(0xFF566173),
    outlineVariant: dark ? const Color(0xFF2A3345) : const Color(0xFFE1E6EE),
  );
  final plain = ThemeData(colorScheme: scheme, fontFamily: 'BeVietnamPro');
  // Khoảng cách chữ mặc định của Material dành cho Roboto, với Be Vietnam Pro thì bị thưa.
  TextStyle? tight(TextStyle? s) => s?.copyWith(letterSpacing: 0);
  final t = plain.textTheme, text = t.copyWith(
    titleMedium: tight(t.titleMedium),
    titleSmall: tight(t.titleSmall),
    bodyLarge: tight(t.bodyLarge),
    bodyMedium: tight(t.bodyMedium),
    bodySmall: tight(t.bodySmall),
    labelLarge: tight(t.labelLarge),
  );
  final base = plain.copyWith(textTheme: text);
  final field = OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: scheme.outlineVariant));
  RoundedRectangleBorder rounded(double r) => RoundedRectangleBorder(borderRadius: BorderRadius.circular(r));
  final button = FilledButton.styleFrom(
      minimumSize: const Size(64, 52), shape: rounded(16), textStyle: text.titleSmall?.copyWith(fontWeight: FontWeight.w600));
  return base.copyWith(
    scaffoldBackgroundColor: scheme.surface,
    splashFactory: InkSparkle.splashFactory,
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
    }),
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      titleTextStyle: text.titleLarge?.copyWith(fontSize: 19, fontWeight: FontWeight.w600, color: scheme.onSurface, letterSpacing: -.2),
    ),
    inputDecorationTheme: InputDecorationTheme(
      errorMaxLines: 3,
      filled: true,
      fillColor: scheme.surfaceContainerLow,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
      border: field,
      enabledBorder: field,
      focusedBorder: field.copyWith(borderSide: BorderSide(color: scheme.primary, width: 1.6)),
    ),
    filledButtonTheme: FilledButtonThemeData(style: button),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
            minimumSize: const Size(64, 52),
            shape: rounded(16),
            side: BorderSide(color: scheme.outlineVariant),
            textStyle: text.titleSmall?.copyWith(fontWeight: FontWeight.w600))),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: 3,
        highlightElevation: 1,
        extendedTextStyle: text.titleSmall?.copyWith(fontWeight: FontWeight.w600),
        shape: rounded(18)),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      side: BorderSide(color: scheme.outlineVariant),
      backgroundColor: scheme.surfaceContainerLow,
      selectedColor: scheme.primary.withValues(alpha: dark ? .22 : .11),
      labelStyle: text.labelLarge?.copyWith(color: scheme.onSurface),
    ),
    dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        shape: rounded(26),
        titleTextStyle: text.titleLarge?.copyWith(fontWeight: FontWeight.w600, color: scheme.onSurface, letterSpacing: -.2)),
    bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        dragHandleColor: scheme.outlineVariant,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28)))),
    popupMenuTheme: PopupMenuThemeData(
        color: scheme.surfaceContainerLow, surfaceTintColor: Colors.transparent, shape: rounded(18), elevation: 6),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, thickness: 1, space: 1),
    snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: rounded(16),
        elevation: 4,
        backgroundColor: dark ? const Color(0xFFE8ECF4) : const Color(0xFF1B2432),
        contentTextStyle: text.bodyMedium?.copyWith(color: dark ? const Color(0xFF131A26) : Colors.white),
        actionTextColor: dark ? light : darkInk),
    listTileTheme: ListTileThemeData(
        titleTextStyle: text.bodyLarge?.copyWith(color: scheme.onSurface, fontWeight: FontWeight.w500, fontSize: 15.5),
        subtitleTextStyle: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant, height: 1.4)),
  );
}
