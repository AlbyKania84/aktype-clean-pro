import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'collapse.dart';

/// Efek "Cincin terisi": garis cincin menyala searah jarum jam dari atas.
abstract final class FillRing {
  /// Seberapa menyala garis ke-[index] dari [count].
  static double lit(double press, double glow, int index, int count) =>
      math.max((press * count - index).clamp(0.0, 1.0), glow);

  static void paint(
    Canvas canvas, {
    required double press,
    required double glow,
    required Offset center,
    required double radius,
  }) {
    final amount = math.max(press, glow);
    if (amount == 0) return;
    final rect = Rect.fromCircle(center: center, radius: radius * 0.9);
    canvas.drawCircle(
      center,
      radius * 0.9,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Neon.cyan.withValues(alpha: (Neon.light ? 0.18 : 0.30) * amount),
            Neon.cyan.withValues(alpha: 0),
          ],
        ).createShader(rect),
    );
    if (press == 0) return;
    final angle = press * math.pi * 2 - math.pi / 2;
    final head =
        center + Offset(math.cos(angle), math.sin(angle)) * radius * 0.955;
    canvas
      ..drawCircle(head, 13, Paint()..color = Neon.cyan.withValues(alpha: 0.18))
      ..drawCircle(head, 8, Paint()..color = Neon.cyan.withValues(alpha: 0.45))
      ..drawCircle(head, 4, Paint()..color = Neon.hot);
  }
}

/// Efek "Gelombang menutup": enam cincin datang dari luar dan masing-masing
/// mengunci satu ruas cincin dalam.
abstract final class ClosingWaves {
  static const segments = 6;
  static const _gap = 0.13;

  /// Cincin terakhir tiba tepat saat ditahan penuh.
  static const _travel = 1 - _gap * (segments - 1);

  static double lockedAt(int index) => index * _gap + _travel;

  static int locked(double press) => [
    for (var i = 0; i < segments; i++)
      if (press >= lockedAt(i) - 1e-9) i,
  ].length;

  static void paint(
    Canvas canvas, {
    required double press,
    required double glow,
    required Offset center,
    required double radius,
  }) {
    Paint line(Color color, double width) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = width;
    for (var i = 0; i < segments; i++) {
      final k = (press - i * _gap) / _travel;
      if (k > 0 && k < 1) {
        final color = i.isEven ? Neon.blue : Neon.violet;
        final reach = radius * (330 - (330 - 138) * k * k) / 122;
        final shown = math.min(1.0, k * 3);
        canvas
          ..drawCircle(
            center,
            reach,
            line(color.withValues(alpha: 0.16 * shown), 10),
          )
          ..drawCircle(
            center,
            reach,
            line(color.withValues(alpha: 0.9 * shown), 2.2),
          );
      }
      final held = press >= lockedAt(i) - 1e-9 ? 1.0 : glow;
      if (held == 0) continue;
      final flash = press == 0
          ? 0.0
          : (1 - (press - lockedAt(i)) / 0.06).clamp(0.0, 1.0);
      final rect = Rect.fromCircle(center: center, radius: radius * 0.83);
      const slice = math.pi * 2 / segments;
      final start = i * slice - math.pi / 2 + 0.07;
      canvas
        ..drawArc(
          rect,
          start,
          slice - 0.14,
          false,
          line(
            Neon.cyan.withValues(alpha: (0.2 + 0.3 * flash) * held),
            10 + 6 * flash,
          ),
        )
        ..drawArc(
          rect,
          start,
          slice - 0.14,
          false,
          line(
            Color.lerp(Neon.cyan, Neon.flash, flash)!.withValues(alpha: held),
            3.2,
          ),
        );
    }
  }

  static void paintBurst(
    Canvas canvas, {
    required double burst,
    required Offset center,
    required double radius,
  }) => Collapse.paintPulse(
    canvas,
    burst: burst,
    colors: [Neon.cyan, Neon.blue, Neon.violet],
    from: 1,
    center: center,
    radius: radius,
  );
}
