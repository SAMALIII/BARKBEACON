import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

import 'ble_advertiser.dart';
import 'ble_models.dart';

/// Why scanning can (not) start - drives the helpful banners in the UI.
enum BleReadiness {
  ready,
  unsupported,
  bluetoothOff,
  permissionDenied,
  permissionPermanentlyDenied,
  locationOff,
}

/// Real Bluetooth Low Energy scanner (project requirements #1-#6).
///
/// * Scans continuously for BLE advertisements.
/// * Recognises BarkBeacon pet tags from their service UUID.
/// * Reads RSSI, smooths it and turns it into Near / Medium / Far.
/// * Handles permissions and Bluetooth-off scenarios.
///
/// Several screens can use the scanner at the same time: each calls
/// [acquire] when it appears and [release] when it goes away. Scanning only
/// runs while at least one screen needs it.
class BleService extends ChangeNotifier {
  BleService._();
  static final BleService instance = BleService._();

  /// A device that has not been heard for this long is treated as lost.
  static const Duration lostTimeout = Duration(seconds: 8);

  final Map<String, BeaconSighting> _sightings = {};

  StreamSubscription<List<ScanResult>>? _scanSub;
  StreamSubscription<BluetoothAdapterState>? _adapterSub;
  Timer? _tick;

  int _users = 0;
  bool _scanning = false;
  bool _starting = false;
  bool _showAllDevices = false;
  String? _lastError;
  BleReadiness _readiness = BleReadiness.ready;
  BluetoothAdapterState _adapterState = BluetoothAdapterState.unknown;

  bool get isScanning => _scanning;
  String? get lastError => _lastError;
  BleReadiness get readiness => _readiness;
  bool get showAllDevices => _showAllDevices;

  set showAllDevices(bool value) {
    _showAllDevices = value;
    notifyListeners();
  }

  /// BarkBeacon tags, strongest signal first.
  List<BeaconSighting> get barkTags {
    final list = _sightings.values.where((s) => s.isBarkTag).toList()
      ..sort((a, b) => b.smoothedRssi.compareTo(a.smoothedRssi));
    return list;
  }

  /// Every other BLE device (for testing / evidence screenshots).
  List<BeaconSighting> get otherDevices {
    final list = _sightings.values.where((s) => !s.isBarkTag).toList()
      ..sort((a, b) => b.smoothedRssi.compareTo(a.smoothedRssi));
    return list;
  }

  BeaconSighting? sightingFor(String tagId) => _sightings[tagId.toLowerCase()];

  // ---------------------------------------------------------------------
  // Reference counting
  // ---------------------------------------------------------------------

  Future<void> acquire() async {
    _users++;
    if (_users == 1) {
      _listenToAdapter();
      _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    }
    await startScan();
  }

  Future<void> release() async {
    if (_users > 0) _users--;
    if (_users == 0) {
      await stopScan();
      await _adapterSub?.cancel();
      _adapterSub = null;
      _tick?.cancel();
      _tick = null;
    }
  }

  // ---------------------------------------------------------------------
  // Permissions / adapter state
  // ---------------------------------------------------------------------

  /// Checks (and optionally requests) everything scanning needs.
  Future<BleReadiness> checkReadiness({bool request = true}) async {
    try {
      if (!await FlutterBluePlus.isSupported) {
        return _setReadiness(BleReadiness.unsupported);
      }

      // Android 12+ (API 31): "Nearby devices" permissions + location.
      // Android 11 and below: only location (Bluetooth permissions are
      // granted at install time). iOS: the Bluetooth permission.
      final sdk = await BleAdvertiser.instance.androidSdkInt();
      final needed = <Permission>[
        if (Platform.isAndroid && sdk >= 31) ...[
          Permission.bluetoothScan,
          Permission.bluetoothConnect,
        ],
        if (Platform.isAndroid) Permission.locationWhenInUse,
        if (Platform.isIOS) Permission.bluetooth,
      ];

      var statuses = <Permission, PermissionStatus>{};
      for (final p in needed) {
        statuses[p] = await p.status;
      }

      final missing = statuses.values.any((s) => !s.isGranted && !s.isLimited);
      if (missing && request) {
        statuses = await needed.request();
      }

      if (statuses.values.any((s) => s.isPermanentlyDenied)) {
        return _setReadiness(BleReadiness.permissionPermanentlyDenied);
      }
      if (statuses.values.any((s) => !s.isGranted && !s.isLimited)) {
        return _setReadiness(BleReadiness.permissionDenied);
      }

      _adapterState = FlutterBluePlus.adapterStateNow;
      if (_adapterState != BluetoothAdapterState.on) {
        // adapterStateNow can still be "unknown" for a moment after start-up.
        final state = await FlutterBluePlus.adapterState
            .where((s) => s != BluetoothAdapterState.unknown)
            .first
            .timeout(
              const Duration(seconds: 2),
              onTimeout: () => BluetoothAdapterState.unknown,
            );
        _adapterState = state;
      }
      if (_adapterState == BluetoothAdapterState.unavailable) {
        return _setReadiness(BleReadiness.unsupported);
      }
      if (_adapterState != BluetoothAdapterState.on) {
        return _setReadiness(BleReadiness.bluetoothOff);
      }

      // Android needs the location switch ON for BLE scan results.
      if (Platform.isAndroid && !await Geolocator.isLocationServiceEnabled()) {
        return _setReadiness(BleReadiness.locationOff);
      }

      return _setReadiness(BleReadiness.ready);
    } catch (e) {
      _lastError = e.toString();
      return _setReadiness(BleReadiness.bluetoothOff);
    }
  }

