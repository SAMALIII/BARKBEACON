import 'package:flutter/material.dart';

/// Brand colours (original constants kept so nothing that used them breaks).
class AppColors {
  static const Color primaryNavy = Color(0xFF142B52);
  static const Color secondaryBlue = Color(0xFF2563EB);
  static const Color background = Color(0xFFE8F0FF);
  static const Color white = Color(0xFFFFFFFF);
  static const Color accentAmber = Color(0xFFF59E0B);
}

/// Extra semantic colours that change with light / dark mode.
/// Use `BarkPalette.of(context)`.
class BarkPalette {
  const BarkPalette({
    required this.heroStart,
    required this.heroEnd,
    required this.success,
    required this.warning,
    required this.danger,
    required this.softBlue,
    required this.radarBackground,
    required this.radarLine,
    required this.radarGlow,
  });

  final Color heroStart;
  final Color heroEnd;
  final Color success;
  final Color warning;
  final Color danger;
  final Color softBlue;
  final Color radarBackground;
  final Color radarLine;
  final Color radarGlow;

  static const BarkPalette light = BarkPalette(
    heroStart: Color(0xFF142B52),
    heroEnd: Color(0xFF2563EB),
    success: Color(0xFF16A34A),
    warning: Color(0xFFF59E0B),
    danger: Color(0xFFDC2626),
    softBlue: Color(0xFFE8F0FF),
    radarBackground: Color(0xFF0B1A33),
    radarLine: Color(0xFF3B82F6),
    radarGlow: Color(0xFF22D3EE),
  );

  static const BarkPalette dark = BarkPalette(
    heroStart: Color(0xFF0F2347),
    heroEnd: Color(0xFF1D4ED8),
    success: Color(0xFF4ADE80),
    warning: Color(0xFFFBBF24),
    danger: Color(0xFFF87171),
    softBlue: Color(0xFF1B2A47),
    radarBackground: Color(0xFF060E1D),
    radarLine: Color(0xFF60A5FA),
    radarGlow: Color(0xFF22D3EE),
  );

  static BarkPalette of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}
