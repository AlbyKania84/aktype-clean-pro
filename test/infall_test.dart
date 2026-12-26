import 'dart:math' as math;

import 'package:aktype_clean_pro/ui/core/infall.dart';
import 'package:flutter_test/flutter_test.dart';

Offset _at(Particle p, double t) =>
    Offset.fromDirection(p.angleAt(t), p.radiusAt(t));

List<Particle> _falling() {
  final random = math.Random(3);
  return [
    for (var i = 0; i < 60; i++)
      Particle(random)
        ..placeAtEdge(0)
        ..fallAt(0),
  ];
}

void main() {
  test('ekor melengkung, bukan garis lurus', () {
    for (final p in _falling()) {
      final head = p.gone - p.tail - 0.06;
      final a = _at(p, head - p.tail);
      final b = _at(p, head);
      final middle = _at(p, head - p.tail / 2);
      final chord = b - a;
      final bend =
          ((middle - a).dx * chord.dy - (middle - a).dy * chord.dx).abs() /
          chord.distance;
      expect(bend / chord.distance, greaterThan(0.04));
    }
  });

  test('makin dekat makin cepat, baik berputar maupun jatuh', () {
    for (final p in _falling()) {
      final end = p.gone - p.tail;
      double spin(double t) => (p.angleAt(t + 0.01) - p.angleAt(t)) / 0.01;
      double fall(double t) => (p.radiusAt(t) - p.radiusAt(t + 0.01)) / 0.01;
      expect(spin(end * 0.95), greaterThan(spin(end * 0.5)));
      expect(spin(end * 0.5), greaterThan(spin(0)));
      expect(fall(end * 0.95), greaterThan(fall(end * 0.3)));
    }
  });

  test('peralihan dari orbit ke jatuh tanpa loncatan', () {
    final p = Particle(math.Random(5))..placeAtHome(0);
    final before = _at(p, 4);
    p.fallAt(4);
    expect((_at(p, 4) - before).distance, lessThan(1e-9));
    for (var t = 3.5; t < 4.5; t += 1 / 60) {
      expect((_at(p, t + 1 / 60) - _at(p, t)).distance, lessThan(0.03));
    }
  });

  test('partikel berhenti datang setelah pekerjaan selesai', () {
    final field = ParticleField(50)..setMode(FieldMode.suck, 0);
    for (var t = 0.0; t < 8; t += 0.05) {
      field.advance(t);
    }
    expect(field.particles.every((p) => p.alive), isTrue);
    field.setMode(FieldMode.empty, 8);
    for (var t = 8.0; t < 13; t += 0.05) {
      field.advance(t);
    }
    expect(field.particles.where((p) => p.falling && p.alive), isEmpty);
    field.setMode(FieldMode.orbit, 13);
    expect(field.particles.every((p) => p.alive), isTrue);
  });
}
