
import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  // Brand colours
  static const Color primaryTeal = Color(0xFF1A4C59);
  static const Color caramel = Color(0xFFC18651);
  static const Color softBeige = Color(0xFFE9C5A1);
  static const Color cream = Color(0xFFFFEEDB);

  // Light mode
  static const Color background = cream;
  static const Color surface = Colors.white;
  static const Color textPrimary = Color(0xFF263238);
  static const Color textSecondary = Color(0xFF667477);
  static const Color border = Color(0xFFE5D8C9);

  // Dark mode
  static const Color darkBackground = Color(0xFF102F35);
  static const Color darkSurface = Color(0xFF19434A);
  static const Color darkCard = Color(0xFF204D54);
  static const Color darkTextPrimary = Color(0xFFF5EBDD);
  static const Color darkTextSecondary = Color(0xFFC2C9C5);
  static const Color darkBorder = Color(0xFF376168);

  // Status colours
  static const Color success = Color(0xFF39866B);
  static const Color warning = Color(0xFFE0A34E);
  static const Color danger = Color(0xFFD94F45);

  // Compatibility with existing screens
  static const Color primaryBlue = primaryTeal;
  static const Color secondaryBlue = caramel;
  static const Color lightBlue = cream;
  static const Color navy = primaryTeal;
  static const Color white = Colors.white;

  static const Color accentAmber = caramel;
  static const Color primaryNavy = primaryTeal;
}

// Dynamic palette for light and dark mode
class BarkPalette {
  final Color background;
  final Color surface;
  final Color card;
  final Color text;
  final Color muted;
  final Color border;
  final Color primary;
  final Color accent;
  final Color success;
  final Color warning;
  final Color danger;

  // Radar colours
  final Color radarGlow;
  final Color radarBackground;
  final Color radarLine;

  // Home screen hero colours
  final Color heroStart;
  final Color heroEnd;

  const BarkPalette({
    required this.background,
    required this.surface,
    required this.card,
    required this.text,
    required this.muted,
    required this.border,
    required this.primary,
    required this.accent,
    required this.success,
    required this.warning,
    required this.danger,
    required this.radarGlow,
    required this.radarBackground,
    required this.radarLine,
    required this.heroStart,
    required this.heroEnd,
  });

  static BarkPalette of(BuildContext context) {
    final isDark =
        Theme.of(context).brightness == Brightness.dark;

    return BarkPalette(
      // General colours
      background: isDark
          ? AppColors.darkBackground
          : AppColors.background,

      surface: isDark
          ? AppColors.darkSurface
          : AppColors.surface,

      card: isDark
          ? AppColors.darkCard
          : AppColors.surface,

      text: isDark
          ? AppColors.darkTextPrimary
          : AppColors.textPrimary,

      muted: isDark
          ? AppColors.darkTextSecondary
          : AppColors.textSecondary,

      border: isDark
          ? AppColors.darkBorder
          : AppColors.border,

      primary: AppColors.primaryTeal,
      accent: AppColors.caramel,

      success: AppColors.success,
      warning: AppColors.warning,
      danger: AppColors.danger,

      // Radar colours
      radarGlow: AppColors.caramel,

      radarBackground: isDark
          ? const Color(0xFF102F35)
          : const Color(0xFFFFEEDB),

      radarLine: isDark
          ? const Color(0xFF6F9698)
          : const Color(0xFFB6A18A),

      // Home screen hero colours
      heroStart: isDark
          ? const Color(0xFF19434A)
          : const Color(0xFF1A4C59),

      heroEnd: isDark
          ? const Color(0xFF204D54)
          : const Color(0xFFC18651),
    );
  }
}
