import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Cincin Mode Gaming. [progress] hanya maju saat satu langkah sungguh selesai;
/// garis yang berputar hanya menandakan ada pekerjaan yang berjalan.
class GameRing extends StatefulWidget {
  const GameRing({
    required this.progress,
    required this.busy,
    required this.done,
    required this.child,
    super.key,
  });
  final double progress;
  final bool busy;
  final bool done;
  final Widget child;

  @override
  State<GameRing> createState() => _GameRingState();
}

class _GameRingState extends State<GameRing>
    with SingleTickerProviderStateMixin {
  late final _spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void didUpdateWidget(GameRing old) {
    super.didUpdateWidget(old);
    _follow();
  }

  void _follow() {
    final move = widget.busy && !MediaQuery.disableAnimationsOf(context);
    if (move && !_spin.isAnimating) _spin.repeat();
    if (!move && _spin.isAnimating) _spin.stop();
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _RingPainter(widget.progress, widget.done, _spin),
    child: AspectRatio(
      aspectRatio: 1,
      child: Center(
        // Mengecil bersama cincinnya, supaya nama game tidak terpotong.
        child: FractionallySizedBox(
          widthFactor: 0.62,
          heightFactor: 0.62,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(width: 181, child: widget.child),
          ),
        ),
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.progress, this.done, this.spin) : super(repaint: spin);
  final double progress;
  final bool done;
  final Animation<double> spin;

  static const _ticks = 60;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final unit = size.shortestSide / 292;
    final accent = done ? Neon.cyan : Neon.violet;
    if (!Neon.amoled) {
      canvas.drawCircle(
        center,
        104 * unit,
        Paint()..color = accent.withValues(alpha: done ? 0.09 : 0.12),
      );
    }
    final line = Paint()
      ..strokeWidth = 2.6 * unit
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < _ticks; i++) {
      final angle = i / _ticks * 2 * math.pi - math.pi / 2;
      final way = Offset(math.cos(angle), math.sin(angle));
      canvas.drawLine(
        center + way * (122 * unit),
        center + way * (136 * unit),
        line..color = i / _ticks < progress ? Neon.cyan : Neon.idle,
      );
    }
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6 * unit
      ..color = accent;
    final rect = Rect.fromCircle(center: center, radius: 110 * unit);
    for (var i = 0; i < 3; i++) {
      canvas.drawArc(
        rect,
        (spin.value + i / 3) * 2 * math.pi,
        78 * math.pi / 180,
        false,
        arc,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.done != done;
}
