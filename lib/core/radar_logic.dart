import 'dart:math' as math;

import 'angle_utils.dart';

/// Pure helpers used by the Radar screen (unit-tested).
class RadarLogic {
  RadarLogic._();

  /// Selectable outer-ring ranges in metres.
  static const List<double> rangeSteps = [
    5, 10, 25, 50, 100, 250, 500, 1000, 2500, 5000, 10000, 25000,
  ];

  /// Smallest range whose outer ring still shows the target comfortably.
  static double rangeFor(double? distanceMeters) {
    if (distanceMeters == null) return 10;
    for (final step in rangeSteps) {
      if (distanceMeters <= step * 0.85) return step;
    }
    return rangeSteps.last;
  }

  /// Angle of the target relative to where the phone points, (-180, 180].
  /// Negative = to the left, positive = to the right.
  static double relativeAngle(double bearing, double heading) =>
      AngleUtils.normalize180(bearing - heading);

  static String turnInstruction(double relative) {
    final a = relative.abs();
    if (a <= 15) return 'Straight ahead';
    if (a >= 150) return 'Turn around';
    final side = relative > 0 ? 'right' : 'left';
    if (a <= 45) return 'Slightly $side (${a.round()}°)';
    return 'Turn $side ${a.round()}°';
  }

  static String formatDistance(double? meters) {
    if (meters == null) return '—';
    if (meters < 10) return '${meters.toStringAsFixed(1)} m';
    if (meters < 1000) return '${meters.round()} m';
    return '${(meters / 1000).toStringAsFixed(2)} km';
  }

  /// Compass bearing from point A to point B in degrees [0, 360).
  /// (Pure-Dart so it can be tested; the app uses Geolocator at runtime.)
  static double bearingDegrees(double lat1, double lon1, double lat2, double lon2) {
    final phi1 = AngleUtils.toRadians(lat1);
    final phi2 = AngleUtils.toRadians(lat2);
    final dLon = AngleUtils.toRadians(lon2 - lon1);
    final y = math.sin(dLon) * math.cos(phi2);
    final x = math.cos(phi1) * math.sin(phi2) - math.sin(phi1) * math.cos(phi2) * math.cos(dLon);
    return AngleUtils.normalize360(math.atan2(y, x) * 180.0 / math.pi);
  }
}
