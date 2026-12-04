import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../services/ble_pet_scanner.dart';
import 'radar_screen.dart';

class BluetoothScannerScreen extends StatefulWidget {
  const BluetoothScannerScreen({super.key});

  static const Color primaryBlue = Color(0xFF4169E1);
  static const Color lightBlue = Color(0xFFEAF4FF);

  final BlePetScanner _scanner = BlePetScanner();
  final Map<String, ScanResult> _devices = {};
  StreamSubscription<List<ScanResult>>? _resultsSubscription;
  StreamSubscription<BluetoothAdapterState>? _adapterSubscription;
  StreamSubscription<bool>? _scanningSubscription;

  BluetoothAdapterState _adapterState = BluetoothAdapterState.unknown;
  bool _isScanning = false;
  bool _permissionOrScanError = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _listenForBluetooth();
    _startScanning();
  }

  void _listenForBluetooth() {
    _resultsSubscription = _scanner.scanResults.listen((results) {
      if (!mounted) return;
      setState(() {
        for (final result in results) {
          _devices[result.device.remoteId.str] = result;
        }
      });
    });

    _adapterSubscription = _scanner.adapterState.listen((state) {
      if (!mounted) return;
      setState(() {
        _adapterState = state;
        if (state != BluetoothAdapterState.on) {
          _message = state == BluetoothAdapterState.off
              ? 'Bluetooth is turned off. Please turn it on.'
              : 'Bluetooth is not ready. Check your device settings.';
        } else if (_message?.contains('Bluetooth') ?? false) {
          _message = null;
        }
      });
    });

    _scanningSubscription = _scanner.scanningState.listen((scanning) {
      if (mounted) setState(() => _isScanning = scanning);
    });
  }

  Future<void> _startScanning() async {
    setState(() {
      _permissionOrScanError = false;
      _message = null;
    });
    try {
      final permissionGranted = await _scanner.requestPermissions();
      if (!permissionGranted) {
        setState(() => _message =
            'Bluetooth permission is required. Allow it in app settings.');
        return;
      }
      final state = await _scanner.currentAdapterState();
      if (state != BluetoothAdapterState.on) {
        setState(() {
          _adapterState = state;
          _message = 'Please enable Bluetooth to scan for BarkTags.';
        });
        return;
      }
      await _scanner.startScan(timeout: const Duration(seconds: 25));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _permissionOrScanError = true;
        _message =
            'Could not start scanning. Check Bluetooth permissions and try again.';
      });
      debugPrint('BLE scan error: $e');
    }
  }

  Future<void> _stopScanning() async {
    try {
      await _scanner.stopScan();
    } catch (e) {
      debugPrint('BLE stop scan error: $e');
    }
  }

  @override
  void dispose() {
    _resultsSubscription?.cancel();
    _adapterSubscription?.cancel();
    _scanningSubscription?.cancel();
    _scanner.stopScan();
    super.dispose();
  }

  List<ScanResult> get _compatibleDevices => _devices.values
      .where(_scanner.isCompatiblePetTag)
      .toList()
    ..sort((a, b) => b.rssi.compareTo(a.rssi));

  List<ScanResult> get _otherDevices => _devices.values
      .where((result) => !_scanner.isCompatiblePetTag(result))
      .toList()
    ..sort((a, b) => b.rssi.compareTo(a.rssi));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,

      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        foregroundColor: Colors.black,
        centerTitle: true,
        title: const Text('Bluetooth Scanner',
            style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            tooltip: 'Scan again',
            onPressed: _startScanning,
            icon: const Icon(Icons.refresh),
          ),
        ),
      ),

      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: lightBlue,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFF8CB4E8)),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _adapterState == BluetoothAdapterState.on
                              ? Icons.bluetooth_searching
                              : Icons.bluetooth_disabled,
                          color: primaryBlue,
                          size: 30,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _isScanning
                                    ? 'Scanning for nearby devices'
                                    : 'Bluetooth scan stopped',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _message ??
                                    'Keep the pet tag powered on and nearby. Scan results update while scanning.',
                                style: const TextStyle(
                                    fontSize: 12, color: Colors.black54),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Compatible BarkTags (${compatible.length})',
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _isScanning ? _stopScanning : _startScanning,
                        icon: Icon(_isScanning ? Icons.stop : Icons.search),
                        label: Text(_isScanning ? 'Stop' : 'Scan'),
                      ),
                    ],
                  ),
                  if (compatible.isEmpty)
                    _emptyCard(
                      _isScanning
                          ? 'No compatible BarkTag detected yet.'
                          : 'No BarkTag found. Start scanning and check that your tag is powered on.',
                    )
                  else
                    ...compatible.map((result) => _deviceTile(result, true)),
                  const SizedBox(height: 18),
                  const Text('Other Bluetooth Devices',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  if (_otherDevices.isEmpty)
                    _emptyCard('Other nearby devices will appear here.')
                  else
                    ..._otherDevices.take(8).map((r) => _deviceTile(r, false)),
                  const SizedBox(height: 12),
                  const Text(
                    'Only devices advertising a name beginning with “BarkTag” are treated as compatible pet tags. Update this rule to match your actual beacon hardware.',
                    style: TextStyle(fontSize: 11, color: Colors.black54),
                  ),
                ],
              ),
            ),
            const _ScannerBottomBar(),
          ],
        ),
      ),
    );
  }

  Widget _emptyCard(String text) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.grey.shade50,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.black12),
        ),
        child: Text(text, style: const TextStyle(color: Colors.black54)),
      );

  Widget _deviceTile(ScanResult result, bool isPetTag) {
    final rssi = result.rssi;
    final proximity = _scanner.proximityFor(rssi);
    final name = _scanner.deviceName(result);
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        side: BorderSide(
            color: isPetTag ? const Color(0xFF8CB4E8) : Colors.black12),
        borderRadius: BorderRadius.circular(15),
      ),
      child: ListTile(
        leading: Icon(
          isPetTag ? Icons.pets : Icons.bluetooth,
          color: primaryBlue,
        ),
        title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          'RSSI: $rssi dBm  •  $proximity\nID: ${result.device.remoteId.str}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 11),
        ),
        trailing: isPetTag
            ? const Icon(Icons.chevron_right, color: primaryBlue)
            : const Icon(Icons.signal_cellular_alt, color: Colors.blueGrey),
        onTap: isPetTag
            ? () async {
                await _stopScanning();
                if (!mounted) return;
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => RadarScreen(
                      petName: name,
                      deviceId: result.device.remoteId.str,
                      initialRssi: rssi,
                    ),
                  ),
                );
              }
            : null,
      ),
    );
  }
}

