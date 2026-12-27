import 'dart:math' as math;
import 'dart:ui' show PointMode;

import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart' show HoldEffect;
import '../theme.dart';
import 'collapse.dart';
import 'core_motion.dart';
import 'hold_effects.dart';
import 'particle_mesh.dart';
import 'warp.dart';

class CorePainter extends CustomPainter {
  CorePainter({
    required this.motion,
    required this.center,
    required this.radius,
  }) : super(repaint: motion.repaint);

  final CoreMotion motion;
  final Offset center;
  final double radius;

  double get _ring => radius * motion.ringScale;

  static const _tickCount = 72;
  static final _mesh = ParticleMesh(270);

  Offset _polar(double angle, double distance) =>
      center + Offset(math.cos(angle), math.sin(angle)) * distance;

  @override
  void paint(Canvas canvas, Size size) {
    final relief = motion.relief;
    final accent = Color.lerp(
      Neon.magenta,
      Neon.cyan,
      math.max(relief, motion.glow),
    )!;
    final second = Color.lerp(
      Neon.orange,
      Neon.blue,
      math.max(relief, motion.glow),
    )!;

    _paintGlow(canvas, size, accent, relief);
    _paintHole(canvas, second);
    _mesh.paint(
      canvas,
      field: motion.field,
      count: motion.particleCount,
      time: motion.time,
      center: center,
      radius: radius,
      opacity: motion.junk * motion.orbit,
    );
    _paintAmbient(canvas, relief * (1 - motion.junk));
    final share = motion.particleCount / _mesh.capacity;
    final effect = motion.effect;
    if (motion.press > 0 && effect == HoldEffect.collapse) {
      Collapse.paintFall(
        canvas,
        press: motion.press,
        share: share,
        relief: relief,
        center: center,
        radius: radius,
      );
    }
    if (effect == HoldEffect.warp) {
      Warp.paint(
        canvas,
        clock: motion.warpClock,
        held: motion.warp,
        burst: motion.glow,
        share: share,
        center: center,
        radius: radius,
      );
    }
    _paintBeam(canvas);
    final shake = 3.0 * motion.shake;
    canvas
      ..save()
      ..translate(
        shake * math.sin(motion.time * 97),
        shake * math.cos(motion.time * 83),
      );
    _paintTicks(canvas, accent, second);
    _paintArcs(canvas, accent, second);
    canvas.restore();
    switch (effect) {
      case HoldEffect.collapse:
        Collapse.paintBurst(
          canvas,
          burst: motion.burst,
          share: share,
          center: center,
          radius: radius,
        );
      case HoldEffect.ring:
        FillRing.paint(
          canvas,
          press: motion.press,
          glow: motion.glow,
          center: center,
          radius: radius,
        );
        Collapse.paintPulse(
          canvas,
          burst: motion.burst,
          colors: [Neon.cyan, Neon.blue],
          from: 1,
          center: center,
          radius: radius,
        );
      case HoldEffect.waves:
        ClosingWaves.paint(
          canvas,
          press: motion.press,
          glow: motion.glow,
          center: center,
          radius: radius,
        );
        ClosingWaves.paintBurst(
          canvas,
          burst: motion.burst,
          center: center,
          radius: radius,
        );
      case HoldEffect.warp:
        Warp.paintBurst(
          canvas,
          burst: motion.burst,
          center: center,
          radius: radius,
        );
    }
    _paintWaves(canvas, size);
    _paintFlash(canvas, size);
  }

