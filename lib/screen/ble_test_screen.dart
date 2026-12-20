
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_colors.dart';
import '../core/proximity.dart';
import '../services/ble_service.dart';

/// Bluetooth testing evidence.
///
/// Captures RSSI readings at measured distances and exports the results as CSV.
class BleTestScreen extends StatefulWidget {
  const BleTestScreen({super.key});

  @override
  State<BleTestScreen> createState() => _BleTestScreenState();
}

class _TestRow {
  _TestRow({
    required this.trueDistance,
    required this.samples,
    required this.avg,
    required this.min,
    required this.max,
    required this.level,
    required this.estimate,
    required this.time,
    required this.tag,
  });

  final double trueDistance;
  final int samples;
  final double avg;
  final int min;
  final int max;
  final ProximityLevel level;
  final double estimate;
  final DateTime time;
  final String tag;
}

class _BleTestScreenState extends State<BleTestScreen> {
  final BleScanService _ble = BleScanService.instance;

  static const List<double> _distances = [0.5, 1, 2, 3, 5, 8, 10, 15];
  static const int _captureSeconds = 5;

  final List<_TestRow> _rows = [];
  double _selected = 1;
  bool _capturing = false;
  int _elapsed = 0;

  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _ble.acquire();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ble.release();
    super.dispose();
  }

  BleDevice? get _target {
    final tags = _ble.tags;
    return tags.isEmpty ? null : tags.first;
  }

  void _capture() {
    final first = _target;
    if (first == null || _capturing) return;

    final key = first.key;
    final samples = <int>[];
    var lastTime = DateTime.fromMillisecondsSinceEpoch(0);

    setState(() {
      _capturing = true;
      _elapsed = 0;
    });

    var ticks = 0;

    _timer = Timer.periodic(const Duration(milliseconds: 200), (timer) {
      ticks++;

      final device = _ble.deviceByKey(key);

      if (device != null && device.lastSeen.isAfter(lastTime)) {
        lastTime = device.lastSeen;
        samples.add(device.rssi);
      }

      if (ticks % 5 == 0 && mounted) {
        setState(() => _elapsed = ticks ~/ 5);
      }

      if (ticks >= _captureSeconds * 5) {
        timer.cancel();

        final latestDevice = _ble.deviceByKey(key) ?? first;
        _finish(latestDevice, samples);
      }
    });
  }

  void _finish(BleDevice tag, List<int> samples) {
    if (!mounted) return;

    if (samples.isEmpty) {
      setState(() => _capturing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No signal received - try again.')),
      );
      return;
    }

    final avg = samples.reduce((a, b) => a + b) / samples.length;
    final lo = samples.reduce((a, b) => a < b ? a : b);
    final hi = samples.reduce((a, b) => a > b ? a : b);

    final estimate = estimateDistanceMeters(
      avg,
      txPowerAt1m: _ble.txPowerAt1m,
    );

    final level = classifyProximity(estimate);

    setState(() {
      _capturing = false;
      _rows.add(
        _TestRow(
          trueDistance: _selected,
          samples: samples.length,
          avg: avg,
          min: lo,
          max: hi,
          level: level,
          estimate: estimate,
          time: DateTime.now(),
          tag: tag.displayName,
        ),
      );
    });
  }

  String _csv() {
    final b = StringBuffer(
      'time,tag,true_distance_m,samples,avg_rssi_dbm,min_rssi,max_rssi,'
      'class,estimated_distance_m\n',
    );

    for (final r in _rows) {
      b.writeln(
        '${r.time.toIso8601String()},${r.tag},${r.trueDistance},'
        '${r.samples},${r.avg.toStringAsFixed(1)},${r.min},${r.max},'
        '${r.level.label},${r.estimate.toStringAsFixed(1)}',
      );
    }

    return b.toString();
  }

  Future<void> _copyCsv() async {
    await Clipboard.setData(ClipboardData(text: _csv()));

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Test results copied (CSV).')),
    );
  }

  Color _levelColor(ProximityLevel level) {
    switch (level) {
      case ProximityLevel.near:
        return Colors.green;
      case ProximityLevel.medium:
        return Colors.orange;
      case ProximityLevel.far:
        return Colors.red;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text(
          'Bluetooth Test Evidence',
          style: TextStyle(
            color: AppColors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: AppColors.primaryNavy,
        iconTheme: const IconThemeData(color: AppColors.white),
        actions: [
          IconButton(
            tooltip: 'Copy CSV',
            icon: const Icon(Icons.copy),
            onPressed: _rows.isEmpty ? null : _copyCsv,
          ),
          IconButton(
            tooltip: 'Clear table',
            icon: const Icon(Icons.delete_outline),
            onPressed: _rows.isEmpty
                ? null
                : () => setState(_rows.clear),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: _ble,
        builder: (context, _) {
          final target = _target;

          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              _liveCard(target),
              const SizedBox(height: 14),
              _controlsCard(target),
              const SizedBox(height: 14),
              _tableCard(),
            ],
          );
        },
      ),
    );
  }

  Widget _card({required Widget child}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(15),
        ),
        child: child,
      );

  Widget _liveCard(BleDevice? target) {
    if (target == null) {
      return _card(
        child: const Text(
          'No BarkBeacon tag in range. Start "Use this phone as a pet tag" '
          'on the other phone.',
          style: TextStyle(color: AppColors.primaryNavy),
        ),
      );
    }

    final color = _levelColor(target.level);

    return _card(
      child: Row(
        children: [
          Icon(Icons.bluetooth_connected, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  target.displayName,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryNavy,
                  ),
                ),
                Text(
                  'raw ${target.rssi} dBm   smoothed '
                  '${target.smoothedRssi.toStringAsFixed(1)} dBm   '
                  '~${target.distanceMeters.toStringAsFixed(1)} m',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.primaryNavy,
                  ),
                ),
              ],
            ),
          ),
          Text(
            target.level.label.toUpperCase(),
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _controlsCard(BleDevice? target) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Real distance between the two phones',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: AppColors.primaryNavy,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final d in _distances)
                ChoiceChip(
                  label: Text('${d % 1 == 0 ? d.toInt() : d} m'),
                  selected: _selected == d,
                  onSelected: _capturing
                      ? null
                      : (_) => setState(() => _selected = d),
                ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton.icon(
              onPressed: (target == null || _capturing) ? null : _capture,
              icon: const Icon(Icons.fiber_manual_record),
              label: Text(
                _capturing
                    ? 'Capturing... $_elapsed / $_captureSeconds s'
                    : 'Capture $_captureSeconds-second sample',
              ),
            ),
          ),
          if (_capturing) ...[
            const SizedBox(height: 10),
            LinearProgressIndicator(
              value: _elapsed / _captureSeconds,
            ),
          ],
        ],
      ),
    );
  }

  Widget _tableCard() {
    if (_rows.isEmpty) {
      return _card(
        child: const Text(
          'No samples yet. Measure a distance with a tape, stand there, '
          'pick it above and press Capture. Repeat for several distances.',
          style: TextStyle(color: AppColors.primaryNavy),
        ),
      );
    }

    return _card(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columnSpacing: 18,
          headingRowHeight: 40,
          dataRowMinHeight: 36,
          dataRowMaxHeight: 40,
          columns: const [
            DataColumn(label: Text('Real m')),
            DataColumn(label: Text('Avg dBm')),
            DataColumn(label: Text('Min/Max')),
            DataColumn(label: Text('n')),
            DataColumn(label: Text('Class')),
            DataColumn(label: Text('Est. m')),
          ],
          rows: [
            for (final r in _rows)
              DataRow(
                cells: [
                  DataCell(Text('${r.trueDistance}')),
                  DataCell(Text(r.avg.toStringAsFixed(1))),
                  DataCell(Text('${r.min} / ${r.max}')),
                  DataCell(Text('${r.samples}')),
                  DataCell(
                    Text(
                      r.level.label,
                      style: TextStyle(
                        color: _levelColor(r.level),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  DataCell(Text(r.estimate.toStringAsFixed(1))),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
