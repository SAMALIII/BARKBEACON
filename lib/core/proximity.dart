import 'dart:math' as math;

import 'constants.dart';

/// Near / Medium / Far classification.
enum ProximityLevel { near, medium, far }

/// "Hot / cold" feedback while walking.
enum SignalTrend { warmer, colder, steady }

extension ProximityLevelText on ProximityLevel {
  String get label {
    switch (this) {
      case ProximityLevel.near:
        return 'Near';
      case ProximityLevel.medium:
        return 'Medium';
      case ProximityLevel.far:
        return 'Far';
    }
  }
}

/// One-dimensional Kalman filter used to smooth noisy RSSI readings.
class RssiSmoother {
  RssiSmoother({this.processNoise = 1.0, this.measurementNoise = 16.0});

  final double processNoise;
  final double measurementNoise;

  double? _estimate;
  double _errorCovariance = 1.0;

  double? get value => _estimate;

  double update(int rssi) {
    final measurement = rssi.toDouble();
    final current = _estimate;
    if (current == null) {
      _estimate = measurement;
      return measurement;
    }

    // Large jumps (multipath spikes) are trusted less.
    final noise = (measurement - current).abs() > 20
        ? measurementNoise * 4
        : measurementNoise;

    _errorCovariance += processNoise;
    final gain = _errorCovariance / (_errorCovariance + noise);
    final next = current + gain * (measurement - current);
    _errorCovariance = (1 - gain) * _errorCovariance;
    _estimate = next;
    return next;
  }

  void reset() {
    _estimate = null;
    _errorCovariance = 1.0;
  }
}

/// Log-distance path loss model:  d = 10 ^ ((txPower - rssi) / (10 * n)).
double estimateDistanceMeters(
  double rssi, {
  int txPowerAt1m = BleConstants.defaultTxPowerAt1m,
  double pathLossExponent = BleConstants.pathLossExponent,
}) {
  final exponent = (txPowerAt1m - rssi) / (10 * pathLossExponent);
  final distance = math.pow(10, exponent).toDouble();
  return distance.clamp(0.1, 100.0).toDouble();
}

/// Converts a distance to Near / Medium / Far with hysteresis so the label
/// does not flicker when the distance hovers around a boundary.
ProximityLevel classifyProximity(
  double meters, {
  ProximityLevel? previous,
  double hysteresis = 0.15,
}) {
  const near = BleConstants.nearMaxMeters;
  const medium = BleConstants.mediumMaxMeters;

  ProximityLevel plain(double d) {
    if (d <= near) return ProximityLevel.near;
    if (d <= medium) return ProximityLevel.medium;
    return ProximityLevel.far;
  }

  final raw = plain(meters);
  if (previous == null || previous == raw) return raw;

  // Only switch if we are clearly past the boundary.
  double boundary;
  if ((previous == ProximityLevel.near && raw == ProximityLevel.medium) ||
      (previous == ProximityLevel.medium && raw == ProximityLevel.near)) {
    boundary = near;
  } else {
    boundary = medium;
  }
  final margin = boundary * hysteresis;
  if ((meters - boundary).abs() < margin) return previous;
  return raw;
}

/// 0..4 signal bars from a smoothed RSSI value.
int signalBars(double rssi) {
  if (rssi >= -60) return 4;
  if (rssi >= -72) return 3;
  if (rssi >= -84) return 2;
  if (rssi >= -95) return 1;
  return 0;
}

/// Keeps a short history of smoothed RSSI to decide warmer / colder.
class TrendTracker {
  TrendTracker({
    this.window = const Duration(seconds: 4),
    this.thresholdDb = 2.0,
  });

  final Duration window;
  final double thresholdDb;
  final List<_Sample> _samples = [];

  void add(double rssi, DateTime time) {
    _samples.add(_Sample(time, rssi));
    _samples.removeWhere((s) => time.difference(s.time) > window);
  }

