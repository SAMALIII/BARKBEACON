import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

/// Why Bluetooth features can or cannot be used right now.
enum BleReadiness {
  ready,
  unsupported,
  bluetoothOff,
  permissionDenied,
  permissionBlocked,
  locationServiceOff,
}

extension BleReadinessText on BleReadiness {
  String get title {
    switch (this) {
      case BleReadiness.ready:
        return 'Bluetooth ready';
      case BleReadiness.unsupported:
        return 'Bluetooth not supported';
      case BleReadiness.bluetoothOff:
        return 'Bluetooth is turned off';
      case BleReadiness.permissionDenied:
        return 'Permission needed';
      case BleReadiness.permissionBlocked:
        return 'Permission blocked';
      case BleReadiness.locationServiceOff:
        return 'Location is turned off';
    }
  }

  String get message {
    switch (this) {
      case BleReadiness.ready:
        return 'Scanning for BarkBeacon pet tags.';
      case BleReadiness.unsupported:
        return 'This device does not support Bluetooth Low Energy.';
      case BleReadiness.bluetoothOff:
        return 'Turn Bluetooth on to find nearby pet tags.';
      case BleReadiness.permissionDenied:
        return 'BarkBeacon needs Bluetooth (Nearby devices) and Location '
            'permission to find pet tags.';
      case BleReadiness.permissionBlocked:
        return 'Permission was blocked. Open app settings and allow '
            'Nearby devices and Location.';
      case BleReadiness.locationServiceOff:
        return 'Android needs Location switched on to scan for Bluetooth '
            'devices. Turn it on and try again.';
    }
  }
}

class BlePermissions {
  BlePermissions._();

  /// Checks (and optionally requests) everything needed to scan.
  static Future<BleReadiness> checkForScanning({bool request = true}) async {
    try {
      if (!await FlutterBluePlus.isSupported) return BleReadiness.unsupported;
    } catch (_) {
      return BleReadiness.unsupported;
    }

    final permissions = <Permission>[
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.locationWhenInUse,
    ];

    final statuses = <Permission, PermissionStatus>{};
    if (request) {
      statuses.addAll(await permissions.request());
    } else {
      for (final p in permissions) {
        statuses[p] = await p.status;
      }
    }

    final scan = statuses[Permission.bluetoothScan];
    final location = statuses[Permission.locationWhenInUse];
    final needed = [scan, location];

    if (needed.any((s) => s != null && s.isPermanentlyDenied)) {
      return BleReadiness.permissionBlocked;
    }
    if (needed.any((s) => s != null && !(s.isGranted || s.isLimited))) {
      return BleReadiness.permissionDenied;
    }

    final bluetoothOk = await _ensureBluetoothOn(request: request);
    if (!bluetoothOk) return BleReadiness.bluetoothOff;

    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return BleReadiness.locationServiceOff;
      }
    } catch (_) {
      // If the check itself fails we still try to scan.
    }

    return BleReadiness.ready;
  }

  /// Checks (and optionally requests) everything needed to broadcast a tag.
  static Future<BleReadiness> checkForAdvertising({bool request = true}) async {
    try {
      if (!await FlutterBluePlus.isSupported) return BleReadiness.unsupported;
    } catch (_) {
      return BleReadiness.unsupported;
    }

    final permissions = <Permission>[
      Permission.bluetoothAdvertise,
      Permission.bluetoothConnect,
    ];
    final statuses = <Permission, PermissionStatus>{};
    if (request) {
      statuses.addAll(await permissions.request());
    } else {
      for (final p in permissions) {
        statuses[p] = await p.status;
      }
    }

    final advertise = statuses[Permission.bluetoothAdvertise];
    if (advertise != null && advertise.isPermanentlyDenied) {
      return BleReadiness.permissionBlocked;
    }
    if (advertise != null && !(advertise.isGranted || advertise.isLimited)) {
      return BleReadiness.permissionDenied;
    }

    final bluetoothOk = await _ensureBluetoothOn(request: request);
    if (!bluetoothOk) return BleReadiness.bluetoothOff;
    return BleReadiness.ready;
  }

  static Future<bool> _ensureBluetoothOn({required bool request}) async {
    try {
      var state = FlutterBluePlus.adapterStateNow;
      if (state == BluetoothAdapterState.unknown) {
        state = await FlutterBluePlus.adapterState
            .where((s) => s != BluetoothAdapterState.unknown)
            .first
            .timeout(const Duration(seconds: 3));
      }
      if (state == BluetoothAdapterState.on) return true;

      if (request) {
        // Android shows the system "turn on Bluetooth?" dialog.
        try {
          await FlutterBluePlus.turnOn();
        } catch (_) {}
        final after = await FlutterBluePlus.adapterState
            .where((s) =>
                s == BluetoothAdapterState.on || s == BluetoothAdapterState.off)
            .first
            .timeout(const Duration(seconds: 4));
        return after == BluetoothAdapterState.on;
      }
      return false;
    } catch (_) {
      return FlutterBluePlus.adapterStateNow == BluetoothAdapterState.on;
    }
  }

  static Future<void> openAppSettingsPage() async {
    await openAppSettings();
  }

  static Future<void> openLocationSettingsPage() async {
    await Geolocator.openLocationSettings();
  }
}
