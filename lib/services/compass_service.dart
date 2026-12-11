import 'dart:async';

import 'package:flutter/services.dart';

import '../core/angle_utils.dart';

/// One compass sample.
class CompassReading {
  const CompassReading({required this.magneticHeading, required this.accuracy});

  /// Degrees clockwise from MAGNETIC north.
  final double magneticHeading;

  /// Android sensor accuracy: 0 unreliable, 1 low, 2 medium, 3 high.
  final int accuracy;

  bool get needsCalibration => accuracy <= 1;
}

/// Compass heading from the native HeadingSensor (Android).
class CompassService {
  CompassService._();
  static final CompassService instance = CompassService._();

  static const MethodChannel _method = MethodChannel('barkbeacon/heading');
  static const EventChannel _events = EventChannel('barkbeacon/heading_stream');

  Future<bool> isAvailable() async {
    try {
      return await _method.invokeMethod<bool>('isAvailable') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Magnetic declination (degrees, east positive) at a location. Adding it
  /// to a magnetic heading gives true heading, which matches GPS bearings.
  Future<double> declination(double lat, double lon, [double alt = 0]) async {
    try {
      final value = await _method.invokeMethod<double>('declination', {
        'lat': lat,
        'lon': lon,
        'alt': alt,
      });
      return value ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Stream<CompassReading> get readings {
    return _events.receiveBroadcastStream().map((event) {
      final map = Map<dynamic, dynamic>.from(event as Map);
      final heading = (map['heading'] as num).toDouble();
      final accuracy = (map['accuracy'] as num?)?.toInt() ?? 0;
      return CompassReading(
        magneticHeading: AngleUtils.normalize360(heading),
        accuracy: accuracy,
      );
    });
  }
}
