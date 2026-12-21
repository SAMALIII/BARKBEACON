import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Identifies a BarkBeacon pet tag inside a BLE advertisement.
///
/// A tag broadcasts a 128-bit service UUID whose last 4 hex digits are the
/// tag id, e.g. tag "1234" -> bd5b0000-0b4e-4bea-a0c0-000000001234.
/// A scanner therefore recognises a BarkBeacon tag purely from its
/// advertisement - no pairing or connection is needed.
class BarkTagProtocol {
  BarkTagProtocol._();

  static const String uuidPrefix = 'bd5b0000-0b4e-4bea-a0c0-00000000';

  /// Manufacturer-data company id used in the scan response (pet name).
  static const int nameCompanyId = 0xFFFF;

  static final RegExp _pattern = RegExp(
    r'^bd5b0000-0b4e-4bea-a0c0-00000000([0-9a-f]{4})$',
  );

  static String serviceUuidFor(String tagId) =>
      '$uuidPrefix${tagId.toLowerCase()}';

  /// Returns the tag id when [uuid] is a BarkBeacon tag UUID, otherwise null.
  static String? tagIdFromUuid(String uuid) {
    final match = _pattern.firstMatch(uuid.toLowerCase());
    return match?.group(1);
  }

  static bool isValidTagId(String value) =>
      RegExp(r'^[0-9a-fA-F]{4}$').hasMatch(value);

  static String displayName(String tagId) => 'BarkTag_${tagId.toUpperCase()}';
}

/// Near / Medium / Far classification (project requirement #5).
enum ProximityLevel { near, medium, far }

extension ProximityLevelX on ProximityLevel {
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

  Color get color {
    switch (this) {
      case ProximityLevel.near:
        return const Color(0xFF16A34A); // green
      case ProximityLevel.medium:
        return const Color(0xFFF59E0B); // amber
      case ProximityLevel.far:
        return const Color(0xFFDC2626); // red
    }
  }

  /// 3 = strongest, 1 = weakest (used for signal bars).
  int get bars {
    switch (this) {
      case ProximityLevel.near:
        return 3;
      case ProximityLevel.medium:
        return 2;
      case ProximityLevel.far:
        return 1;
    }
  }

  String get hint {
    switch (this) {
      case ProximityLevel.near:
        return 'Very close - look around you';
      case ProximityLevel.medium:
        return 'Getting closer - keep moving';
      case ProximityLevel.far:
        return 'Far away - walk around to find the signal';
    }
  }
}

/// All RSSI -> proximity maths lives here so it is easy to explain and test.
class Rssi {
  Rssi._();

  /// RSSI (dBm) at or above this value is classed as Near.
  static const double nearThreshold = -62;

  /// RSSI at or above this value (and below Near) is Medium; weaker is Far.
  static const double mediumThreshold = -78;

  /// Dead-band (dB) so a value hovering on a boundary does not flicker.
  static const double hysteresis = 2;

  /// Strongest / weakest values mapped onto the radar (centre -> rim).
  static const double radarStrongest = -40;
  static const double radarWeakest = -95;

  /// Calibration: RSSI measured at 1 metre. Can be re-calibrated in the app.
  static double txPowerAt1m = -59;

  /// Path-loss exponent (2 = free space, 2.0-3.0 typical indoors).
  static const double pathLossExponent = 2.2;

  static ProximityLevel classify(double rssi) {
    if (rssi >= nearThreshold) return ProximityLevel.near;
    if (rssi >= mediumThreshold) return ProximityLevel.medium;
    return ProximityLevel.far;
  }

  /// Same as [classify] but sticky around the boundaries.
  static ProximityLevel classifyWithHysteresis(
    double rssi,
    ProximityLevel current,
  ) {
    switch (current) {
      case ProximityLevel.near:
        if (rssi >= nearThreshold - hysteresis) return ProximityLevel.near;
        return rssi < mediumThreshold - hysteresis
            ? ProximityLevel.far
            : ProximityLevel.medium;
      case ProximityLevel.medium:
        if (rssi >= nearThreshold + hysteresis) return ProximityLevel.near;
        if (rssi < mediumThreshold - hysteresis) return ProximityLevel.far;
        return ProximityLevel.medium;
      case ProximityLevel.far:
        if (rssi >= nearThreshold + hysteresis) return ProximityLevel.near;
        if (rssi >= mediumThreshold + hysteresis) return ProximityLevel.medium;
        return ProximityLevel.far;
    }
  }

