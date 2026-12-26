import 'dart:math' as math;

/// Bentuk jatuh ke lubang hitam, sama untuk semua partikel. [tau] 0 saat mulai
/// jatuh. Sebelum itu partikel mengorbit biasa, jadi peralihannya tanpa loncatan.
abstract final class InfallCurve {
  static const _steps = 512;
  static const _smallest = 0.12;

  /// Jarak ke pusat gravitasi dibanding jarak awal: pelan dulu, lalu makin cepat.
  static double distance(double tau) {
    if (tau <= 0) return 1;
    if (tau >= 1) return _smallest;
    return math.max(_smallest, math.sqrt(1 - math.pow(tau, 1.6)));
  }

  /// Saat [distance] mencapai nilai tertentu.
  static double timeAt(double distance) =>
      math.pow(1 - distance * distance, 1 / 1.6).toDouble();

  /// Sudut tempuh. Kecepatannya naik menurut jarak^-1,5 seperti orbit Kepler,
  /// ditambah tarikan pusaran yang masuk perlahan.
  static double sweep(double tau) {
    if (tau <= 0) return tau;
    final place = math.min(tau, 1.0) * _steps;
    final index = math.min(place.floor(), _steps - 1);
    return _sweep[index] +
        (_sweep[index + 1] - _sweep[index]) * (place - index);
  }

  static final List<double> _sweep = () {
    double speed(double tau) {
      final pull = (tau / 0.4).clamp(0.0, 1.0);
      return math.pow(distance(tau), -1.5) *
          (1 + 2.5 * pull * pull * (3 - 2 * pull));
    }

    final table = List<double>.filled(_steps + 1, 0);
    for (var i = 0; i < _steps; i++) {
      table[i + 1] =
          table[i] + (speed(i / _steps) + speed((i + 1) / _steps)) / 2 / _steps;
    }
    return table;
  }();
}

enum FieldMode {
  /// Mengorbit tenang.
  orbit,

  /// Tersedot terus-menerus; yang habis muncul lagi dari tepi luar.
  suck,

  /// Yang sedang jatuh menyelesaikan jatuhnya, tidak ada yang baru.
  empty,
}

/// Satu partikel. Posisinya fungsi waktu murni, jadi ekor cukup digambar dari
/// posisi partikel itu sendiri pada saat-saat sebelumnya.
class Particle {
  Particle(this._random)
    : color = _random.nextInt(3),
      big = _random.nextDouble() < 0.28 {
    tail = 0.36 + _random.nextDouble() * 0.24;
    placeAtHome(-10);
  }

  /// Tepi lubang dan pusat gravitasi, dalam satuan jari-jari cincin.
  static const horizon = 1.0;
  static const _core = 0.6;

  final math.Random _random;
  final int color;
  final bool big;
  late final double tail;

  double _startRadius = 1;
  double _base = 0;
  double _orbitSpeed = 0;
  double _fallTime = 1;
  double _since = 0;
  double born = 0;
  bool falling = false;
  bool alive = true;

  void placeAtHome(double now) =>
      _place(now, 1.16 + math.pow(_random.nextDouble(), 1.5) * 1.05);

  void placeAtEdge(double now) =>
      _place(now, 1.75 + _random.nextDouble() * 0.95);

  void _place(double now, double radius) {
    _startRadius = radius;
    _base = _random.nextDouble() * math.pi * 2;
    _orbitSpeed =
        0.42 * math.pow(radius, -1.5) * (0.7 + 0.6 * _random.nextDouble());
    _fallTime = 1.0 + (radius - 1) * 0.75 + _random.nextDouble() * 0.7;
    _since = now;
    born = now;
    falling = false;
    alive = true;
  }

  void fallAt(double start) {
    _base += _orbitSpeed * (start - _since);
    _since = start;
    falling = true;
  }

  /// Membatalkan jatuh yang belum mulai.
  void holdIfWaiting(double now) {
    if (falling && now < _since) falling = false;
  }

  /// Saat ujung ekor pun sudah melewati tepi lubang.
  double get gone => falling
      ? _since +
            _fallTime *
                InfallCurve.timeAt((horizon - _core) / (_startRadius - _core)) +
            tail
      : double.infinity;

  double _tau(double time) => (time - _since) / _fallTime;

  double radiusAt(double time) => falling
      ? math.max(
          horizon,
          _core + (_startRadius - _core) * InfallCurve.distance(_tau(time)),
        )
      : _startRadius;

  double angleAt(double time) {
    final tau = _tau(time);
    return _base +
        _orbitSpeed * _fallTime * (falling ? InfallCurve.sweep(tau) : tau);
  }

  double fadeIn(double time) => ((time - born) / 0.5).clamp(0.0, 1.0);
}

class ParticleField {
  ParticleField(int count, {int seed = 7}) : _random = math.Random(seed) {
    particles = List.generate(count, (_) => Particle(_random));
  }

  final math.Random _random;
  late final List<Particle> particles;
  FieldMode _mode = FieldMode.orbit;
  FieldMode get mode => _mode;

  void setMode(FieldMode mode, double now) {
    if (mode == _mode) return;
    _mode = mode;
    for (final p in particles) {
      if (!p.alive && mode != FieldMode.empty) {
        // Muncul berangsur, tidak serentak.
        p.placeAtHome(now + _random.nextDouble() * 0.8);
      }
      if (mode == FieldMode.suck) {
        if (!p.falling) {
          p.fallAt(math.max(now, p.born) + _random.nextDouble() * 1.5);
        }
      } else {
        p.holdIfWaiting(now);
      }
    }
  }

  void advance(double now) {
    for (final p in particles) {
      if (!p.alive || now < p.gone) continue;
      switch (_mode) {
        case FieldMode.suck:
          p.placeAtEdge(now);
          p.fallAt(now + _random.nextDouble() * 0.5);
        case FieldMode.orbit:
          p.placeAtHome(now);
        case FieldMode.empty:
          p.alive = false;
      }
    }
  }
}
