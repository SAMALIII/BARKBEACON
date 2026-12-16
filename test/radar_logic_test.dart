import 'package:barkbeacon/core/angle_utils.dart';
import 'package:barkbeacon/core/radar_logic.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AngleUtils', () {
    test('normalize360 / normalize180', () {
      expect(AngleUtils.normalize360(-90), 270);
      expect(AngleUtils.normalize360(725), 5);
      expect(AngleUtils.normalize180(270), -90);
      expect(AngleUtils.normalize180(180), 180);
    });

    test('shortestDelta crosses north correctly', () {
      expect(AngleUtils.shortestDelta(350, 10), 20);
      expect(AngleUtils.shortestDelta(10, 350), -20);
    });

    test('smoothToward takes the short way round', () {
      final next = AngleUtils.smoothToward(350, 10, 0.5);
      expect(next, closeTo(0, 0.001));
    });

    test('cardinal names', () {
      expect(AngleUtils.cardinal(0), 'N');
      expect(AngleUtils.cardinal(95), 'E');
      expect(AngleUtils.cardinal(225), 'SW');
      expect(AngleUtils.cardinal(359), 'N');
    });
  });

  group('RadarLogic', () {
    test('relativeAngle is signed (left negative)', () {
      expect(RadarLogic.relativeAngle(10, 350), 20);
      expect(RadarLogic.relativeAngle(350, 10), -20);
    });

    test('turnInstruction', () {
      expect(RadarLogic.turnInstruction(0), 'Straight ahead');
      expect(RadarLogic.turnInstruction(10), 'Straight ahead');
      expect(RadarLogic.turnInstruction(30), 'Slightly right (30°)');
      expect(RadarLogic.turnInstruction(-90), 'Turn left 90°');
      expect(RadarLogic.turnInstruction(170), 'Turn around');
    });

    test('rangeFor picks the smallest comfortable ring', () {
      expect(RadarLogic.rangeFor(null), 10);
      expect(RadarLogic.rangeFor(8), 10);
      expect(RadarLogic.rangeFor(9), 25);
      expect(RadarLogic.rangeFor(300), 500);
      expect(RadarLogic.rangeFor(1e9), RadarLogic.rangeSteps.last);
    });

    test('formatDistance', () {
      expect(RadarLogic.formatDistance(null), '—');
      expect(RadarLogic.formatDistance(2.345), '2.3 m');
      expect(RadarLogic.formatDistance(350.4), '350 m');
      expect(RadarLogic.formatDistance(1500), '1.50 km');
    });

    test('bearingDegrees on the four compass directions', () {
      expect(RadarLogic.bearingDegrees(0, 0, 0, 1), closeTo(90, 0.001));
      expect(RadarLogic.bearingDegrees(0, 0, 1, 0), closeTo(0, 0.001));
      expect(RadarLogic.bearingDegrees(0, 0, 0, -1), closeTo(270, 0.001));
      expect(RadarLogic.bearingDegrees(0, 0, -1, 0), closeTo(180, 0.001));
    });
  });
}
