import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../core/constants.dart';
import '../core/proximity.dart';
import 'app_prefs.dart';
import 'ble_permissions.dart';

/// One Bluetooth device (or pet tag) seen while scanning.
class BleDevice {
  BleDevice({
    required this.key,
    required this.remoteId,
    required DateTime now,
  })  : firstSeen = now,
        lastSeen = now;

  /// `tag:<tagId>` for BarkBeacon tags, otherwise the Bluetooth address.
  final String key;
  final String remoteId;

  String name = '';
  String? tagId;

  /// Custom name broadcast by the tag (Tag Mode), if any.
  String? tagName;
  bool isTag = false;
  bool simulated = false;

  int rssi = -100;
  double smoothedRssi = -100;
  double distanceMeters = 100;
  ProximityLevel level = ProximityLevel.far;

  DateTime firstSeen;
  DateTime lastSeen;

  final RssiSmoother _smoother = RssiSmoother();
  final TrendTracker _trendTracker = TrendTracker();

  SignalTrend get trend => _trendTracker.trend;

  bool isOutOfRange(DateTime now) =>
      now.difference(lastSeen) > BleConstants.outOfRangeAfter;

  String get displayName {
    if (isTag && tagName != null && tagName!.isNotEmpty) return tagName!;
    if (isTag && tagId != null) return 'BarkTag $tagId';
    if (name.isNotEmpty) return name;
    return 'Unknown device';
  }

  void ingest({
    required int newRssi,
    required DateTime now,
    required int txPowerAt1m,
  }) {
    rssi = newRssi;
    smoothedRssi = _smoother.update(newRssi);
    distanceMeters = estimateDistanceMeters(
      smoothedRssi,
      txPowerAt1m: txPowerAt1m,
    );
    level = classifyProximity(distanceMeters, previous: level);
    _trendTracker.add(smoothedRssi, now);
    lastSeen = now;
  }

  /// Recompute distance after the calibration value changed.
  void recompute(int txPowerAt1m) {
    distanceMeters = estimateDistanceMeters(
      smoothedRssi,
      txPowerAt1m: txPowerAt1m,
    );
    level = classifyProximity(distanceMeters, previous: level);
  }
}

/// Shared BLE scanner. Screens call [acquire] when they become visible and
/// [release] when they are hidden; scanning only runs while somebody needs it.
class BleScanService extends ChangeNotifier {
  BleScanService._();
  static final BleScanService instance = BleScanService._();

  final Map<String, BleDevice> _devices = {};

  StreamSubscription<List<ScanResult>>? _resultsSub;
  StreamSubscription<BluetoothAdapterState>? _adapterSub;
  Timer? _tick;
  Timer? _simTimer;

  int _users = 0;
  bool _starting = false;

  BleReadiness readiness = BleReadiness.ready;
  bool scanning = false;

  int txPowerAt1m = BleConstants.defaultTxPowerAt1m;

  // --- simulation (for emulators / QA without a second phone) ---------------
  bool simulationEnabled = false;
  double simulatedRssi = -70;
  static const String simulatedTagId = 'SIM001';

  // ---------------------------------------------------------------------------
  // Device lists
  // ---------------------------------------------------------------------------

  List<BleDevice> get tags {
    final list = _devices.values.where((d) => d.isTag).toList()
      ..sort((a, b) {
        final aGone = a.isOutOfRange(DateTime.now());
        final bGone = b.isOutOfRange(DateTime.now());
        if (aGone != bGone) return aGone ? 1 : -1;
        return b.smoothedRssi.compareTo(a.smoothedRssi);
      });
    return list;
  }

  List<BleDevice> get otherDevices {
    final list = _devices.values
        .where((d) => !d.isTag && d.name.isNotEmpty)
        .toList()
      ..sort((a, b) => b.smoothedRssi.compareTo(a.smoothedRssi));
    return list;
  }

  int get unnamedCount =>
      _devices.values.where((d) => !d.isTag && d.name.isEmpty).length;

  BleDevice? deviceByKey(String? key) => key == null ? null : _devices[key];

  BleDevice? deviceForTagId(String? tagId) {
    if (tagId == null) return null;
    return _devices['tag:$tagId'];
  }

  BleDevice? get strongestTag {
    final now = DateTime.now();
    BleDevice? best;
    for (final d in _devices.values) {
      if (!d.isTag || d.isOutOfRange(now)) continue;
      if (best == null || d.smoothedRssi > best.smoothedRssi) best = d;
    }
    return best;
  }

  // ---------------------------------------------------------------------------
  // Lifecycle
  // ---------------------------------------------------------------------------

  Future<void> acquire() async {
    _users++;
    if (_users == 1) {
      await _start();
    }
  }

  void release() {
    if (_users == 0) return;
    _users--;
    if (_users == 0) {
      _stop();
    }
  }

  /// Re-check permissions / Bluetooth and start scanning again.
  Future<void> retry() async {
    if (_users == 0) return;
    await _start();
  }

  Future<void> _start() async {
    if (_starting) return;
    _starting = true;
    try {
      final stored = await AppPrefs.txPower();
      if (stored != null) txPowerAt1m = stored;

      _tick ??= Timer.periodic(const Duration(milliseconds: 400), (_) => _onTick());
      _syncSimulationTimer();

      readiness = await BlePermissions.checkForScanning();
      notifyListeners();
      if (readiness != BleReadiness.ready) {
        scanning = false;
        return;
      }

      _adapterSub ??= FlutterBluePlus.adapterState.listen((state) {
        if (_users == 0) return;
        if (state == BluetoothAdapterState.on) {
          if (!scanning) _beginScan();
        } else if (state == BluetoothAdapterState.off) {
          scanning = false;
          readiness = BleReadiness.bluetoothOff;
          notifyListeners();
        }
      });

      await _beginScan();
    } finally {
      _starting = false;
    }
  }

