import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../core/radar_logic.dart';

/// Draws the rotating compass radar.
///
/// Everything that belongs to the real world (compass ring, N/E/S/W, the pet
/// blip, the estimated-direction wedge) is drawn in a frame that is rotated by
/// `-heading`, so when you turn the phone the world turns the opposite way,
/// exactly like a compass. The device arrow, the forward marker and the sweep
/// stay fixed to the phone.
class RadarPainter extends CustomPainter {
  RadarPainter({
    required this.heading,
    required this.sweep,
    required this.rangeMeters,
    required this.palette,
    required this.blipColor,
    this.distanceMeters,
    this.bearing,
    this.directionConfidence = 0,
    this.hasCompass = true,
  });

  /// Phone heading in degrees (true north = 0, clockwise).
  final double heading;

  /// 0..1 animation value for the sweep and pulse.
  final double sweep;

  /// Distance represented by the outer ring.
  final double rangeMeters;

  final BarkPalette palette;
  final Color blipColor;

  /// Distance to the target (null = unknown, nothing drawn).
  final double? distanceMeters;

  /// Absolute bearing to the target (degrees from north) or null if only the
  /// distance is known (Bluetooth without a direction estimate yet).
  final double? bearing;

  /// 0..1 confidence of an estimated direction (Bluetooth sweep).
  final double directionConfidence;

  final bool hasCompass;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final outer = math.min(size.width, size.height) / 2 - 14;
    const band = 28.0;
    final inner = outer - band;
    final headingRad = heading * math.pi / 180.0;