class _TagLimitNote extends StatelessWidget {
  const _TagLimitNote();

  @override
  Widget build(BuildContext context) {
    return const Text(
      'Bluetooth can only find a pet that wears a BarkBeacon-compatible '
      'broadcasting tag. A phone cannot identify a pet just from nearby '
      'Bluetooth devices.',
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 11, color: Colors.black45),
    );
  }
}

class _ScannerBottomBar extends StatelessWidget {
  const _ScannerBottomBar();

  @override
  Widget build(BuildContext context) {
    return BottomNavigationBar(
      currentIndex: 2,
      type: BottomNavigationBarType.fixed,
      selectedItemColor: const Color(0xFF4169E1),
      unselectedItemColor: Colors.blueGrey,
      items: const [
        BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
        BottomNavigationBarItem(
            icon: Icon(Icons.map_outlined), label: 'Map'),
        BottomNavigationBarItem(
            icon: Icon(Icons.bluetooth_searching), label: 'Scanner'),
        BottomNavigationBarItem(icon: Icon(Icons.person), label: 'Profile'),
      ],
      onTap: (index) {
        switch (index) {
          case 0:
            Navigator.pushAndRemoveUntil(
              context,
              MaterialPageRoute(builder: (_) => const HomeScreen()),
              (route) => false,
            );
            break;
          case 1:
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (_) => const MapScreen()),
            );
            break;
          case 2:
            break; // already on the scanner
          case 3:
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (_) => const ProfileScreen()),
            );
            break;
        }
      },
    );
  }
}