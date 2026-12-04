import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_compass/flutter_compass.dart';

/// Live, smoothed compass heading (0-360 degrees, 0 = magnetic north).
///
/// The radar uses it to rotate its dial while the phone is turned, exactly
/// like a compass. Smoothing handles the 359 -> 0 wrap-around correctly.
class CompassService extends ChangeNotifier {
  CompassService();

  StreamSubscription<CompassEvent>? _sub;
  double? _heading;
  bool _hasSensor = true;
  double? _accuracy;

  /// Smoothed heading in degrees, or null until the first reading arrives.
  double? get heading => _heading;

  /// False when the phone has no compass / magnetometer.
  bool get hasSensor => _hasSensor;

  /// Reported sensor accuracy (degrees) when available.
  double? get accuracy => _accuracy;

  void start() {
    if (_sub != null) return;

    final stream = FlutterCompass.events;
    if (stream == null) {
      _hasSensor = false;
      notifyListeners();
      return;
    }

    _sub = stream.listen(
      (event) {
        final raw = event.heading;
        if (raw == null) return;

        final target = normalize(raw);
        final current = _heading;
        if (current == null) {
          _heading = target;
        } else {
          // Low-pass filter along the shortest way round the circle.
          final diff = shortestDiff(target, current);
          _heading = normalize(current + diff * 0.25);
        }
        _accuracy = event.accuracy;
        notifyListeners();
      },
      onError: (_) {
        _hasSensor = false;
        notifyListeners();
      },
    );
  }

  void stop() {
    _sub?.cancel();
    _sub = null;
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }

  /// Wraps any angle into 0 <= a < 360.
  static double normalize(double degrees) {
    final v = degrees % 360;
    return v < 0 ? v + 360 : v;
  }

  /// Signed shortest difference (-180..180) from [from] to [to].
  static double shortestDiff(double to, double from) {
    var d = (to - from) % 360;
    if (d > 180) d -= 360;
    if (d < -180) d += 360;
    return d;
  }

  /// "N", "NE", "E" ... for a heading.
  static String cardinal(double degrees) {
    const names = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
    final idx = ((normalize(degrees) + 22.5) ~/ 45) % 8;
    return names[idx];
  }
}