    // --- background disk ----------------------------------------------------
    final diskRect = Rect.fromCircle(center: center, radius: outer);
    canvas.drawCircle(
      center,
      outer,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Color.lerp(palette.radarBackground, palette.radarLine, 0.16)!,
            palette.radarBackground,
          ],
        ).createShader(diskRect),
    );
    canvas.drawCircle(
      center,
      outer,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = palette.radarLine.withValues(alpha: 0.7),
    );
    canvas.drawCircle(
      center,
      inner,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = palette.radarLine.withValues(alpha: 0.45),
    );

    // --- range rings (fixed to the phone) -------------------------------------
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = palette.radarLine.withValues(alpha: 0.3);
    for (var i = 1; i <= 2; i++) {
      canvas.drawCircle(center, inner * i / 3, ringPaint);
    }
    for (var i = 1; i <= 3; i++) {
      _text(
        canvas,
        RadarLogic.formatDistance(rangeMeters * i / 3),
        Offset(center.dx + 20, center.dy - inner * i / 3 + 8),
        const TextStyle(color: Colors.white54, fontSize: 9),
      );
    }

    // --- rotating world ------------------------------------------------------
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-headingRad);

    final linePaint = Paint()
      ..strokeWidth = 1
      ..color = palette.radarLine.withValues(alpha: 0.22);
    canvas.drawLine(Offset(0, -inner), Offset(0, inner), linePaint);
    canvas.drawLine(Offset(-inner, 0), Offset(inner, 0), linePaint);

    // ticks
    final tickPaint = Paint()
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: 0.55);
    for (var deg = 0; deg < 360; deg += 10) {
      if (deg % 90 == 0) continue; // cardinal letters instead
      final length = deg % 30 == 0 ? 10.0 : 5.0;
      tickPaint.strokeWidth = deg % 30 == 0 ? 1.6 : 1.0;
      canvas.save();
      canvas.rotate(deg * math.pi / 180.0);
      canvas.drawLine(Offset(0, -outer + 3), Offset(0, -outer + 3 + length), tickPaint);
      canvas.restore();
    }

    // cardinal letters, kept upright
    const letters = ['N', 'E', 'S', 'W'];
    for (var i = 0; i < 4; i++) {
      final theta = i * math.pi / 2;
      canvas.save();
      canvas.rotate(theta);
      canvas.translate(0, -(outer - band / 2));
      canvas.rotate(headingRad - theta);
      _text(
        canvas,
        letters[i],
        Offset.zero,
        TextStyle(
          color: i == 0 ? palette.danger : Colors.white,
          fontSize: i == 0 ? 17 : 14,
          fontWeight: FontWeight.w900,
        ),
      );
      canvas.restore();
    }

    // estimated-direction wedge (Bluetooth sweep)
    final b = bearing;
    if (b != null && directionConfidence > 0) {
      final wedge = Paint()
        ..color = blipColor.withValues(alpha: 0.10 + 0.25 * directionConfidence);
      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: inner),
        -math.pi / 2 + (b - 22) * math.pi / 180.0,
        44 * math.pi / 180.0,
        true,
        wedge,
      );
    }

    // target blip / range ring
    final d = distanceMeters;
    if (d != null) {
      final fraction = (d / rangeMeters).clamp(0.07, 1.0).toDouble();
      final r = fraction * inner;
      final pulse = (sweep * 3) % 1.0;

      if (b != null) {
        final bx = r * math.sin(b * math.pi / 180.0);
        final by = -r * math.cos(b * math.pi / 180.0);
        final point = Offset(bx, by);
        canvas.drawCircle(
          point,
          9 + 16 * pulse,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = blipColor.withValues(alpha: (1 - pulse) * 0.6),
        );
        canvas.drawCircle(point, 11, Paint()..color = blipColor.withValues(alpha: 0.3));
        canvas.drawCircle(point, 7, Paint()..color = blipColor);
        canvas.drawCircle(
          point,
          7,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = Colors.white,
        );
      } else {
        // Direction unknown: show how far away it is as a ring.
        canvas.drawCircle(
          Offset.zero,
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = blipColor.withValues(alpha: 0.85),
        );
        canvas.drawCircle(
          Offset.zero,
          math.min(inner, r + 10 * pulse),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = blipColor.withValues(alpha: (1 - pulse) * 0.4),
        );
      }
    }
    canvas.restore();

    // --- sweep (fixed to the phone) ---------------------------------------
    final sweepRect = Rect.fromCircle(center: center, radius: inner);
    canvas.drawCircle(
      center,
      inner,
      Paint()
        ..shader = SweepGradient(
          colors: [
            palette.radarGlow.withValues(alpha: 0),
            palette.radarGlow.withValues(alpha: 0),
            palette.radarGlow.withValues(alpha: 0.32),
          ],
          stops: const [0.0, 0.72, 1.0],
          transform: GradientRotation(sweep * 2 * math.pi),
        ).createShader(sweepRect),
    );

    // --- device arrow -----------------------------------------------------
    canvas.save();
    canvas.translate(center.dx, center.dy);
    final arrow = Path()
      ..moveTo(0, -13)
      ..lineTo(9, 11)
      ..lineTo(0, 5)
      ..lineTo(-9, 11)
      ..close();
    canvas.drawPath(arrow, Paint()..color = Colors.white);
    canvas.drawPath(
      arrow,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = palette.radarLine,
    );
    canvas.restore();

    // --- forward marker (top) ---------------------------------------------
    final marker = Path()
      ..moveTo(center.dx - 8, center.dy - outer - 12)
      ..lineTo(center.dx + 8, center.dy - outer - 12)
      ..lineTo(center.dx, center.dy - outer - 1)
      ..close();
    canvas.drawPath(marker, Paint()..color = AppColors.accentAmber);

    if (!hasCompass) {
      _text(
        canvas,
        'NORTH-UP (no compass)',
        Offset(center.dx, center.dy + inner * 0.62),
        const TextStyle(color: Colors.white54, fontSize: 10),
      );
    }
  }

  void _text(Canvas canvas, String text, Offset center, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, center - Offset(painter.width / 2, painter.height / 2));
  }

  @override
  bool shouldRepaint(covariant RadarPainter old) => true;
}
