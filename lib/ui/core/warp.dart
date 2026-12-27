import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show PointMode;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Efek "Lompat ruang": bintang di luar cincin memanjang menjadi garis dan
/// melesat keluar. Semua ukuran relatif terhadap jari-jari cincin.
abstract final class Warp {
  static const count = 400;

  /// Seberapa jauh garis cincin memanjang keluar saat ditahan penuh.
  static const ticks = 34 / 120;

  static const _levels = 4;
  static const _widths = 3;
  static final _stars = [for (var i = 0; i < count; i++) _Star(math.Random(i))];

  /// Tambahan jam bintang per detik. [held] kekuatan tahanan, [burst] sisa
  /// ledakan, keduanya 0 sampai 1.
  static double speed(double held, double burst) =>
      60 * (0.0015 + 0.03 * held + 0.05 * burst);

  /// Letak bintang ke-[index]: jarak dari pusat, panjang garis, dan terangnya.
  static ({double from, double length, double shown}) star(
    int index,
    double clock,
    double held,
  ) {
    final star = _stars[index];
    final u = (star.phase + clock * (0.5 + 3 * star.speed)) % 1;
    return (
      from: 1 + (18 + 460 * u * u) / 120,
      length: (4 + 170 * u) / 120 * held,
      shown: math.min(1.0, 5 * u),
    );
  }

  /// Bintang digabung menurut warna, lebar, dan terang, jadi seluruhnya hanya
  /// beberapa puluh perintah gambar.
  static void paint(
    Canvas canvas, {
    required double clock,
    required double held,
    required double burst,
    required double share,
    required Offset center,
    required double radius,
  }) {
    if (held == 0) return;
    final bursting = burst > 0;
    final white = bursting ? 1.0 : ((held - 0.65) / 0.35).clamp(0.0, 1.0);
    final colors = [
      Color.lerp(Neon.violet, Neon.cyan, bursting ? 1 : 0)!,
      Color.lerp(Neon.blue, Neon.cyan, bursting ? 1 : 0)!,
      // Di tema Terang bintang putih tidak terlihat, jadi memakai biru tua.
      Color.lerp(Neon.violet, Neon.light ? Neon.blue : Neon.flash, white)!,
    ];
    // Muncul dan hilang halus, bukan sekaligus.
    final amount = math.min(1.0, held * 4);
    final lines = <int, List<double>>{};
    final halos = <int, List<double>>{};
    for (var i = 0; i < count * share; i++) {
      final place = star(i, clock, held);
      final level = (place.shown * amount * _levels).ceil();
      if (level == 0) continue;
      final data = _stars[i];
      final from = place.from * radius;
      // Garis terpendek tetap tampak sebagai titik karena ujungnya bulat.
      final to = from + math.max(0.5, place.length * radius);
      final points = [
        center.dx + data.x * from,
        center.dy + data.y * from,
        center.dx + data.x * to,
        center.dy + data.y * to,
      ];
      final kind = i % 3;
      (lines[(kind * _widths + data.width) * (_levels + 1) + level] ??= [])
          .addAll(points);
      if (level == _levels) (halos[kind] ??= []).addAll(points);
    }
    halos.forEach(
      (kind, points) =>
          _draw(canvas, points, colors[kind].withValues(alpha: 0.16), 7),
    );
    lines.forEach((key, points) {
      final slot = key ~/ (_levels + 1);
      _draw(
        canvas,
        points,
        colors[slot ~/ _widths].withValues(
          alpha: 0.95 * (key % (_levels + 1)) / _levels,
        ),
        1.2 + slot % _widths * 1.0,
      );
    });
  }

  /// Denyut cahaya lembut dari pusat dan satu cincin yang melebar.
  static void paintBurst(
    Canvas canvas, {
    required double burst,
    required Offset center,
    required double radius,
  }) {
    if (burst <= 0 || burst >= 1) return;
    final left = 1 - burst;
    final pulse = (Neon.light ? 0.35 : 0.6) * math.pow(left, 5).toDouble();
    if (pulse >= 0.01) {
      final reach = radius * 2.2;
      canvas.drawCircle(
        center,
        reach,
        Paint()
          ..shader = RadialGradient(
            colors: [
              Neon.flash.withValues(alpha: pulse),
              Neon.cyan.withValues(alpha: pulse * 0.4),
              Neon.cyan.withValues(alpha: 0),
            ],
            stops: const [0, 0.45, 1],
          ).createShader(Rect.fromCircle(center: center, radius: reach)),
      );
    }
    final out = 1 - math.pow(left, 3).toDouble();
    final ring = radius * (1 + 340 / 120 * out);
    for (final (width, alpha) in const [(22.0, 0.18), (2.5, 0.9)]) {
      canvas.drawCircle(
        center,
        ring,
        Paint()
          ..color = Neon.cyan.withValues(alpha: alpha * left)
          ..style = PaintingStyle.stroke
          ..strokeWidth = width,
      );
    }
  }

  static void _draw(
    Canvas canvas,
    List<double> points,
    Color color,
    double width,
  ) => canvas.drawRawPoints(
    PointMode.lines,
    Float32List.fromList(points),
    Paint()
      ..color = color
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round,
  );
}

class _Star {
  factory _Star(math.Random random) {
    final angle = random.nextDouble() * math.pi * 2;
    return _Star._(
      math.cos(angle),
      math.sin(angle),
      random.nextDouble(),
      0.08 + 0.2 * random.nextDouble(),
      random.nextInt(3),
    );
  }
  _Star._(this.x, this.y, this.phase, this.speed, this.width);

  final double x;
  final double y;
  final double phase;
  final double speed;
  final int width;
}
