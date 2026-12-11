import 'package:flutter/material.dart';

import '../app_colors.dart';

/// Light and dark themes. Only well-established ThemeData fields are used so
/// the app stays compatible with newer Flutter versions.
class AppTheme {
  AppTheme._();

  static ThemeData get light => _build(Brightness.light);
  static ThemeData get dark => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;

    final base = ColorScheme.fromSeed(
      seedColor: AppColors.secondaryBlue,
      brightness: brightness,
    );

    final scheme = isDark
        ? base.copyWith(
            primary: const Color(0xFF7AA7FF),
            onPrimary: const Color(0xFF0B1A33),
            surface: const Color(0xFF0E1627),
            onSurface: const Color(0xFFE6ECFA),
            secondary: const Color(0xFFFBBF24),
            onSecondary: const Color(0xFF1F1500),
          )
        : base.copyWith(
            primary: AppColors.secondaryBlue,
            onPrimary: Colors.white,
            surface: Colors.white,
            onSurface: AppColors.primaryNavy,
            secondary: AppColors.accentAmber,
            onSecondary: Colors.white,
          );

    final scaffold =
        isDark ? const Color(0xFF0A1120) : const Color(0xFFF2F6FF);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: scaffold,
      visualDensity: VisualDensity.adaptivePlatformDensity,
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 66,
        elevation: 0,
        backgroundColor: isDark ? const Color(0xFF111B30) : Colors.white,
        indicatorColor:
            isDark ? const Color(0xFF223457) : const Color(0xFFDCE8FF),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          );
        }),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant.withValues(alpha: 0.5),
        space: 1,
      ),
    );
  }
}
