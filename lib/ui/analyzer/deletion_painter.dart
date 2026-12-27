import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'category_style.dart';
import 'deletion_model.dart';

/// Cincin yang menyala sesuai bagian yang sudah terhapus.
class DeletionRing extends CustomPainter {
  DeletionRing({
    required this.fraction,
    required this.finished,
    required this.time,
  }) : super(repaint: time);

  final double fraction;
  final bool finished;
  final ValueNotifier<double> time;

  static const _ticks = 60;
  static const _idle = Color(0xFF3C4E78);

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final lit = (fraction * _ticks).floor();
    final paint = Paint()
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < _ticks; i++) {
      final way = Offset.fromDirection(i / _ticks * math.pi * 2 - math.pi / 2);
      paint.color = i < lit ? Neon.cyan : _idle;
      canvas.drawLine(
        center + way * (radius - 9),
        center + way * radius,
        paint,
      );
    }
    final color = finished ? Neon.cyan : Neon.magenta;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..color = color;
    final spin = time.value;
    canvas
      ..drawArc(
        Rect.fromCircle(center: center, radius: radius - 18),
        spin * 1.3,
        1.5,
        false,
        arc,
      )
      ..drawArc(
        Rect.fromCircle(center: center, radius: radius - 25),
        2.4 - spin * 0.9,
        1,
        false,
        arc..color = color.withValues(alpha: 0.6),
      );
  }

  @override
  bool shouldRepaint(DeletionRing old) =>
      old.fraction != fraction || old.finished != finished;
}

/// Partikel dari baris yang filenya baru hilang, berputar masuk ke cincin.
/// Semuanya satu jala segitiga, jadi satu panggilan gambar.
class DeletionParticles extends CustomPainter {
  DeletionParticles({
    required this.model,
    required this.areaOf,
    required this.center,
    required this.radius,
    required this.time,
  }) : super(repaint: time);

  final DeletionModel model;

  /// Tempat baris itu saat mulai terhapus, atau null bila tidak sedang tampil.
  final Rect? Function(DeletionRow) areaOf;
  final Offset center;
  final double radius;
  final ValueNotifier<double> time;

  static const _perRow = 90;
  static const _dots = 6;
  static const _corners = 6;
  static const _maxRows = 12;
  static const _vertices = _perRow * _dots * _corners;
  static final _positions = Float32List(_maxRows * _vertices * 2);
  static final _colors = Int32List(_maxRows * _vertices);
  static final Uint16List _indices = () {
    final out = Uint16List(_maxRows * _perRow * _dots * (_corners - 2) * 3);
    var at = 0;
    for (var first = 0; first < _maxRows * _vertices; first += _corners) {
      for (var c = 1; c < _corners - 1; c++) {
        out[at++] = first;
        out[at++] = first + c;
        out[at++] = first + c + 1;
      }
    }
    return out;
  }();
  static final _hexagon = [
    for (var c = 0; c < _corners; c++) Offset.fromDirection(c * math.pi / 3),
  ];

  /// Jarak akhir partikel, tepat di dalam garis-garis cincin.
  static const _end = 96 / 112;

  @override
  void paint(Canvas canvas, Size size) {
    var dots = 0;
    for (final row in model.flights) {
      final age = model.clock - row.start;
      final area = areaOf(row);
      if (age < 0 || area == null) continue;
      dots = _row(row, age, area, dots);
    }
    if (dots == 0) return;
    final used = dots * _corners;
    final vertices = ui.Vertices.raw(
      VertexMode.triangles,
      Float32List.sublistView(_positions, 0, used * 2),
      colors: Int32List.sublistView(_colors, 0, used),
      indices: Uint16List.sublistView(_indices, 0, dots * (_corners - 2) * 3),
    );
    canvas.drawVertices(vertices, BlendMode.dst, Paint());
    vertices.dispose();
  }

  int _row(DeletionRow row, double age, Rect area, int first) {
    final random = math.Random(row.seed);
    final rgb = row.file.kind.color.toARGB32() & 0x00FFFFFF;
    var dot = first;
    for (var i = 0; i < _perRow; i++) {
      final from =
          area.topLeft +
          Offset(
            random.nextDouble() * area.width,
            random.nextDouble() * area.height,
          ) -
          center;
      final u = age - random.nextDouble() * (DeletionModel.flightTime - 1);
      final width = 1.6 + random.nextDouble() * 1.4;
      if (u <= 0 || u >= 1) continue;
      final fade = math.min(1, u * 8) * math.min(1, (1 - u) * 7);
      for (var s = 0; s < _dots; s++) {
        final at = u - s * 0.018;
        if (at < 0) break;
        final e = at * at;
        final way = Offset.fromDirection(
          from.direction + 3.6 * e,
          from.distance * (1 - e) + radius * _end * e,
        );
        final alpha = (fade * (1 - s / _dots) * 255).round();
        final half = width * (1 - s * 0.1);
        for (var c = 0; c < _corners; c++) {
          final vertex = dot * _corners + c;
          _positions[vertex * 2] = center.dx + way.dx + _hexagon[c].dx * half;
          _positions[vertex * 2 + 1] =
              center.dy + way.dy + _hexagon[c].dy * half;
          _colors[vertex] = (alpha << 24) | rgb;
        }
        dot++;
      }
    }
    return dot;
  }

  @override
  bool shouldRepaint(DeletionParticles old) => true;
}