  BleReadiness _setReadiness(BleReadiness value) {
    _readiness = value;
    notifyListeners();
    return value;
  }

  void _listenToAdapter() {
    _adapterSub ??= FlutterBluePlus.adapterState.listen((state) async {
      _adapterState = state;
      if (_users == 0) return;

      if (state == BluetoothAdapterState.on) {
        if (!_scanning) await startScan();
      } else if (state == BluetoothAdapterState.off) {
        _scanning = false;
        _sightings.clear();
        _setReadiness(BleReadiness.bluetoothOff);
      }
    });
  }

  /// Asks Android to switch Bluetooth on (shows the system dialog).
  Future<void> turnOnBluetooth() async {
    try {
      await FlutterBluePlus.turnOn();
    } catch (e) {
      _lastError = 'Could not switch Bluetooth on: $e';
      notifyListeners();
    }
  }

  Future<void> openLocationSettings() => Geolocator.openLocationSettings();

  Future<void> openAppPermissionSettings() => openAppSettings();

  // ---------------------------------------------------------------------
  // Scanning
  // ---------------------------------------------------------------------

  Future<void> startScan() async {
    if (_scanning || _starting) return;
    _starting = true;
    _lastError = null;

    try {
      final ready = await checkReadiness();
      if (ready != BleReadiness.ready) return;

      await _scanSub?.cancel();
      _scanSub = FlutterBluePlus.scanResults.listen(
        _onResults,
        onError: (Object e) {
          _lastError = e.toString();
          notifyListeners();
        },
      );

      await FlutterBluePlus.startScan(
        // No timeout: keep scanning until the screen is closed.
        androidScanMode: AndroidScanMode.lowLatency,
        androidUsesFineLocation: true,
        continuousUpdates: true,
        continuousDivisor: 1,
      );
      _scanning = true;
    } catch (e) {
      _scanning = false;
      _lastError = 'Scan failed: $e';
    } finally {
      _starting = false;
    }
    notifyListeners();
  }

  Future<void> stopScan() async {
    try {
      await FlutterBluePlus.stopScan();
    } catch (_) {}
    await _scanSub?.cancel();
    _scanSub = null;
    _scanning = false;
    notifyListeners();
  }

  /// Clears the list and starts over (pull-to-refresh / "Rescan").
  Future<void> rescan() async {
    _sightings.clear();
    notifyListeners();
    await stopScan();
    await startScan();
  }

  void _onResults(List<ScanResult> results) {
    final now = DateTime.now();
    var changed = false;

    for (final r in results) {
      final ad = r.advertisementData;
      final tagId = _tagIdFrom(ad);
      final remoteId = r.device.remoteId.str;
      final key = tagId ?? remoteId;

      var name = ad.advName.isNotEmpty ? ad.advName : r.device.platformName;
      if (tagId != null) {
        name = BarkTagProtocol.displayName(tagId);
      } else if (name.isEmpty) {
        name = 'Unknown device';
      }

      final sighting = _sightings.putIfAbsent(
        key,
        () => BeaconSighting(
          key: key,
          remoteId: remoteId,
          displayName: name,
          tagId: tagId,
          now: now,
        ),
      );

      // The cumulative result list repeats old entries - only use new ones.
      if (!r.timeStamp.isAfter(sighting.lastSampleTime)) continue;

      if (tagId != null) {
        final petName = _petNameFrom(ad);
        if (petName != null && petName.isNotEmpty) sighting.petName = petName;
      }

      sighting.addSample(r.rssi, r.timeStamp);
      changed = true;
    }

    if (changed) notifyListeners();
  }

  String? _tagIdFrom(AdvertisementData ad) {
    for (final guid in ad.serviceUuids) {
      final id = BarkTagProtocol.tagIdFromUuid(guid.toString());
      if (id != null) return id;
    }
    return null;
  }

  String? _petNameFrom(AdvertisementData ad) {
    final bytes = ad.manufacturerData[BarkTagProtocol.nameCompanyId];
    if (bytes == null || bytes.isEmpty) return null;
    try {
      return utf8.decode(bytes, allowMalformed: true).trim();
    } catch (_) {
      return null;
    }
  }

  void _onTick() {
    final now = DateTime.now();
    _sightings.removeWhere(
      (_, s) => s.isStale(now, const Duration(seconds: 20)),
    );
    for (final s in _sightings.values) {
      if (!s.isStale(now, lostTimeout)) s.recordHistory();
    }
    notifyListeners();
  }

  /// True when a tag has not been heard for [lostTimeout].
  bool isLost(BeaconSighting s) => s.isStale(DateTime.now(), lostTimeout);
}
