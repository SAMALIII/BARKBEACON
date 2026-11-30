import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../app_colors.dart';
import '../services/ble_pet_scanner.dart';

class RadarScreen extends StatefulWidget {
  final String? petName;
  final String? deviceId;
  final int? initialRssi;

  // Retained for compatibility with MapScreen's existing GPS-based navigation.
  final double? latitude;
  final double? longitude;
  final double? distance;

  const RadarScreen({
    super.key,
    this.petName,
    this.deviceId,
    this.initialRssi,
    this.latitude,
    this.longitude,
    this.distance,
  });

  @override
  State<RadarScreen> createState() => _RadarScreenState();
}

class _RadarScreenState extends State<RadarScreen> {
  final BlePetScanner _scanner = BlePetScanner();
  StreamSubscription<List<ScanResult>>? _subscription;
  Timer? _presenceTimer;

  int? _rssi;
  DateTime? _lastSeen;
  String _status = 'Connecting to pet tag...';
  double? _smoothedRssi;

  bool get _hasBluetoothTarget =>
      widget.deviceId != null && widget.deviceId!.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _rssi = widget.initialRssi;
    if (_rssi != null) {
      _smoothedRssi = _rssi!.toDouble();
      _lastSeen = DateTime.now();
      _status = 'Tag detected';
    }
    if (_hasBluetoothTarget) _startLiveTracking();
  }

  Future<void> _startLiveTracking() async {
    await _subscription?.cancel();
    _presenceTimer?.cancel();
    _subscription = _scanner.scanResults.listen((results) {
      for (final result in results) {
        if (result.device.remoteId.str == widget.deviceId) {
          if (!mounted) return;
          setState(() {
            // Smooth sudden RSSI jumps to make the proximity label less jumpy.
            _smoothedRssi = _smoothedRssi == null
                ? result.rssi.toDouble()
                : (_smoothedRssi! * 0.65) + (result.rssi * 0.35);
            _rssi = _smoothedRssi!.round();
            _lastSeen = DateTime.now();
            _status = 'Tag detected';
          });
        }
      }
    });

    _presenceTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!mounted) return;
      final last = _lastSeen;
      if (last == null ||
          DateTime.now().difference(last) > const Duration(seconds: 10)) {
        setState(() => _status = 'Tag out of range / signal lost');
      }
    });

    try {
      await _scanner.startScan(timeout: const Duration(minutes: 2));
    } catch (e) {
      if (mounted) {
        setState(() => _status =
            'Could not scan. Check Bluetooth is on and permissions are allowed.');
      }
      debugPrint('Radar BLE scan error: $e');
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _presenceTimer?.cancel();
    _scanner.stopScan();
    super.dispose();
  }

  String get _proximity {
    if (_rssi == null) return 'Unknown';
    if (_rssi! >= -60) return 'Near';
    if (_rssi! >= -75) return 'Medium';
    return 'Far';
  }

  String get _signalDescription {
    if (_rssi == null) return 'Waiting for a signal';
    return '$_rssi dBm • $_proximity';
  }

  String get _gpsDistance {
    if (widget.distance == null) return 'Not available';
    if (widget.distance! >= 1000) {
      return '${(widget.distance! / 1000).toStringAsFixed(2)} km';
    }
    return '${widget.distance!.toStringAsFixed(0)} m';
  }

  @override
  Widget build(BuildContext context) {
    final connected = _status == 'Tag detected';
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Pet Radar',
            style: TextStyle(
                color: AppColors.white, fontWeight: FontWeight.bold)),
        backgroundColor: AppColors.primaryNavy,
        iconTheme: const IconThemeData(color: AppColors.white),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const SizedBox(height: 8),
          Icon(
            connected ? Icons.radar : Icons.radar,
            size: 48,
            color: AppColors.secondaryBlue,
          ),
          const SizedBox(height: 10),
          Text(
            widget.petName ?? 'Nearby Pet',
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.bold,
                color: AppColors.primaryNavy),
          ),
          const SizedBox(height: 8),
          Center(
            child: Chip(
              avatar: Icon(
                connected ? Icons.bluetooth_connected : Icons.bluetooth_disabled,
                size: 18,
              ),
              label: Text(_status),
            ),
          ),
          const SizedBox(height: 18),
          _radarGraphic(),
          const SizedBox(height: 22),
          _infoCard(
            Icons.bluetooth,
            'Bluetooth signal',
            _signalDescription,
          ),
          _infoCard(
            Icons.social_distance,
            'Estimated proximity',
            _proximity,
          ),
          _infoCard(
            Icons.access_time,
            'Last detected',
            _lastSeen == null
                ? 'Not detected yet'
                : '${DateTime.now().difference(_lastSeen!).inSeconds} seconds ago',
          ),
          if (widget.latitude != null && widget.longitude != null)
            _infoCard(
              Icons.location_on,
              'Last reported GPS location',
              '${widget.latitude!.toStringAsFixed(5)}, '
                  '${widget.longitude!.toStringAsFixed(5)}',
            ),
          if (widget.distance != null)
            _infoCard(Icons.map, 'Distance to last-seen location', _gpsDistance),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Text(
              'Bluetooth proximity is an estimate based on signal strength. '
              'It is not an exact distance or GPS position. Walls, people, '
              'the pet tag battery and the phone can affect the signal.',
              style: TextStyle(fontSize: 12, color: AppColors.primaryNavy),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 12),
          if (!_hasBluetoothTarget)
            const Text(
              'Open this radar from a detected BarkTag in the Bluetooth Scanner to enable live tracking.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
          if (_hasBluetoothTarget)
            Center(
              child: TextButton.icon(
                onPressed: () async {
                  await _scanner.stopScan();
                  await _startLiveTracking();
                },
                icon: const Icon(Icons.refresh),
                label: const Text('Restart tracking'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _radarGraphic() {
    final active = _status == 'Tag detected';
    return SizedBox(
      height: 230,
      child: Center(
        child: SizedBox(
          width: 220,
          height: 220,
          child: Stack(
            alignment: Alignment.center,
            children: [
              for (final size in [210.0, 150.0, 90.0])
                Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.secondaryBlue.withValues(alpha: 0.035),
                    border: Border.all(
                      color: AppColors.secondaryBlue.withValues(
                          alpha: active ? 0.8 : 0.3),
                      width: 2,
                    ),
                  ),
                ),
              Icon(Icons.pets,
                  size: 42,
                  color: active
                      ? AppColors.primaryNavy
                      : Colors.blueGrey),
            ],
          ),
        ),
      ),
    );
  }

  Widget _infoCard(IconData icon, String title, String value) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        children: [
          Icon(icon, color: AppColors.secondaryBlue, size: 26),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        color: AppColors.primaryNavy, fontSize: 12)),
                const SizedBox(height: 4),
                Text(value,
                    style: const TextStyle(
                        color: AppColors.primaryNavy,
                        fontSize: 16,
                        fontWeight: FontWeight.bold)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
