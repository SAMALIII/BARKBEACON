import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/constants.dart';
import 'ble_permissions.dart';

class TagStartResult {
  const TagStartResult.ok()
      : success = true,
        readiness = BleReadiness.ready,
        message = null;
  const TagStartResult.failed(this.readiness, this.message) : success = false;

  final bool success;
  final BleReadiness readiness;
  final String? message;
}

/// Turns this phone into a BarkBeacon pet tag (Android only) by broadcasting
/// the BarkBeacon service UUID + the pet's tag id over BLE advertising.
class TagBroadcaster {
  TagBroadcaster._();
  static final TagBroadcaster instance = TagBroadcaster._();

  static const MethodChannel _channel = MethodChannel('barkbeacon/tag');

  final ValueNotifier<bool> advertising = ValueNotifier<bool>(false);
  String? currentTagId;

  bool get isPlatformSupported => defaultTargetPlatform == TargetPlatform.android;

  Future<TagStartResult> start(String tagId, {String? name}) async {
    if (!isPlatformSupported) {
      return const TagStartResult.failed(
        BleReadiness.unsupported,
        'Tag mode works on Android phones.',
      );
    }

    final readiness = await BlePermissions.checkForAdvertising();
    if (readiness != BleReadiness.ready) {
      return TagStartResult.failed(readiness, readiness.message);
    }

    try {
      await _channel.invokeMethod<bool>('start', {
        'serviceUuid': BleConstants.serviceUuid,
        'tagId': tagId,
        'manufacturerId': BleConstants.manufacturerId,
        'nameManufacturerId': BleConstants.nameManufacturerId,
        'tagName': name,
      });
      currentTagId = tagId;
      advertising.value = true;
      return const TagStartResult.ok();
    } on PlatformException catch (e) {
      advertising.value = false;
      BleReadiness readinessForError = BleReadiness.unsupported;
      if (e.code == 'BLUETOOTH_OFF') readinessForError = BleReadiness.bluetoothOff;
      if (e.code == 'PERMISSION') readinessForError = BleReadiness.permissionDenied;
      return TagStartResult.failed(
        readinessForError,
        e.message ?? 'Could not start broadcasting.',
      );
    } on MissingPluginException {
      advertising.value = false;
      return const TagStartResult.failed(
        BleReadiness.unsupported,
        'Tag mode is not available on this platform.',
      );
    }
  }

  Future<void> stop() async {
    try {
      await _channel.invokeMethod<bool>('stop');
    } catch (_) {}
    advertising.value = false;
    currentTagId = null;
  }
}