  Future<void> _beginScan() async {
    try {
      await _resultsSub?.cancel();
      _resultsSub = FlutterBluePlus.scanResults.listen(
        _onResults,
        onError: (Object e) => debugPrint('BLE scan stream error: $e'),
      );

      await FlutterBluePlus.startScan(
        continuousUpdates: true,
        oneByOne: true,
        androidScanMode: AndroidScanMode.lowLatency,
        androidUsesFineLocation: true,
      );
      scanning = true;
      readiness = BleReadiness.ready;
    } catch (e) {
      debugPrint('Could not start BLE scan: $e');
      scanning = false;
    }
    notifyListeners();
  }

  void _stop() {
    _tick?.cancel();
    _tick = null;
    _simTimer?.cancel();
    _simTimer = null;
    _resultsSub?.cancel();
    _resultsSub = null;
    _adapterSub?.cancel();
    _adapterSub = null;
    scanning = false;
    _devices.clear();
    try {
      FlutterBluePlus.stopScan();
    } catch (_) {}
  }

  // ---------------------------------------------------------------------------
  // Incoming advertisements
  // ---------------------------------------------------------------------------

  void _onResults(List<ScanResult> results) {
    final now = DateTime.now();
    for (final r in results) {
      // The stream re-emits the last result when listening starts; skip old ones.
      if (now.difference(r.timeStamp).inSeconds > 2) continue;

      final adv = r.advertisementData;
      final name = adv.advName.isNotEmpty ? adv.advName : r.device.platformName;

      final hasServiceUuid = adv.serviceUuids.any(
        (g) => g.toString().toLowerCase() == BleConstants.serviceUuid,
      );
      final nameMatches = name.startsWith(BleConstants.namePrefix);

      String? tagId;
      final manufacturer = adv.manufacturerData[BleConstants.manufacturerId];
      if (manufacturer != null && manufacturer.isNotEmpty) {
        final text = String.fromCharCodes(manufacturer);
        if (RegExp(r'^[A-Z0-9]{3,8}$').hasMatch(text)) tagId = text;
      }

      String? tagName;
      final nameBytes = adv.manufacturerData[BleConstants.nameManufacturerId];
      if (nameBytes != null && nameBytes.isNotEmpty) {
        tagName = utf8.decode(nameBytes, allowMalformed: true).trim();
      }

      final isTag = hasServiceUuid || nameMatches;
      _ingest(
        tagName: isTag ? tagName : null,
        remoteId: r.device.remoteId.str,
        name: name,
        isTag: isTag,
        tagId: isTag ? tagId : null,
        rssi: r.rssi,
        now: now,
      );
    }
  }

  void _ingest({
    required String remoteId,
    required String name,
    required bool isTag,
    required String? tagId,
    String? tagName,
    required int rssi,
    required DateTime now,
    bool simulated = false,
  }) {
    final key = (isTag && tagId != null) ? 'tag:$tagId' : remoteId;
    final device = _devices.putIfAbsent(
      key,
      () => BleDevice(key: key, remoteId: remoteId, now: now),
    );
    if (name.isNotEmpty) device.name = name;
    device.isTag = isTag;
    device.tagId = tagId ?? device.tagId;
    if (tagName != null && tagName.isNotEmpty) device.tagName = tagName;
    device.simulated = simulated;
    device.ingest(newRssi: rssi, now: now, txPowerAt1m: txPowerAt1m);
  }

  void _onTick() {
    final now = DateTime.now();
    _devices.removeWhere((key, d) {
      final age = now.difference(d.lastSeen);
      return d.isTag
          ? age > BleConstants.forgetAfter
          : age > const Duration(seconds: 15);
    });
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Calibration
  // ---------------------------------------------------------------------------

  /// Use the current smoothed RSSI of [device] as the "1 metre" reference.
  Future<void> calibrateAtOneMetre(BleDevice device) async {
    txPowerAt1m = device.smoothedRssi.round().clamp(-100, -30).toInt();
    await AppPrefs.saveTxPower(txPowerAt1m);
    for (final d in _devices.values) {
      d.recompute(txPowerAt1m);
    }
    notifyListeners();
  }

  Future<void> resetCalibration() async {
    txPowerAt1m = BleConstants.defaultTxPowerAt1m;
    await AppPrefs.saveTxPower(txPowerAt1m);
    for (final d in _devices.values) {
      d.recompute(txPowerAt1m);
    }
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Simulation mode
  // ---------------------------------------------------------------------------

  void setSimulation(bool enabled) {
    simulationEnabled = enabled;
    if (!enabled) {
      _devices.removeWhere((key, d) => d.simulated);
    }
    _syncSimulationTimer();
    notifyListeners();
  }

  void setSimulatedRssi(double value) {
    simulatedRssi = value;
  }

  void _syncSimulationTimer() {
    _simTimer?.cancel();
    _simTimer = null;
    if (!simulationEnabled || _users == 0) return;

    final random = math.Random();
    _simTimer = Timer.periodic(const Duration(milliseconds: 300), (_) {
      final noise = (random.nextDouble() - 0.5) * 6; // +-3 dB
      _ingest(
        remoteId: 'SIMULATED',
        name: '${BleConstants.namePrefix}_SIM',
        isTag: true,
        tagId: simulatedTagId,
        rssi: (simulatedRssi + noise).round(),
        now: DateTime.now(),
        simulated: true,
      );
    });
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }
}
