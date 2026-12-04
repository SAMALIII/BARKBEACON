import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

import '../app_colors.dart';
import '../services/ble_models.dart';
import '../services/ble_service.dart';
import '../services/compass_service.dart';
import '../services/direction_finder.dart';

/// Pet Radar.
///
/// * The dial rotates with the phone like a compass (N always points north).
/// * The pet blip's distance comes from the live Bluetooth RSSI.
/// * The pet blip's direction comes from the "turn slowly" sweep
///   ([DirectionFinder]); until then a GPS bearing is shown if the pet has a
///   saved location.
///
/// Existing callers keep working: [petName], [latitude], [longitude] and
/// [distance] are still optional. [tagId] is new - when it is null the radar
/// locks on to the strongest BarkBeacon tag it hears.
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

class _RadarScreenState extends State<RadarScreen>
    with SingleTickerProviderStateMixin {
  final BleService _ble = BleService.instance;
  final CompassService _compass = CompassService();
  final DirectionFinder _finder = DirectionFinder();

  late final AnimationController _sweep;
  Timer? _gpsTimer;

  String? _lockedKey;
  DateTime _lastFedSample = DateTime.fromMillisecondsSinceEpoch(0);
  ProximityLevel? _lastLevel;
  double? _gpsBearing;
  double? _gpsDistance;

  @override
  void initState() {
    super.initState();

    _sweep = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    )..repeat();

    _lockedKey = widget.tagId?.toLowerCase();

    _compass.start();
    _compass.addListener(_onCompass);
    _ble.addListener(_onBle);
    _ble.acquire();

    if (widget.latitude != null && widget.longitude != null) {
      _updateGps();
      _gpsTimer = Timer.periodic(
        const Duration(seconds: 4),
        (_) => _updateGps(),
      );
    }
  }

  @override
  void dispose() {
    _gpsTimer?.cancel();
    _sweep.dispose();
    _compass.removeListener(_onCompass);
    _compass.dispose();
    _ble.removeListener(_onBle);
    _ble.release();
    super.dispose();
  }

  // -------------------------------------------------------------------
  // Data
  // -------------------------------------------------------------------

  BeaconSighting? get _target {
    if (_lockedKey != null) return _ble.sightingFor(_lockedKey!);
    final tags = _ble.barkTags;
    return tags.isEmpty ? null : tags.first;
  }

  void _onCompass() {
    if (mounted) setState(() {});
  }

  void _onBle() {
    final target = _target;
    final heading = _compass.heading;

    if (target != null) {
      // Auto-lock onto the first tag so the sweep keeps one consistent tag.
      _lockedKey ??= target.key;

      // Feed each NEW reading + the heading at that moment to the sweep.
      if (heading != null && target.lastSampleTime.isAfter(_lastFedSample)) {
        _lastFedSample = target.lastSampleTime;
        _finder.addSample(heading, target.rawRssi.toDouble());
      }

      if (_lastLevel != null && _lastLevel != target.proximity) {
        HapticFeedback.mediumImpact();
      }
      _lastLevel = target.proximity;
    }

    if (mounted) setState(() {});
  }

  Future<void> _updateGps() async {
  final lat = widget.latitude;
  final lon = widget.longitude;

  if (lat == null || lon == null) return;

  try {
    // Check whether Location Services are enabled.
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();

    if (!serviceEnabled) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Please turn on Location Services.'),
          action: SnackBarAction(
            label: 'Settings',
            onPressed: () {
              Geolocator.openLocationSettings();
            },
          ),
        ),
      );
      return;
    }

    // Check current location permission.
    var permission = await Geolocator.checkPermission();

    // Request permission if it has not been granted.
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    // Permission was denied.
    if (permission == LocationPermission.denied) {
      return;
    }

    // Permission was permanently denied.
    if (permission == LocationPermission.deniedForever) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Location permission is permanently denied. Enable it in app settings.',
          ),
          action: SnackBarAction(
            label: 'Settings',
            onPressed: () {
              Geolocator.openAppSettings();
            },
          ),
        ),
      );
      return;
    }

    // Get the current phone location.
    final position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 6),
      ),
    );

    if (!mounted) return;

    setState(() {
      // Calculate bearing towards the saved pet location.
      _gpsBearing = CompassService.normalize(
        Geolocator.bearingBetween(
          position.latitude,
          position.longitude,
          lat,
          lon,
        ),
      );

      // Calculate distance towards the saved pet location.
      _gpsDistance = Geolocator.distanceBetween(
        position.latitude,
        position.longitude,
        lat,
        lon,
      );
    });
  } catch (e) {
    debugPrint('GPS update error: $e');
  }
}
  void _resetSweep() {
    setState(() {
      _finder.reset();
      _lastFedSample = DateTime.fromMillisecondsSinceEpoch(0);
    });
  }

  void _calibrateAtOneMetre() {
    final target = _target;
    if (target == null) return;
    Rssi.txPowerAt1m = target.smoothedRssi;
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Calibrated: ${target.smoothedRssi.toStringAsFixed(0)} dBm = 1 m',
        ),
      ),
    );
  }

  // -------------------------------------------------------------------
  // UI helpers
  // -------------------------------------------------------------------

  String get _searchingText => widget.petName == null
      ? 'Searching for the pet tag...'
      : 'Searching for ${widget.petName}\'s tag...';

  String _formatMeters(double m) {
    if (m >= 1000) return '${(m / 1000).toStringAsFixed(2)} km';
    if (m < 10) return '${m.toStringAsFixed(1)} m';
    return '${m.toStringAsFixed(0)} m';
  }

  String get _gpsDistanceText {
    final d = _gpsDistance ?? widget.distance;
    if (d == null) return 'Not available';
    return _formatMeters(d);
  }

  String get _formattedLocation {
    if (widget.latitude == null || widget.longitude == null) {
      return 'Not available';
    }
    return '${widget.latitude!.toStringAsFixed(5)}, '
        '${widget.longitude!.toStringAsFixed(5)}';
  }

  Widget _infoCard({
    required IconData icon,
    required String title,
    required String value,
    Color? valueColor,
  }) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        children: [
          Icon(icon, color: AppColors.secondaryBlue, size: 28),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.primaryNavy,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: TextStyle(
                    color: valueColor ?? AppColors.primaryNavy,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _stateBanner({
    required IconData icon,
    required String title,
    required String message,
    String? actionLabel,
    VoidCallback? onAction,
    Color color = AppColors.accentAmber,
  }) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.6)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryNavy,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  message,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.primaryNavy,
                  ),
                ),
              ],
            ),
          ),
          if (actionLabel != null)
            TextButton(onPressed: onAction, child: Text(actionLabel)),
        ],
      ),
    );
  }

  Widget? _readinessBanner() {
    switch (_ble.readiness) {
      case BleReadiness.ready:
        return null;
      case BleReadiness.bluetoothOff:
        return _stateBanner(
          icon: Icons.bluetooth_disabled,
          title: 'Bluetooth is off',
          message: 'Turn Bluetooth on to detect the pet tag.',
          actionLabel: 'Turn on',
          onAction: () => _ble.turnOnBluetooth(),
        );
      case BleReadiness.permissionDenied:
        return _stateBanner(
          icon: Icons.lock_outline,
          title: 'Permission needed',
          message: 'Allow Nearby devices and Location to scan for pet tags.',
          actionLabel: 'Allow',
          onAction: () => _ble.startScan(),
        );
      case BleReadiness.permissionPermanentlyDenied:
        return _stateBanner(
          icon: Icons.lock_outline,
          title: 'Permission blocked',
          message: 'Open app settings and allow Nearby devices + Location.',
          actionLabel: 'Settings',
          onAction: () => _ble.openAppPermissionSettings(),
        );
      case BleReadiness.locationOff:
        return _stateBanner(
          icon: Icons.location_off,
          title: 'Location is off',
          message: 'Android needs Location ON to scan for Bluetooth tags.',
          actionLabel: 'Open',
          onAction: () => _ble.openLocationSettings(),
        );
      case BleReadiness.unsupported:
        return _stateBanner(
          icon: Icons.error_outline,
          title: 'Bluetooth LE not supported',
          message: 'This phone cannot scan for Bluetooth Low Energy tags.',
          color: Colors.red,
        );
    }
  }

  // -------------------------------------------------------------------
  // Build
  // -------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final target = _target;
    final lost = target != null && _ble.isLost(target);
    final heading = _compass.heading;
    final estimate = _finder.estimate();

    final title = target?.title ?? widget.petName ?? 'Nearby Pet';
    final level = target?.proximity;

    final banner = _readinessBanner();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text(
          'Pet Radar',
          style: TextStyle(color: AppColors.white, fontWeight: FontWeight.bold),
        ),
        backgroundColor: AppColors.primaryNavy,
        iconTheme: const IconThemeData(color: AppColors.white),
        actions: [
          IconButton(
            tooltip: 'Calibrate: tag is 1 m away',
            icon: const Icon(Icons.tune),
            onPressed: target == null ? null : _calibrateAtOneMetre,
          ),
          IconButton(
            tooltip: 'Restart direction sweep',
            icon: const Icon(Icons.restart_alt),
            onPressed: _resetSweep,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            if (banner != null) banner,

            // ---- headline ------------------------------------------------
            Text(
              target == null
                  ? _searchingText
                  : lost
                  ? '$title - signal lost'
                  : '$title is nearby!',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.bold,
                color: AppColors.primaryNavy,
              ),
            ),
            const SizedBox(height: 8),
            if (level != null && !lost)
              _ProximityChip(level: level)
            else
              Text(
                target == null
                    ? 'Make sure the other phone is broadcasting as a pet tag.'
                    : 'Walk around to find the signal again.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.primaryNavy),
              ),

            const SizedBox(height: 18),

            // ---- the radar ----------------------------------------------
            LayoutBuilder(
              builder: (context, constraints) {
                final size = math.min(constraints.maxWidth, 340.0);
                return Center(
                  child: SizedBox(
                    width: size,
                    height: size,
                    child: AnimatedBuilder(
                      animation: _sweep,
                      builder: (context, _) {
                        return CustomPaint(
                          painter: _RadarPainter(
                            heading: heading ?? 0,
                            hasCompass: heading != null,
                            sweepAngle: _sweep.value * 2 * math.pi,
                            rssi: (target == null || lost)
                                ? null
                                : target.smoothedRssi,
                            tagBearing: estimate?.bearing,
                            tagConfidence: estimate?.confidence ?? 0,
                            gpsBearing: _gpsBearing,
                            sectors: _finder.normalizedBins,
                            pulse: _sweep.value,
                          ),
                        );
                      },
                    ),
                  ),
                );
              },
            ),

            const SizedBox(height: 10),
            _compassReadout(heading),
            const SizedBox(height: 14),

            _guidanceCard(target, lost, estimate),

            const SizedBox(height: 14),

            // ---- details -------------------------------------------------
            _infoCard(
              icon: Icons.pets,
              title: 'Pet Name',
              value: target?.title ?? widget.petName ?? 'Not available',
            ),
            _infoCard(
              icon: Icons.bluetooth_connected,
              title: 'Bluetooth signal (RSSI)',
              value: target == null || lost
                  ? 'No signal'
                  : '${target.smoothedRssi.toStringAsFixed(0)} dBm  '
                        '(raw ${target.rawRssi})',
              valueColor: level?.color,
            ),
            _infoCard(
              icon: Icons.social_distance,
              title: 'Estimated distance (Bluetooth)',
              value: target == null || lost
                  ? 'Not available'
                  : '~ ${_formatMeters(target.distanceMeters)}',
            ),
            if (widget.latitude != null) ...[
              _infoCard(
                icon: Icons.gps_fixed,
                title: 'Distance from you (GPS)',
                value: _gpsDistanceText,
              ),
              _infoCard(
                icon: Icons.location_on,
                title: 'Pet Location',
                value: _formattedLocation,
              ),
            ],

            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: AppColors.white,
                borderRadius: BorderRadius.circular(15),
              ),
              child: const Text(
                'Distance is an estimate from Bluetooth signal strength. '
                'Walls, your body and the phone angle change it, so use it '
                'as a "warmer / colder" guide.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.primaryNavy, fontSize: 12),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _compassReadout(double? heading) {
    if (!_compass.hasSensor) {
      return const Text(
        'This phone has no compass sensor - the dial will not rotate.',
        textAlign: TextAlign.center,
        style: TextStyle(color: Colors.red, fontSize: 12),
      );
    }
    if (heading == null) {
      return const Text(
        'Waiting for compass...',
        style: TextStyle(color: AppColors.primaryNavy, fontSize: 12),
      );
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.explore, size: 18, color: AppColors.secondaryBlue),
        const SizedBox(width: 6),
        Text(
          'Facing ${CompassService.cardinal(heading)}  '
          '${heading.toStringAsFixed(0)}\u00B0',
          style: const TextStyle(
            color: AppColors.primaryNavy,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _guidanceCard(
    BeaconSighting? target,
    bool lost,
    DirectionEstimate? estimate,
  ) {
    String headline;
    String detail;
    IconData icon;
    Color color = AppColors.secondaryBlue;

    if (target == null || lost) {
      headline = 'No Bluetooth signal';
      detail = 'Walk around slowly. Tags are heard from about 10-30 m.';
      icon = Icons.bluetooth_searching;
    } else {
      final trend = target.trendDb;
      String trendText;
      if (trend > 1.5) {
        trendText = 'Getting closer';
        icon = Icons.trending_up;
        color = const Color(0xFF16A34A);
      } else if (trend < -1.5) {
        trendText = 'Moving away';
        icon = Icons.trending_down;
        color = const Color(0xFFDC2626);
      } else {
        trendText = 'Signal steady';
        icon = Icons.trending_flat;
      }

      headline = '$trendText - ${target.proximity.label}';
      if (estimate == null) {
        detail = _compass.heading == null
            ? target.proximity.hint
            : 'Hold the phone flat and turn slowly on the spot '
                  '(${(_finder.coverage * 100).toStringAsFixed(0)}% swept) '
                  'to find the direction.';
      } else {
        final conf = (estimate.confidence * 100).toStringAsFixed(0);
        detail =
            'Pet is most likely towards '
            '${CompassService.cardinal(estimate.bearing)} '
            '(${estimate.bearing.toStringAsFixed(0)}\u00B0), confidence $conf%.';
      }
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 30),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  headline,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: AppColors.primaryNavy,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  detail,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.primaryNavy,
                  ),
                ),
              ],
            ),
          ),
        ],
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
