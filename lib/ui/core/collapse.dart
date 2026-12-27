import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show PointMode;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Efek "Runtuh ke dalam" saat Inti ditahan. Semua letaknya dihitung dari
/// kemajuan, jadi melepas jari memutarnya mundur dengan sendirinya.
class Collapse {
  Collapse._();

  static const count = 200;

  /// Ukuran cincin tepat sebelum meledak.
  static const smallest = 78 / 122;

  static const _levels = 4;
  static const _tail = 7;
  static final _grains = [
    for (var i = 0; i < count; i++) _Grain(math.Random(i)),
  ];

  static double ease(double from, double to, double value) {
    final x = ((value - from) / (to - from)).clamp(0.0, 1.0);
    return x * x * (3 - 2 * x);
  }

  /// Partikel yang tersedot berputar, dengan ekor titik yang melengkung.
  static void paintFall(
    Canvas canvas, {
    required double press,
    required double share,
    required double relief,
    required Offset center,
    required double radius,
  }) {
    final rim = 1 - (1 - smallest) * ease(0, 1, press);
    final groups = <int, List<double>>{};
    for (var i = 0; i < count * share; i++) {
      final grain = _grains[i];
      final k = (press - grain.start) / 0.45;
      if (k <= 0 || k >= 1) continue;
      final shown = math.min(1.0, k * 5) * (1 - ease(0.85, 1, k));
      for (var t = 0; t < _tail; t++) {
        final at = math.max(0.0, k - t * 0.028);
        final pull = at * at;
        final angle = grain.angle + 4.2 * pull;
        final far = grain.far + (rim - grain.far) * pull;
        final level = (shown * (1 - t / _tail) * _levels).ceil();
        if (level == 0) continue;
        (groups[(grain.color * _tail + t) * (_levels + 1) + level] ??= [])
          ..add(center.dx + math.cos(angle) * far * radius)
          ..add(center.dy + math.sin(angle) * far * radius);
      }
    }
    groups.forEach((key, points) {
      final slot = key ~/ (_levels + 1);
      final color = Neon.particles[slot ~/ _tail];
      canvas.drawRawPoints(
        PointMode.points,
        Float32List.fromList(points),
        _dots(
          Color.lerp(
            color,
            Neon.cyan,
            relief,
          )!.withValues(alpha: key % (_levels + 1) / _levels),
          5.0 - slot % _tail * 0.55,
        ),
      );
    });
  }

  /// Kilat, dua gelombang, dan partikel yang terlempar keluar.
  static void paintBurst(
    Canvas canvas, {
    required double burst,
    required double share,
    required Offset center,
    required double radius,
  }) {
    if (burst <= 0 || burst >= 1) return;
    final out = 1 - math.pow(1 - burst, 3).toDouble();
    final fade = 1 - burst;
    final points = <double>[];
    for (var i = 0; i < count * share; i++) {
      final grain = _grains[i];
      final angle = grain.angle + 0.5 * out;
      final far = smallest + (grain.far * 1.5 - smallest) * out;
      points
        ..add(center.dx + math.cos(angle) * far * radius)
        ..add(center.dy + math.sin(angle) * far * radius);
    }
    canvas.drawRawPoints(
      PointMode.points,
      Float32List.fromList(points),
      _dots(Neon.cyan.withValues(alpha: 0.9 * fade), 4),
    );
    paintPulse(
      canvas,
      burst: burst,
      colors: [Neon.cyan, Neon.blue],
      from: smallest,
      center: center,
      radius: radius,
    );
    final flash = (Neon.light ? 0.4 : 0.75) * math.exp(-burst * burst / 0.02);
    if (flash < 0.01) return;
    final rect = Rect.fromCircle(center: center, radius: radius * 2);
    canvas.drawCircle(
      center,
      radius * 2,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Neon.flash.withValues(alpha: flash),
            Neon.cyan.withValues(alpha: flash * 0.4),
            Neon.cyan.withValues(alpha: 0),
          ],
          stops: const [0, 0.45, 1],
        ).createShader(rect),
    );
  }

  /// Gelombang yang melebar dari cincin dan memudar, satu untuk tiap warna.
  static void paintPulse(
    Canvas canvas, {
    required double burst,
    required List<Color> colors,
    required double from,
    required Offset center,
    required double radius,
  }) {
    if (burst <= 0 || burst >= 1) return;
    for (final (i, color) in colors.indexed) {
      final delay = i * 0.14;
      final local = ((burst - delay) / (1 - delay)).clamp(0.0, 1.0);
      if (local == 0) continue;
      final reach =
          radius * (from + 3.2 * (1 - math.pow(1 - local, 2).toDouble()));
      final left = 1 - local;
      canvas
        ..drawCircle(
          center,
          reach,
          _line(color.withValues(alpha: 0.18 * left), 26),
        )
        ..drawCircle(
          center,
          reach,
          _line(color.withValues(alpha: 0.9 * left), 2.5),
        );
    }
  }

  static Paint _dots(Color color, double width) => Paint()
    ..color = color
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round;

  static Paint _line(Color color, double width) =>
      _dots(color, width)..style = PaintingStyle.stroke;
}

class _Grain {
  _Grain(math.Random random)
    : angle = random.nextDouble() * math.pi * 2,
      far = 1.35 + random.nextDouble() * 1.5,
      start = random.nextDouble() * 0.55,
      color = random.nextInt(3);

  final double angle;
  final double far;
  final double start;
  final int color;
}
