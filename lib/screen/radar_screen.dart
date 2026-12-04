import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../app_colors.dart';
import '../services/ble_pet_scanner.dart';

class RadarScreen extends StatefulWidget {
  final String? petName;
  final double? latitude;
  final double? longitude;
  final double? distance;
  final String? tagId;

  const RadarScreen({
    super.key,
    this.petName,
    this.latitude,
    this.longitude,
    this.distance,
    this.tagId,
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

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}

class _ProximityChip extends StatelessWidget {
  const _ProximityChip({required this.level});

  final ProximityLevel level;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: level.color,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        level.label.toUpperCase(),
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.2,
        ),
      ),
    );
  }
}

/// Draws the compass-style radar.
///
/// Angles: the compass dial is drawn in "world" coordinates and then rotated
/// by -heading, so north on the dial always points to real north while the
/// phone's forward direction is always the top of the screen.
class _RadarPainter extends CustomPainter {
  _RadarPainter({
    required this.heading,
    required this.hasCompass,
    required this.sweepAngle,
    required this.rssi,
    required this.tagBearing,
    required this.tagConfidence,
    required this.gpsBearing,
    required this.sectors,
    required this.pulse,
  });

  final double heading; // degrees
  final bool hasCompass;
  final double sweepAngle; // radians, 0..2pi, screen frame
  final double? rssi; // null = no signal
  final double? tagBearing; // compass degrees
  final double tagConfidence;
  final double? gpsBearing; // compass degrees
  final List<double?> sectors;
  final double pulse; // 0..1

  static const Color _bg = Color(0xFF0B1B38);
  static const Color _line = Color(0xFF3B82F6);
  static const Color _glow = Color(0xFF38BDF8);

  /// Screen angle (radians, 0 = up, clockwise) for a compass bearing.
  double _screenAngle(double bearingDeg) =>
      (bearingDeg - heading) * math.pi / 180;

  Offset _polar(Offset c, double r, double screenAngle) => Offset(
    c.dx + r * math.sin(screenAngle),
    c.dy - r * math.cos(screenAngle),
  );

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final outer = size.width / 2 - 4;
    final dialRadius = outer - 26; // room for the rotating degree labels

    // ---- background disc -------------------------------------------------
    canvas.drawCircle(
      c,
      outer,
      Paint()
        ..shader = const RadialGradient(colors: [Color(0xFF12335F), _bg])
            .createShader(Rect.fromCircle(center: c, radius: outer)),
    );
    canvas.drawCircle(
      c,
      outer,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = _line,
    );