  void _paintGlow(Canvas canvas, Size size, Color accent, double relief) {
    // AMOLED hanya memakai cahaya rapat di sekitar cincin, sisanya hitam mati.
    final tight = Neon.amoled;
    final reach = tight ? _ring * 1.3 : radius * (2.1 + 0.9 * relief);
    final rect = Rect.fromCircle(center: center, radius: reach);
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          accent.withValues(alpha: tight ? 0 : 0.05),
          accent.withValues(alpha: tight || Neon.light ? 0.13 : 0.20),
          accent.withValues(alpha: 0),
        ],
        stops: tight ? const [0.6, 0.77, 1] : const [0.18, 0.42, 1],
      ).createShader(rect);
    canvas.drawRect(Offset.zero & size, paint);
  }

  /// Pusat gelap dan cincin cahaya tipis selama pembersihan berjalan.
  void _paintHole(Canvas canvas, Color second) {
    if (motion.hole == 0) return;
    final rect = Rect.fromCircle(center: center, radius: _ring * 1.02);
    canvas
      ..drawCircle(
        center,
        _ring * 1.02,
        Paint()
          ..shader = RadialGradient(
            colors: [
              Neon.ink.withValues(alpha: 0.95 * motion.hole),
              Neon.ink.withValues(alpha: 0.85 * motion.hole),
              Neon.ink.withValues(alpha: 0),
            ],
            stops: const [0, 0.86, 1],
          ).createShader(rect),
      )
      ..drawCircle(
        center,
        _ring * 1.02,
        _stroke(second.withValues(alpha: 0.22 * motion.hole), 9),
      )
      ..drawCircle(
        center,
        _ring * 1.02,
        _stroke(
          Color.lerp(
            second,
            Neon.hot,
            0.6,
          )!.withValues(alpha: 0.9 * motion.hole),
          1.6,
        ),
      );
  }

  void _paintAmbient(Canvas canvas, double amount) {
    if (amount == 0) return;
    final points = <Offset>[];
    for (var i = 0; i < 48; i++) {
      final random = math.Random(i);
      final point = _polar(
        random.nextDouble() * math.pi * 2 +
            motion.time * (0.02 + 0.06 * random.nextDouble()),
        radius * (1.12 + random.nextDouble() * (0.6 + 0.6 * amount)),
      );
      points.add(point);
    }
    canvas.drawPoints(
      PointMode.points,
      points,
      _stroke(Neon.cyan.withValues(alpha: 0.5 * amount), 2),
    );
  }

  void _paintTicks(Canvas canvas, Color accent, Color second) {
    final warp = motion.warp;
    for (var i = 0; i < _tickCount; i++) {
      final position = i / _tickCount;
      final angle = position * math.pi * 2 - math.pi / 2;
      final pulse =
          0.5 + 0.5 * math.sin(motion.time * 1.6 + position * math.pi * 6);
      // Selama bekerja cincin tidak menunjukkan persentase, hanya cahaya yang
      // berkejaran sebagai tanda masih berjalan.
      final chase = math
          .pow((position * 2 - motion.time * 0.7) % 1, 2.5)
          .toDouble();
      final light = 1 - motion.work * (1 - chase);
      final length = _ring * (0.055 + (0.035 + 0.035 * pulse) * light);
      final blend = 0.5 + 0.5 * math.sin(angle);
      final done = position < motion.scanned;
      final base = Color.lerp(accent, second, blend)!;
      final filled = motion.effect == HoldEffect.ring
          ? FillRing.lit(motion.press, motion.glow, i, _tickCount)
          : 0.0;
      final color = Color.lerp(
        Color.lerp(
          base,
          i % 3 == 0 ? Neon.blue : Neon.violet,
          warp * (1 - motion.glow),
        ),
        Neon.cyan,
        math.max(done ? motion.scan : 0, filled),
      )!;
      final dim = light * (done ? 1.0 : 1 - 0.7 * motion.scan);
      final from = _polar(angle, _ring * (1 + Warp.ticks * warp));
      final to = _polar(angle, _ring - length);
      canvas
        ..drawLine(from, to, _stroke(color.withValues(alpha: 0.22 * dim), 7))
        ..drawLine(
          from,
          to,
          _stroke(
            color.withValues(alpha: 0.18 + (0.57 + 0.25 * pulse) * dim),
            2.4,
          ),
        );
    }
  }

  /// Sorot radar yang berputar selama memindai. Sengaja dari juring warna
  /// polos: SweepGradient membuat penggambar Vulkan di emulator berhenti.
  void _paintBeam(Canvas canvas) {
    if (motion.scan == 0) return;
    const slices = 20;
    const slice = 1.4 / slices;
    final reach = radius * 1.95;
    final rect = Rect.fromCircle(center: Offset.zero, radius: reach);
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..rotate(motion.time * 2.4);
    for (var i = 1; i <= slices; i++) {
      final paint = Paint()
        ..color = Neon.cyan.withValues(alpha: 0.28 * motion.scan * i / slices);
      canvas.drawArc(rect, -slice * (slices - i + 1), slice, true, paint);
    }
    canvas
      ..drawLine(
        Offset(radius * 0.86, 0),
        Offset(reach, 0),
        _stroke(Neon.cyan.withValues(alpha: 0.8 * motion.scan), 2),
      )
      ..restore();
  }

  void _paintArcs(Canvas canvas, Color accent, Color second) {
    final spin = motion.spin;
    final warp = motion.warp;
    // Garis cincin memanjang melewati busur luar, jadi busurnya menyingkir.
    if (warp < 1) {
      _arc(
        canvas,
        _ring * 1.075,
        spin * 0.7,
        1.5,
        accent.withValues(alpha: 1 - warp),
      );
    }
    if (warp > 0) {
      for (final (i, (color, speed)) in [
        (Neon.violet, 1.0),
        (Neon.blue, 1.4),
        (Neon.magenta, 1.8),
      ].indexed) {
        _arc(
          canvas,
          _ring * (0.83 - 0.055 * i * warp),
          2.4 + i * 2.1 - spin * 0.5 * speed,
          1 + 1.9 * warp,
          i == 0
              ? Color.lerp(second, color, warp)!
              : color.withValues(alpha: warp),
        );
      }
      return;
    }
    final squeeze = motion.squeeze.clamp(0.0, 1.0);
    final inner = motion.innerArc;
    if (inner == 0) return;
    _arc(
      canvas,
      _ring * 0.83,
      2.4 - spin * 0.5,
      1 + 3.4 * squeeze,
      Color.lerp(
        second,
        Neon.hot,
        Collapse.ease(0.65, 0.98, squeeze),
      )!.withValues(alpha: inner),
    );
  }

  void _arc(Canvas canvas, double r, double start, double sweep, Color color) {
    final rect = Rect.fromCircle(center: center, radius: r);
    canvas
      ..drawArc(
        rect,
        start,
        sweep,
        false,
        _stroke(color.withValues(alpha: 0.2 * color.a), 9),
      )
      ..drawArc(rect, start, sweep, false, _stroke(color, 2.2));
  }

  void _paintWaves(Canvas canvas, Size size) {
    for (var i = 0; i < 3; i++) {
      final local = ((motion.wave - i * 0.16) / 0.6).clamp(0.0, 1.0);
      if (local == 0 || local == 1) continue;
      final eased = 1 - math.pow(1 - local, 2).toDouble();
      final reach = radius + (size.longestSide - radius) * eased;
      final fade = (1 - local) * (1 - i * 0.22);
      final color = i == 1 ? Neon.blue : Neon.cyan;
      canvas
        ..drawCircle(
          center,
          reach,
          _stroke(color.withValues(alpha: 0.16 * fade), 34),
        )
        ..drawCircle(
          center,
          reach,
          _stroke(color.withValues(alpha: 0.85 * fade), 2.5),
        );
    }
  }

  void _paintFlash(Canvas canvas, Size size) {
    if (motion.wave == 0) return;
    final distance = (motion.wave - 0.09) / 0.07;
    final strength = 0.38 * math.exp(-distance * distance);
    if (strength < 0.01) return;
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          Neon.flash.withValues(alpha: strength),
          Neon.cyan.withValues(alpha: strength * 0.35),
          Neon.cyan.withValues(alpha: 0),
        ],
        stops: const [0, 0.4, 1],
      ).createShader(Rect.fromCircle(center: center, radius: radius * 2.4));
    canvas.drawRect(Offset.zero & size, paint);
  }

  Paint _stroke(Color color, double width) => Paint()
    ..color = color
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..style = PaintingStyle.stroke;

  @override
  bool shouldRepaint(CorePainter old) =>
      old.center != center || old.radius != radius || old.motion != motion;
}
