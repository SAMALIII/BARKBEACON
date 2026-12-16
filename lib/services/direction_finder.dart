import 'dart:math' as math;


import '../core/angle_utils.dart';

/// Result of the direction sweep.
class DirectionEstimate {
  const DirectionEstimate({required this.bearing, required this.confidence});

  /// Compass bearing (0-360, 0 = north) where the signal was strongest.
  final double bearing;

  /// 0..1 - how clear the signal peak is.
  final double confidence;
}

/// Finds the most likely DIRECTION of a tag using only RSSI + the compass.
///
/// A single Bluetooth antenna cannot measure direction directly. Instead the
/// user turns slowly on the spot: the app stores the signal strength for each
/// 10-degree compass sector (36 sectors). The sector where the signal is
/// strongest is the best guess of where the tag is - the phone and your body
/// block the signal when you face away from it.
class DirectionFinder {
  static const int binCount = 36;
  static const double binSize = 360 / binCount;

  final List<double?> _bins = List<double?>.filled(binCount, null);

  int get coveredBins => _bins.where((b) => b != null).length;

  /// 0..1 share of the full circle that has been swept.
  double get coverage => coveredBins / binCount;

  bool get hasData => coveredBins > 0;

  void reset() {
    for (var i = 0; i < binCount; i++) {
      _bins[i] = null;
    }
  }

  void addSample(double headingDegrees, double rssi) {
    final idx =
        (AngleUtils.normalize360(headingDegrees) / binSize).floor() % binCount;
    final old = _bins[idx];
    _bins[idx] = old == null ? rssi : 0.5 * old + 0.5 * rssi;
  }

  /// Signal strength per sector, normalised 0..1 (null = not swept yet).
  List<double?> get normalizedBins {
    final values = _bins.whereType<double>().toList();
    if (values.isEmpty) return List<double?>.filled(binCount, null);
    final lo = values.reduce(math.min);
    final hi = values.reduce(math.max);
    final span = math.max(hi - lo, 6.0);
    return _bins
        .map<double?>(
          (v) =>
              v == null ? null : ((v - lo) / span).clamp(0.0, 1.0).toDouble(),
        )
        .toList();
  }

  /// Returns null until enough of the circle was swept and a clear peak exists.
  DirectionEstimate? estimate() {
    final filled = coveredBins;
    if (filled < 12) return null; // less than a third of a full turn

    // Light circular smoothing (1-2-1) to remove single-sector noise.
    final smooth = List<double?>.filled(binCount, null);
    for (var i = 0; i < binCount; i++) {
      final c = _bins[i];
      if (c == null) continue;
      final l = _bins[(i + binCount - 1) % binCount];
      final r = _bins[(i + 1) % binCount];
      var sum = c * 2;
      var w = 2.0;
      if (l != null) {
        sum += l;
        w += 1;
      }
      if (r != null) {
        sum += r;
        w += 1;
      }
      smooth[i] = sum / w;
    }

    final values = smooth.whereType<double>().toList();
    final best = values.reduce(math.max);
    final mean = values.reduce((a, b) => a + b) / values.length;
    final spread = best - mean;
    if (spread < 2.5) return null; // no clear peak yet

    var x = 0.0;
    var y = 0.0;
    for (var i = 0; i < binCount; i++) {
      final v = smooth[i];
      if (v == null) continue;
      final weight = math.exp((v - best) / 2.0);
      if (weight < 0.15) continue;
      final angle = (i + 0.5) * binSize * math.pi / 180;
      x += weight * math.sin(angle);
      y += weight * math.cos(angle);
    }

    final bearing = AngleUtils.normalize360(math.atan2(x, y) * 180 / math.pi);
    final confidence =
        ((spread / 10).clamp(0.0, 1.0) * (filled / 24).clamp(0.0, 1.0));
    return DirectionEstimate(
      bearing: bearing,
      confidence: confidence.toDouble(),
    );
  }
}