  /// Log-distance path-loss model:  d = 10 ^ ((txPower - rssi) / (10 * n))
  /// This is only an ESTIMATE - walls, bodies and phone orientation change RSSI.
  static double estimateDistanceMeters(double rssi) {
    final exponent = (txPowerAt1m - rssi) / (10 * pathLossExponent);
    final meters = math.pow(10, exponent).toDouble();
    return meters.clamp(0.1, 50.0).toDouble();
  }

  /// 0.0 (centre of radar) ... 1.0 (outer rim). Ring boundaries line up with
  /// the Near / Medium thresholds so the picture agrees with the label.
  static double radarFraction(double rssi) {
    final f =
        ((-rssi) - (-radarStrongest)) / ((-radarWeakest) - (-radarStrongest));
    return f.clamp(0.06, 1.0).toDouble();
  }

  static double get nearRingFraction => radarFraction(nearThreshold);
  static double get mediumRingFraction => radarFraction(mediumThreshold);

  static double median(List<int> values) {
    final sorted = [...values]..sort();
    final mid = sorted.length ~/ 2;
    if (sorted.length.isOdd) return sorted[mid].toDouble();
    return (sorted[mid - 1] + sorted[mid]) / 2.0;
  }
}

/// One BLE device seen by the scanner (a BarkBeacon tag or any other device).
class BeaconSighting {
  BeaconSighting({
    required this.key,
    required this.remoteId,
    required this.displayName,
    this.tagId,
    this.petName,
    required DateTime now,
  }) : firstSeen = now,
       lastSeen = now,
       lastSampleTime = DateTime.fromMillisecondsSinceEpoch(0);

  /// Stable key: the tag id for BarkBeacon tags, otherwise the BLE address.
  final String key;
  final String remoteId;
  String displayName;
  final String? tagId;
  String? petName;

  final DateTime firstSeen;
  DateTime lastSeen;
  DateTime lastSampleTime;

  int rawRssi = -100;
  double smoothedRssi = -100;
  int sampleCount = 0;

  final List<int> _window = [];
  ProximityLevel _level = ProximityLevel.far;

  /// Smoothed RSSI sampled about once per second (used for the trend arrow).
  final List<double> history = [];

  bool get isBarkTag => tagId != null;
  ProximityLevel get proximity => _level;
  double get distanceMeters => Rssi.estimateDistanceMeters(smoothedRssi);

  String get title {
    if (isBarkTag && petName != null && petName!.trim().isNotEmpty) {
      return petName!.trim();
    }
    return displayName;
  }

  bool isStale(DateTime now, Duration timeout) =>
      now.difference(lastSeen) > timeout;

  /// Process a new RSSI reading:
  /// 1. keep the last 5 raw values and take the median (removes spikes),
  /// 2. exponential moving average of that median (removes jitter),
  /// 3. classify with hysteresis.
  void addSample(int rssi, DateTime now) {
    rawRssi = rssi;
    lastSeen = now;
    lastSampleTime = now;
    sampleCount++;

    _window.add(rssi);
    if (_window.length > 5) _window.removeAt(0);
    final med = Rssi.median(_window);

    if (sampleCount == 1) {
      smoothedRssi = med;
      _level = Rssi.classify(smoothedRssi);
    } else {
      const alpha = 0.35;
      smoothedRssi = alpha * med + (1 - alpha) * smoothedRssi;
      _level = Rssi.classifyWithHysteresis(smoothedRssi, _level);
    }
  }

  void recordHistory() {
    history.add(smoothedRssi);
    if (history.length > 12) history.removeAt(0);
  }

  /// Positive = getting closer, negative = moving away (in dB over ~4 s).
  double get trendDb {
    if (history.length < 4) return 0;
    final recent = history.sublist(history.length - 2);
    final older = history.sublist(
      math.max(0, history.length - 6),
      history.length - 2,
    );
    if (older.isEmpty) return 0;
    final recentAvg = recent.reduce((a, b) => a + b) / recent.length;
    final olderAvg = older.reduce((a, b) => a + b) / older.length;
    return recentAvg - olderAvg;
  }
}