    // ---- direction sweep heat arcs (world frame, rotate with dial) --------
    final sectorPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.butt;
    for (var i = 0; i < sectors.length; i++) {
      final v = sectors[i];
      if (v == null) continue;
      final startBearing = i * (360 / sectors.length);
      final start = _screenAngle(startBearing) - math.pi / 2;
      final sweepRad = (360 / sectors.length) * math.pi / 180;
      sectorPaint.color = Color.lerp(
        const Color(0xFF1E3A8A),
        const Color(0xFF22C55E),
        v,
      )!.withValues(alpha: 0.35 + 0.65 * v);
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: dialRadius + 8),
        start,
        sweepRad,
        false,
        sectorPaint,
      );
    }

    // ---- range rings (Near / Medium / Far) --------------------------------
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = _line.withValues(alpha: 0.7);
    final nearR = dialRadius * Rssi.nearRingFraction;
    final midR = dialRadius * Rssi.mediumRingFraction;
    canvas.drawCircle(c, nearR, ringPaint);
    canvas.drawCircle(c, midR, ringPaint);
    canvas.drawCircle(c, dialRadius, ringPaint);

    _drawRingLabel(canvas, c, nearR, 'NEAR');
    _drawRingLabel(canvas, c, midR, 'MEDIUM');
    _drawRingLabel(canvas, c, dialRadius, 'FAR');

    // ---- rotating compass ticks + labels ----------------------------------
    for (var deg = 0; deg < 360; deg += 10) {
      final a = _screenAngle(deg.toDouble());
      final isMajor = deg % 90 == 0;
      final isMid = deg % 30 == 0;
      final len = isMajor ? 14.0 : (isMid ? 9.0 : 5.0);
      canvas.drawLine(
        _polar(c, dialRadius - len, a),
        _polar(c, dialRadius, a),
        Paint()
          ..strokeWidth = isMajor ? 2.5 : 1.2
          ..color = deg == 0
              ? const Color(0xFFEF4444)
              : Colors.white.withValues(alpha: isMid ? 0.9 : 0.45),
      );
    }

    const cardinals = {0: 'N', 90: 'E', 180: 'S', 270: 'W'};
    cardinals.forEach((deg, label) {
      final a = _screenAngle(deg.toDouble());
      _drawText(
        canvas,
        label,
        _polar(c, dialRadius + 14, a),
        fontSize: 16,
        color: deg == 0 ? const Color(0xFFEF4444) : Colors.white,
        bold: true,
      );
    });
    for (final deg in [45, 135, 225, 315]) {
      final labels = {45: 'NE', 135: 'SE', 225: 'SW', 315: 'NW'};
      _drawText(
        canvas,
        labels[deg]!,
        _polar(c, dialRadius + 14, _screenAngle(deg.toDouble())),
        fontSize: 10,
        color: Colors.white70,
      );
    }

    // ---- cross hairs ------------------------------------------------------
    final cross = Paint()
      ..strokeWidth = 1
      ..color = _line.withValues(alpha: 0.35);
    canvas.drawLine(
      Offset(c.dx - dialRadius, c.dy),
      Offset(c.dx + dialRadius, c.dy),
      cross,
    );
    canvas.drawLine(
      Offset(c.dx, c.dy - dialRadius),
      Offset(c.dx, c.dy + dialRadius),
      cross,
    );

    // ---- sweeping beam (screen frame, fades behind the leading edge) -------
    const wedges = 28;
    const wedgeWidth = 0.045; // radians per wedge (~72 deg trail in total)
    final lead = sweepAngle - math.pi / 2; // canvas angle: 0 = east, clockwise
    for (var i = 0; i < wedges; i++) {
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: dialRadius),
        lead - (i + 1) * wedgeWidth,
        wedgeWidth,
        true,
        Paint()..color = _glow.withValues(alpha: 0.32 * (1 - i / wedges)),
      );
    }
    canvas.drawLine(
      c,
      _polar(c, dialRadius, sweepAngle),
      Paint()
        ..strokeWidth = 2
        ..color = _glow.withValues(alpha: 0.9),
    );

    // ---- GPS bearing marker (amber triangle on the rim) --------------------
    if (gpsBearing != null) {
      _drawRimTriangle(
        canvas,
        c,
        dialRadius,
        _screenAngle(gpsBearing!),
        AppColors.accentAmber,
      );
    }

    // ---- direction estimate cone ------------------------------------------
    if (tagBearing != null && rssi != null) {
      final a = _screenAngle(tagBearing!);
      final cone = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFF22C55E)
            .withValues(alpha: 0.5 + 0.4 * tagConfidence);
      canvas.drawLine(c, _polar(c, dialRadius, a), cone);
    }

    // ---- pet blip ----------------------------------------------------------
    if (rssi != null) {
      final fraction = Rssi.radarFraction(rssi!);
      final r = dialRadius * fraction;
      final level = Rssi.classify(rssi!);
      final color = level.color;

      if (tagBearing != null) {
        final pos = _polar(c, r, _screenAngle(tagBearing!));
        _drawBlip(canvas, pos, color);
      } else {
        // Direction unknown yet: show a pulsing ring at the right distance
        // so the user can already see Near / Medium / Far.
        final ringPulse = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = color.withValues(alpha: 0.9 - 0.5 * pulse);
        canvas.drawCircle(c, r, ringPulse);
        canvas.drawCircle(
          c,
          r + 10 * pulse,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = color.withValues(alpha: 0.4 * (1 - pulse)),
        );
        _drawText(
          canvas,
          'turn slowly to find direction',
          Offset(c.dx, c.dy + dialRadius * 0.18),
          fontSize: 10,
          color: Colors.white70,
        );
      }
    }

    // ---- centre: you -------------------------------------------------------
    canvas.drawCircle(c, 9, Paint()..color = Colors.white);
    canvas.drawCircle(c, 5, Paint()..color = _line);

    // Fixed "phone forward" marker at the top of the screen.
    final top = Path()
      ..moveTo(c.dx, c.dy - outer + 2)
      ..lineTo(c.dx - 8, c.dy - outer + 18)
      ..lineTo(c.dx + 8, c.dy - outer + 18)
      ..close();
    canvas.drawPath(top, Paint()..color = Colors.white);

    if (!hasCompass) {
      _drawText(
        canvas,
        'no compass',
        Offset(c.dx, c.dy + dialRadius * 0.55),
        fontSize: 11,
        color: Colors.redAccent,
      );
    }
  }

  void _drawBlip(Canvas canvas, Offset pos, Color color) {
    final grow = 6 + 10 * pulse;
    canvas.drawCircle(
      pos,
      grow,
      Paint()..color = color.withValues(alpha: 0.35 * (1 - pulse)),
    );
    canvas.drawCircle(pos, 11, Paint()..color = color);
    canvas.drawCircle(
      pos,
      11,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.white,
    );
    // little paw-ish dot
    canvas.drawCircle(pos, 3.5, Paint()..color = Colors.white);
  }

  void _drawRimTriangle(
    Canvas canvas,
    Offset c,
    double radius,
    double screenAngle,
    Color color,
  ) {
    final tip = _polar(c, radius - 2, screenAngle);
    final left = _polar(c, radius - 18, screenAngle - 0.09);
    final right = _polar(c, radius - 18, screenAngle + 0.09);
    final path = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(left.dx, left.dy)
      ..lineTo(right.dx, right.dy)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  void _drawRingLabel(Canvas canvas, Offset c, double r, String text) {
    // Always drawn upright on the lower-right, not rotating with the dial.
    final pos = Offset(c.dx + r * 0.707 + 2, c.dy + r * 0.707 + 2);
    _drawText(canvas, text, pos, fontSize: 8, color: Colors.white54);
  }

  void _drawText(
    Canvas canvas,
    String text,
    Offset center, {
    double fontSize = 12,
    Color color = Colors.white,
    bool bold = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: bold ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _RadarPainter old) => true;
}