  SignalTrend get trend {
    if (_samples.length < 6) return SignalTrend.steady;
    final third = _samples.length ~/ 3;
    double mean(Iterable<_Sample> items) =>
        items.map((s) => s.rssi).reduce((a, b) => a + b) / items.length;
    final oldest = mean(_samples.take(third));
    final newest = mean(_samples.skip(_samples.length - third));
    final diff = newest - oldest;
    if (diff >= thresholdDb) return SignalTrend.warmer;
    if (diff <= -thresholdDb) return SignalTrend.colder;
    return SignalTrend.steady;
  }

  void clear() => _samples.clear();
}

class _Sample {
  _Sample(this.time, this.rssi);
  final DateTime time;
  final double rssi;
}

/// BLE gives only signal strength, not direction. While the user turns around
/// (or walks), we remember the signal strength seen at each compass heading.
/// The heading with the strongest signal is a rough estimate of where the tag
/// is (the user's body and the antenna pattern attenuate the signal in other
/// directions). Experimental: it is shown with a confidence value.
class DirectionEstimator {
  DirectionEstimator({
    this.bins = 24,
    this.expiry = const Duration(seconds: 20),
  })  : _values = List<double?>.filled(bins, null),
        _stamps = List<DateTime?>.filled(bins, null);

  final int bins;
  final Duration expiry;
  final List<double?> _values;
  final List<DateTime?> _stamps;

  double get _binWidth => 360.0 / bins;

  int _indexFor(double heading) {
    final h = heading % 360.0;
    final normalised = h < 0 ? h + 360.0 : h;
    return (normalised / _binWidth).floor() % bins;
  }

  void add(double heading, double rssi, DateTime time) {
    final index = _indexFor(heading);
    final old = _values[index];
    final stamp = _stamps[index];
    final fresh = old != null && stamp != null && time.difference(stamp) <= expiry;
    _values[index] = fresh ? old * 0.6 + rssi * 0.4 : rssi;
    _stamps[index] = time;
  }

  List<double> _freshValues(DateTime now) {
    final result = <double>[];
    for (var i = 0; i < bins; i++) {
      final v = _values[i];
      final s = _stamps[i];
      if (v != null && s != null && now.difference(s) <= expiry) {
        result.add(v);
      }
    }
    return result;
  }

  /// Fraction (0..1) of the full circle that has fresh data.
  double coverage(DateTime now) => _freshValues(now).length / bins;

  /// Best heading in degrees or null if there is not enough data.
  double? bestHeading(DateTime now) {
    final fresh = _freshValues(now);
    if (fresh.length < bins ~/ 4) return null; // need >= 90 degrees of data

    final sorted = [...fresh]..sort();
    final median = sorted[sorted.length ~/ 2];
    final maxValue = sorted.last;
    if (maxValue - median < 3.0) return null; // no clear peak

    final floor = sorted.first;
    double sumX = 0;
    double sumY = 0;
    for (var i = 0; i < bins; i++) {
      final v = _values[i];
      final s = _stamps[i];
      if (v == null || s == null || now.difference(s) > expiry) continue;
      // Only the strong half contributes, weighted by how strong it is.
      if (v < median) continue;
      final weight = (v - floor) + 0.1;
      final angle = (i + 0.5) * _binWidth * math.pi / 180.0;
      sumX += weight * math.sin(angle);
      sumY += weight * math.cos(angle);
    }
    if (sumX == 0 && sumY == 0) return null;
    var degrees = math.atan2(sumX, sumY) * 180.0 / math.pi;
    if (degrees < 0) degrees += 360.0;
    return degrees;
  }

  /// 0..1 confidence combining peak contrast and circle coverage.
  double confidence(DateTime now) {
    final fresh = _freshValues(now);
    if (fresh.length < bins ~/ 4) return 0;
    final sorted = [...fresh]..sort();
    final contrast = (sorted.last - sorted[sorted.length ~/ 2]) / 10.0;
    return (contrast.clamp(0.0, 1.0) * (0.4 + 0.6 * coverage(now)))
        .clamp(0.0, 1.0)
        .toDouble();
  }

  void reset() {
    for (var i = 0; i < bins; i++) {
      _values[i] = null;
      _stamps[i] = null;
    }
  }
}
