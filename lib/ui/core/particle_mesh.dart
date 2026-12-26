import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'infall.dart';

/// Semua partikel dan ekornya dalam satu jala segitiga, jadi satu panggilan
/// gambar. Tiap ekor adalah pita yang meruncing dan memudar mengikuti lintasan.
class ParticleMesh {
  ParticleMesh(this.capacity)
    : _positions = Float32List(capacity * _perParticle * 2),
      _colors = Int32List(capacity * _perParticle),
      _indices = _buildIndices(capacity);

  static const _samples = 18;
  static const _corners = 12;
  static const _perParticle = _samples * 3 + _corners + 1;
  static const _indicesPerParticle = (_samples - 1) * 12 + _corners * 3;
  static const _palette = [Neon.magenta, Neon.orange, Neon.violet];

  final int capacity;
  final Float32List _positions;
  final Int32List _colors;
  final Uint16List _indices;
  final _x = Float64List(_samples);
  final _y = Float64List(_samples);
  final _r = Float64List(_samples);

  static Uint16List _buildIndices(int capacity) {
    final out = Uint16List(capacity * _indicesPerParticle);
    var at = 0;
    void triangle(int a, int b, int c) {
      out[at++] = a;
      out[at++] = b;
      out[at++] = c;
    }

    for (var p = 0; p < capacity; p++) {
      final first = p * _perParticle;
      for (var s = 0; s < _samples - 1; s++) {
        for (var side = 0; side < 2; side++) {
          final a = first + s * 3 + side;
          triangle(a, a + 1, a + 3);
          triangle(a + 1, a + 4, a + 3);
        }
      }
      final middle = first + _samples * 3;
      for (var c = 0; c < _corners; c++) {
        triangle(middle, middle + 1 + c, middle + 1 + (c + 1) % _corners);
      }
    }
    return out;
  }

  static double _smooth(double from, double to, double value) {
    final x = ((value - from) / (to - from)).clamp(0.0, 1.0);
    return x * x * (3 - 2 * x);
  }

  void paint(
    Canvas canvas, {
    required ParticleField field,
    required int count,
    required double time,
    required Offset center,
    required double radius,
    required double opacity,
  }) {
    if (opacity <= 0) return;
    var used = 0;
    for (var i = 0; i < math.min(count, capacity); i++) {
      final p = field.particles[i];
      if (!p.alive || time < p.born) continue;
      _write(used++, p, time, center, radius, opacity * p.fadeIn(time));
    }
    if (used == 0) return;
    final vertices = ui.Vertices.raw(
      VertexMode.triangles,
      Float32List.sublistView(_positions, 0, used * _perParticle * 2),
      colors: Int32List.sublistView(_colors, 0, used * _perParticle),
      indices: Uint16List.sublistView(_indices, 0, used * _indicesPerParticle),
    );
    canvas.drawVertices(vertices, BlendMode.dst, Paint());
    vertices.dispose();
  }

  void _write(
    int slot,
    Particle p,
    double time,
    Offset center,
    double radius,
    double opacity,
  ) {
    for (var s = 0; s < _samples; s++) {
      final at = math.max(p.born, time - p.tail * s / (_samples - 1));
      final r = p.radiusAt(at);
      final angle = p.angleAt(at);
      _r[s] = r;
      _x[s] = center.dx + math.cos(angle) * r * radius;
      _y[s] = center.dy + math.sin(angle) * r * radius;
    }
    // Makin dekat ke tepi makin panas, lalu meredup dan menyatu dengan cincin.
    final heat = p.falling ? 0.65 * (1 - _smooth(1.05, 1.7, _r[0])) : 0.0;
    final rgb =
        Color.lerp(_palette[p.color], Neon.text, heat)!.toARGB32() & 0x00FFFFFF;
    int shade(double alpha) =>
        ((alpha.clamp(0.0, 1.0) * 255).round() << 24) | rgb;

    var vertex = slot * _perParticle;
    void put(double x, double y, int color) {
      _positions[vertex * 2] = x;
      _positions[vertex * 2 + 1] = y;
      _colors[vertex++] = color;
    }

    final clear = shade(0);
    final width = p.big ? 3.6 : 2.3;
    for (var s = 0; s < _samples; s++) {
      final before = math.max(0, s - 1);
      final after = math.min(_samples - 1, s + 1);
      final dx = _x[before] - _x[after];
      final dy = _y[before] - _y[after];
      final length = math.sqrt(dx * dx + dy * dy);
      final left = 1 - s / (_samples - 1);
      final half = length < 1e-6 ? 0.0 : width * math.pow(left, 0.8) / length;
      final nx = -dy * half;
      final ny = dx * half;
      final alpha = opacity * math.pow(left, 1.5) * edge(_r[s]);
      put(_x[s] + nx, _y[s] + ny, clear);
      put(_x[s], _y[s], shade(alpha * 0.9));
      put(_x[s] - nx, _y[s] - ny, clear);
    }

    final size = p.big ? 5.6 : 2.7;
    put(_x[0], _y[0], shade(opacity * edge(_r[0])));
    for (var c = 0; c < _corners; c++) {
      final angle = c * math.pi * 2 / _corners;
      put(
        _x[0] + math.cos(angle) * size,
        _y[0] + math.sin(angle) * size,
        clear,
      );
    }
  }

  /// Kecerahan menurut jarak: penuh di luar, nol tepat di tepi lubang.
  static double edge(double r) => _smooth(Particle.horizon, 1.14, r);
}
