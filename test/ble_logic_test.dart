import 'package:barkbeacon/services/ble_models.dart';
import 'package:barkbeacon/core/angle_utils.dart';
import 'package:barkbeacon/services/direction_finder.dart';
import 'package:flutter_test/flutter_test.dart';

/// Member 4 - unit tests for the Bluetooth proximity logic.
/// Run with:  flutter test test/ble_logic_test.dart
void main() {
  group('BarkTagProtocol', () {
    test('builds and parses the tag UUID', () {
      final uuid = BarkTagProtocol.serviceUuidFor('12AB');
      expect(uuid, 'bd5b0000-0b4e-4bea-a0c0-0000000012ab');
      expect(BarkTagProtocol.tagIdFromUuid(uuid), '12ab');
      expect(BarkTagProtocol.displayName('12ab'), 'BarkTag_12AB');
    });

    test('ignores UUIDs that are not BarkBeacon tags', () {
      expect(
        BarkTagProtocol.tagIdFromUuid('0000180f-0000-1000-8000-00805f9b34fb'),
        isNull,
      );
    });

    test('validates tag ids', () {
      expect(BarkTagProtocol.isValidTagId('1234'), isTrue);
      expect(BarkTagProtocol.isValidTagId('12G4'), isFalse);
      expect(BarkTagProtocol.isValidTagId('123'), isFalse);
    });
  });

  group('Rssi classification', () {
    test('Near / Medium / Far thresholds', () {
      expect(Rssi.classify(-50), ProximityLevel.near);
      expect(Rssi.classify(-62), ProximityLevel.near);
      expect(Rssi.classify(-70), ProximityLevel.medium);
      expect(Rssi.classify(-78), ProximityLevel.medium);
      expect(Rssi.classify(-90), ProximityLevel.far);
    });

    test('hysteresis stops flicker on a boundary', () {
      var level = ProximityLevel.near;
      for (final v in [-63.0, -62.5, -63.5, -62.0]) {
        level = Rssi.classifyWithHysteresis(v, level);
      }
      expect(level, ProximityLevel.near);
      expect(
        Rssi.classifyWithHysteresis(-70, ProximityLevel.near),
        ProximityLevel.medium,
      );
    });

    test('distance estimate grows as the signal weakens', () {
      expect(
        Rssi.estimateDistanceMeters(-50),
        lessThan(Rssi.estimateDistanceMeters(-70)),
      );
      expect(
        Rssi.estimateDistanceMeters(-70),
        lessThan(Rssi.estimateDistanceMeters(-90)),
      );
    });
  });

  group('BeaconSighting smoothing', () {
    test('a single spike does not change the class', () {
      final s = BeaconSighting(
        key: 'k',
        remoteId: 'r',
        displayName: 'n',
        tagId: '1234',
        now: DateTime(2026),
      );
      final t0 = DateTime(2026);
      var i = 0;
      for (final v in [-55, -56, -54, -55, -90, -56, -55]) {
        s.addSample(v, t0.add(Duration(milliseconds: 100 * i++)));
      }
      expect(s.proximity, ProximityLevel.near);
    });
  });

 group('Compass maths', () {
  test('normalize wraps angles', () {
    expect(AngleUtils.normalize360(-10), 350);
    expect(AngleUtils.normalize360(370), 10);
  });

test('shortest difference crosses north correctly', () {
  expect(AngleUtils.shortestDelta(10, 350), -20);
  expect(AngleUtils.shortestDelta(350, 10), 20);
});

  test('cardinal names', () {
    expect(AngleUtils.cardinal(0), 'N');
    expect(AngleUtils.cardinal(92), 'E');
    expect(AngleUtils.cardinal(181), 'S');
    expect(AngleUtils.cardinal(359), 'N');
  });
});

   test('shortest difference crosses north correctly', () {
  expect(AngleUtils.shortestDelta(10, 350), -20);
  expect(AngleUtils.shortestDelta(350, 10), 20);
});

    test('cardinal names', () {
      expect(AngleUtils.cardinal(0), 'N');
      expect(AngleUtils.cardinal(92), 'E');
      expect(AngleUtils.cardinal(181), 'S');
      expect(AngleUtils.cardinal(359), 'N');
    });
  

  group('DirectionFinder', () {
    test('needs a sweep before it gives a direction', () {
      final f = DirectionFinder();
      for (var h = 0; h < 60; h++) {
        f.addSample(h.toDouble(), -70);
      }
      expect(f.estimate(), isNull);
    });

    test('finds the strongest direction after a full turn', () {
      final f = DirectionFinder();
      for (var h = 0; h < 360; h += 2) {
        final diff = ((h - 90).abs() > 180)
            ? 360 - (h - 90).abs()
            : (h - 90).abs();
        f.addSample(h.toDouble(), -60 - diff / 10);
      }
      final e = f.estimate();
      expect(e, isNotNull);
      expect((e!.bearing - 90).abs(), lessThan(15));
    });
  });
}

