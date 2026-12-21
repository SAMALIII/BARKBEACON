import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import 'ble_models.dart';

/// Result of trying to turn this phone into a BarkBeacon pet tag.
enum AdvertiseResult {
  started,
  unsupported,
  bluetoothOff,
  permissionDenied,
  permissionPermanentlyDenied,
  failed,
}

/// Lets a second Android phone behave like a real BLE pet tag by
/// broadcasting a BarkBeacon advertisement (see MainActivity.kt).
class BleAdvertiser {
  BleAdvertiser._();
  static final BleAdvertiser instance = BleAdvertiser._();

  static const MethodChannel _channel = MethodChannel(
    'barkbeacon/ble_advertiser',
  );

  String? lastError;

  /// Advertising is only implemented on Android.
  bool get isAvailable => Platform.isAndroid;

  int? _sdkInt;

  /// Android API level (31+ = Android 12+ with the new Bluetooth permissions).
  Future<int> androidSdkInt() async {
    if (!isAvailable) return 0;
    if (_sdkInt != null) return _sdkInt!;
    try {
      _sdkInt = await _channel.invokeMethod<int>('sdkInt') ?? 0;
    } catch (_) {
      _sdkInt = 0;
    }
    return _sdkInt!;
  }

  Future<bool> isSupported() async {
    if (!isAvailable) return false;
    try {
      return await _channel.invokeMethod<bool>('isSupported') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> isAdvertising() async {
    if (!isAvailable) return false;
    try {
      return await _channel.invokeMethod<bool>('isAdvertising') ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<AdvertiseResult> start({
    required String tagId,
    required String petName,
  }) async {
    lastError = null;
    if (!isAvailable) return AdvertiseResult.unsupported;
    if (!await isSupported()) return AdvertiseResult.unsupported;

    // Android 12+ needs the "Nearby devices" permissions; older versions
    // use the install-time BLUETOOTH permissions and need nothing at runtime.
    final sdk = await androidSdkInt();
    final permissions = sdk >= 31
        ? [Permission.bluetoothAdvertise, Permission.bluetoothConnect]
        : <Permission>[];
    final statuses = permissions.isEmpty
        ? <Permission, PermissionStatus>{}
        : await permissions.request();
    if (statuses.values.any((s) => s.isPermanentlyDenied)) {
      return AdvertiseResult.permissionPermanentlyDenied;
    }
    if (statuses.values.any((s) => !s.isGranted && !s.isLimited)) {
      return AdvertiseResult.permissionDenied;
    }

    try {
      await _channel.invokeMethod<bool>('start', {
        'serviceUuid': BarkTagProtocol.serviceUuidFor(tagId),
        'petName': petName,
      });
      return AdvertiseResult.started;
    } on PlatformException catch (e) {
      lastError = e.message;
      switch (e.code) {
        case 'BLUETOOTH_OFF':
          return AdvertiseResult.bluetoothOff;
        case 'PERMISSION':
          return AdvertiseResult.permissionDenied;
        case 'UNSUPPORTED':
          return AdvertiseResult.unsupported;
        default:
          return AdvertiseResult.failed;
      }
    } catch (e) {
      lastError = e.toString();
      return AdvertiseResult.failed;
    }
  }

  Future<void> stop() async {
    if (!isAvailable) return;
    try {
      await _channel.invokeMethod<bool>('stop');
    } catch (_) {}
  }
}
