import 'package:flutter/material.dart';

const brandBlue = Color(0xFF0969FF);

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: brandBlue,
    brightness: brightness,
    primary: dark ? const Color(0xFF8AB6FF) : const Color(0xFF0560E8),
    onPrimary: dark ? const Color(0xFF00275F) : Colors.white,
    surface: dark ? const Color(0xFF0E1420) : const Color(0xFFF6F8FC),
    surfaceContainerLowest: dark ? const Color(0xFF0A0F19) : Colors.white,
    surfaceContainerLow: dark ? const Color(0xFF151D2C) : Colors.white,
    surfaceContainer: dark ? const Color(0xFF192234) : const Color(0xFFEEF2F9),
    surfaceContainerHigh: dark ? const Color(0xFF20293C) : const Color(0xFFE6ECF6),
  );
  final base = ThemeData(colorScheme: scheme, fontFamily: 'BeVietnamPro');
  return base.copyWith(
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      titleTextStyle: base.textTheme.titleLarge?.copyWith(fontSize: 19, fontWeight: FontWeight.w600),
    ),
    inputDecorationTheme: InputDecorationTheme(errorMaxLines: 3, 
      filled: true,
      fillColor: scheme.surfaceContainerLow,
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.outlineVariant)),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.outlineVariant)),
    ),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(64, 48))),
    outlinedButtonTheme:
        OutlinedButtonThemeData(style: OutlinedButton.styleFrom(minimumSize: const Size(64, 48))),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    listTileTheme: ListTileThemeData(
        subtitleTextStyle: base.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
  );
}
