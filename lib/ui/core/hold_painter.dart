import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Gambar selama Inti ditahan. Hanya membaca kemajuan 0 sampai 1, jadi efeknya
/// bisa diganti tanpa menyentuh cara menahannya.
class HoldPainter extends CustomPainter {
  HoldPainter({required this.hold, required this.radius})
    : super(repaint: hold);

  final Animation<double> hold;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final p = hold.value;
    if (p == 0) return;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: radius * 1.16,
    );
    for (final (color, width) in [
      (Neon.cyan.withValues(alpha: 0.25), 12.0),
      (Neon.cyan, 4.0),
    ]) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * p,
        false,
        Paint()
          ..color = color
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke,
      );
    }
  }

  @override
  bool shouldRepaint(HoldPainter old) =>
      old.hold != hold || old.radius != radius;
}
