import 'package:flutter/material.dart';

import '../services/app_prefs.dart';

/// Holds the light / dark / system choice and remembers it between launches.
class ThemeController extends ChangeNotifier {
  ThemeController._();
  static final ThemeController instance = ThemeController._();

  ThemeMode _mode = ThemeMode.system;
  ThemeMode get mode => _mode;

  Future<void> load() async {
    final stored = await AppPrefs.themeMode();
    switch (stored) {
      case 'light':
        _mode = ThemeMode.light;
        break;
      case 'dark':
        _mode = ThemeMode.dark;
        break;
      default:
        _mode = ThemeMode.system;
    }
    notifyListeners();
  }

  Future<void> setMode(ThemeMode mode) async {
    if (_mode == mode) return;
    _mode = mode;
    notifyListeners();
    await AppPrefs.saveThemeMode(
      mode == ThemeMode.light
          ? 'light'
          : mode == ThemeMode.dark
              ? 'dark'
              : 'system',
    );
  }

  /// Quick toggle for the app-bar button: flips what the user currently sees.
  Future<void> toggle(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return setMode(isDark ? ThemeMode.light : ThemeMode.dark);
  }
}
