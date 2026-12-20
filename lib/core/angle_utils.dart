import 'dart:math' as math;

/// Small helpers for compass angles (degrees, clockwise from north).
class AngleUtils {
  AngleUtils._();

  /// Normalise to [0, 360).
  static double normalize360(double degrees) {
    final value = degrees % 360.0;
    return value < 0 ? value + 360.0 : value;
  }

  /// Normalise to (-180, 180].
  static double normalize180(double degrees) {
    var value = normalize360(degrees);
    if (value > 180.0) value -= 360.0;
    return value;
  }

  /// Shortest signed rotation from [from] to [to] in (-180, 180].
  static double shortestDelta(double from, double to) =>
      normalize180(to - from);

  /// Move [current] toward [target] along the shortest path.
  /// [factor] 0..1 is how much of the gap to close.
  static double smoothToward(double current, double target, double factor) {
    return normalize360(current + shortestDelta(current, target) * factor);
  }

  static double toRadians(double degrees) => degrees * math.pi / 180.0;

  /// "N", "NE", "E" ...
  static String cardinal(double degrees) {
    const names = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
    final index = ((normalize360(degrees) + 22.5) ~/ 45) % 8;
    return names[index];
  }
}
