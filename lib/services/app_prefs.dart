import 'package:shared_preferences/shared_preferences.dart';

/// Tiny wrapper around SharedPreferences. Every call is wrapped so a storage
/// problem never crashes the app.
class AppPrefs {
  AppPrefs._();

  static const _kTheme = 'theme_mode';
  static const _kOwnerName = 'owner_name';
  static const _kOwnerEmail = 'owner_email';
  static const _kTxPower = 'ble_tx_power_1m';

  static Future<String?> getString(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(key);
    } catch (_) {
      return null;
    }
  }

  static Future<void> setString(String key, String value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, value);
    } catch (_) {}
  }

  static Future<int?> getInt(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getInt(key);
    } catch (_) {
      return null;
    }
  }

  static Future<void> setInt(String key, int value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(key, value);
    } catch (_) {}
  }

  static Future<String?> themeMode() => getString(_kTheme);
  static Future<void> saveThemeMode(String value) => setString(_kTheme, value);

  static Future<String?> ownerName() => getString(_kOwnerName);
  static Future<String?> ownerEmail() => getString(_kOwnerEmail);
  static Future<void> saveOwner(String name, String email) async {
    await setString(_kOwnerName, name);
    await setString(_kOwnerEmail, email);
  }

  static Future<int?> txPower() => getInt(_kTxPower);
  static Future<void> saveTxPower(int value) => setInt(_kTxPower, value);
}
