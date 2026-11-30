import 'dart:async';
import 'dart:io';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

/// Small wrapper around FlutterBluePlus so screens share one BLE implementation.
class BlePetScanner {
  Stream<List<ScanResult>> get scanResults => FlutterBluePlus.scanResults;
  Stream<BluetoothAdapterState> get adapterState =>
      FlutterBluePlus.adapterState;
  Stream<bool> get scanningState => FlutterBluePlus.isScanning;

  Future<BluetoothAdapterState> currentAdapterState() =>
      FlutterBluePlus.adapterState.first;

  Future<bool> requestPermissions() async {
    if (Platform.isAndroid) {
      final scan = await Permission.bluetoothScan.request();
      final connect = await Permission.bluetoothConnect.request();
      // Android 11 and older need location permission for BLE discovery.
      await Permission.locationWhenInUse.request();
      return scan.isGranted && connect.isGranted;
    }
    if (Platform.isIOS) {
      final bluetooth = await Permission.bluetooth.request();
      return bluetooth.isGranted;
    }
    return true;
  }

  Future<void> startScan({
    Duration timeout = const Duration(seconds: 20),
  }) async {
    if (await FlutterBluePlus.isScanning.first) return;
    await FlutterBluePlus.startScan(
      timeout: timeout,
      androidUsesFineLocation: true,
    );
  }

  Future<void> stopScan() async {
    if (await FlutterBluePlus.isScanning.first) {
      await FlutterBluePlus.stopScan();
    }
  }

  /// BarkBeacon identifies only tags broadcasting its agreed tag name prefix.
  /// Change this prefix to match the real hardware tag's advertised name.
  bool isCompatiblePetTag(ScanResult result) {
    final name = result.advertisementData.advName.isNotEmpty
        ? result.advertisementData.advName
        : result.device.platformName;
    return name.toLowerCase().startsWith('barktag');
  }

  String deviceName(ScanResult result) {
    final advertised = result.advertisementData.advName;
    final platform = result.device.platformName;
    if (advertised.isNotEmpty) return advertised;
    if (platform.isNotEmpty) return platform;
    return 'Unnamed BLE device';
  }

  String proximityFor(int rssi) {
    if (rssi >= -60) return 'Near';
    if (rssi >= -75) return 'Medium';
    return 'Far';
  }
}
