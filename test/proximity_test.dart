import 'dart:math' as math;

import 'package:barkbeacon/core/proximity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('estimateDistanceMeters', () {
    test('equals 1 m at the calibration RSSI', () {
      expect(estimateDistanceMeters(-65), closeTo(1.0, 0.01));
    });

    test('grows as the signal gets weaker', () {
      expect(estimateDistanceMeters(-75), closeTo(2.51, 0.05));
      expect(estimateDistanceMeters(-90), closeTo(10.0, 0.1));
      expect(estimateDistanceMeters(-90), greaterThan(estimateDistanceMeters(-70)));
    });

    test('respects a custom calibration', () {
      expect(
        estimateDistanceMeters(-79, txPowerAt1m: -59, pathLossExponent: 2.0),
        closeTo(10.0, 0.01),
      );
    });

    test('is clamped to a sane range', () {
      expect(estimateDistanceMeters(-20), 0.1);
      expect(estimateDistanceMeters(-200), 100.0);
    });
  });

  group('classifyProximity', () {
    test('Near / Medium / Far without history', () {
      expect(classifyProximity(2), ProximityLevel.near);
      expect(classifyProximity(5), ProximityLevel.medium);
      expect(classifyProximity(12), ProximityLevel.far);
    });

    test('hysteresis stops flicker near a boundary', () {
      expect(
        classifyProximity(3.2, previous: ProximityLevel.near),
        ProximityLevel.near,
      );
      expect(
        classifyProximity(4.0, previous: ProximityLevel.near),
        ProximityLevel.medium,
      );
    });
  });

  test('signalBars maps RSSI to 0..4 bars', () {
    expect(signalBars(-55), 4);
    expect(signalBars(-65), 3);
    expect(signalBars(-80), 2);
    expect(signalBars(-90), 1);
    expect(signalBars(-100), 0);
  });

  group('RssiSmoother', () {
    test('first value passes through, constant input stays constant', () {
      final s = RssiSmoother();
      expect(s.update(-70), -70);
      for (var i = 0; i < 30; i++) {
        s.update(-70);
      }
      expect(s.value, closeTo(-70, 0.001));
    });

    test('a single multipath spike barely moves the estimate', () {
      final s = RssiSmoother();
      for (var i = 0; i < 30; i++) {
        s.update(-70);
      }
      expect(s.update(-40), lessThan(-65));
    });
  });

  group('TrendTracker', () {
    test('rising signal = warmer, falling = colder, flat = steady', () {
      final start = DateTime(2026, 1, 1);

      final warm = TrendTracker();
      for (var i = 0; i < 12; i++) {
        warm.add(-80 + i * 1.8, start.add(Duration(milliseconds: i * 250)));
      }
      expect(warm.trend, SignalTrend.warmer);

      final cold = TrendTracker();
      for (var i = 0; i < 12; i++) {
        cold.add(-60 - i * 1.8, start.add(Duration(milliseconds: i * 250)));
      }
      expect(cold.trend, SignalTrend.colder);

      final flat = TrendTracker();
      for (var i = 0; i < 12; i++) {
        flat.add(-70, start.add(Duration(milliseconds: i * 250)));
      }
      expect(flat.trend, SignalTrend.steady);
    });

    test('too little data is steady', () {
      final t = TrendTracker()..add(-70, DateTime(2026));
      expect(t.trend, SignalTrend.steady);
    });
  });

  group('DirectionEstimator', () {
    test('finds the heading where the signal is strongest', () {
      final estimator = DirectionEstimator();
      final now = DateTime(2026, 1, 1);

      // Signal peaks when the phone points at 90 degrees (east).
      for (var i = 0; i < 144; i++) {
        final heading = (i * 5) % 360;
        final rssi =
            -60 - 12 * (1 - math.cos((heading - 90) * math.pi / 180)) / 2;
        estimator.add(heading.toDouble(), rssi, now);
      }

      final best = estimator.bestHeading(now)!;
      final diff = ((best - 90 + 540) % 360) - 180;
      expect(diff.abs(), lessThan(20));
      expect(estimator.confidence(now), greaterThan(0.3));
    });

    test('returns null without enough data or without a clear peak', () {
      final estimator = DirectionEstimator();
      final now = DateTime(2026, 1, 1);
      expect(estimator.bestHeading(now), isNull);

      for (var h = 0; h < 360; h += 15) {
        estimator.add(h.toDouble(), -70, now); // perfectly flat
      }
      expect(estimator.bestHeading(now), isNull);
    });

    test('old samples expire and reset() clears everything', () {
      final estimator = DirectionEstimator();
      final now = DateTime(2026, 1, 1);
      for (var h = 0; h < 360; h += 15) {
        estimator.add(h.toDouble(), h == 90 ? -55 : -75, now);
      }
      expect(estimator.bestHeading(now), isNotNull);
      expect(
        estimator.bestHeading(now.add(const Duration(seconds: 60))),
        isNull,
      );
      estimator.reset();
      expect(estimator.coverage(now), 0);
    });
  });
}
