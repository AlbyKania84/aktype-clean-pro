import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart' show HoldEffect;
import 'collapse.dart';
import 'infall.dart';
import 'warp.dart';

/// Penggerak animasi "Inti". Semua gerak memakai waktu nyata. Lama sedotan
/// ditentukan pekerjaan sebenarnya, jadi tidak ada durasi pura-pura di sini.
class CoreMotion {
  CoreMotion(this._vsync) {
    _clock = _vsync.createTicker(_tick)..start();
    SchedulerBinding.instance.addTimingsCallback(_watchFrames);
  }

  static const _particleSteps = [270, 180, 110];

  final TickerProvider _vsync;
  final field = ParticleField(_particleSteps.first);
  late final _relief = AnimationController(vsync: _vsync);
  late final _junk = AnimationController(vsync: _vsync, value: 1);
  late final _wave = AnimationController(
    vsync: _vsync,
    duration: const Duration(milliseconds: 2200),
  );
  late final _hold = AnimationController(
    vsync: _vsync,
    duration: const Duration(seconds: 2),
  );
  late final _work = AnimationController(
    vsync: _vsync,
    duration: const Duration(milliseconds: 600),
  );
  late final _scan = AnimationController(
    vsync: _vsync,
    duration: const Duration(milliseconds: 350),
  );
  late final _burst = AnimationController(
    vsync: _vsync,
    duration: const Duration(milliseconds: 900),
  );
  final _press = ValueNotifier<double>(0);
  final _time = ValueNotifier<double>(0);
  final _step = ValueNotifier<int>(0);
  late final Ticker _clock;
  bool _reduced = false;
  bool _visible = true;

  /// Waktu saat jam terakhir dihentikan; Ticker mulai lagi dari nol.
  double _base = 0;
  double _spin = 0;
  int _frames = 0;
  int _smoothWindows = 0;
  int _slowFrames = 0;

  /// Warna: 0 penuh sampah (magenta), 1 lega (cyan).
  double get relief => _relief.value;

  /// Seberapa tampak partikel sampah.
  double get junk => _junk.value;

  /// Kilat dan gelombang keberhasilan, sekali jalan dari 0 ke 1.
  double get wave => _wave.value;

  /// Seberapa aktif lubang hitamnya.
  double get work => _work.value;
  double get time => _time.value;

  /// Seberapa tampak sorot pemindaian, dan bagian cincin yang sudah terpindai.
  double get scan => _scan.value;
  double scanned = 0;

  HoldEffect effect = HoldEffect.collapse;
  bool get _collapsing => effect == HoldEffect.collapse;

  /// Kemajuan menahan Inti, 0 sampai 1.
  double get press => _press.value;

  /// Ledakan setelah ditahan penuh, sekali jalan dari 0 ke 1.
  double get burst => _burst.value;
  bool get _bursting => burst > 0 && burst < 1;

  /// Seberapa runtuh cincinnya. Ledakan mulai dari 1, jadi tidak ada loncatan.
  double get squeeze => !_collapsing
      ? 0
      : _bursting
      ? 1 - const ElasticOutCurve(0.6).transform(burst)
      : Collapse.ease(0, 1, press);
  double get ringScale => 1 - (1 - Collapse.smallest) * squeeze;
  double get labelScale => 1 - 0.26 * squeeze;

  /// Gelapnya pusat, dari menahan sampai pembersihan berjalan.
  double get hole => math.max(work, _collapsing ? _held : 0);

  /// Partikel biasa menyingkir selama ditahan dan kembali setelah ledakan.
  double get orbit =>
      1 -
      switch (effect) {
            HoldEffect.collapse => 0.8,
            HoldEffect.ring || HoldEffect.waves => 0.5,
            HoldEffect.warp => 1.0,
          } *
          _held;

  /// Kekuatan Lompat ruang, dan jam yang menggerakkan bintangnya.
  double get warp => effect == HoldEffect.warp ? _held : 0;
  double get warpClock => _warpClock;
  double _warpClock = 0;

  /// Busur dalam memberi tempat bagi ruas yang terkunci.
  double get innerArc => effect == HoldEffect.waves ? 1 - _held : 1;
  double get _held => _bursting ? 1 - burst : Collapse.ease(0, 1, press);

  /// Cincin sesaat berwarna lega setelah meledak.
  double get glow => _bursting ? 1 - burst : 0;
  double get shake =>
      !_collapsing ? 0 : ((press - 0.75) / 0.25).clamp(0.0, 1.0);
  late final Listenable pressing = Listenable.merge([_press, _burst]);

  /// Animasi HP dimatikan: kemajuannya digambar sebagai cincin biasa oleh
  /// HoldPainter.
  bool get plain => _reduced;
  void setPress(double value) => _press.value = plain ? 0 : value;

  /// Dipanggil sebelum kemajuannya kembali ke nol.
  void explode() {
    if (plain) return;
    _burst
      ..duration = Duration(
        milliseconds: effect == HoldEffect.warp ? 1700 : 900,
      )
      ..forward(from: 0.001);
  }

  /// Sudut putar busur; bertambah lebih cepat selama menyedot.
  double get spin => _spin;
  int get particleCount => _particleSteps[_step.value];
  late final Listenable repaint = Listenable.merge([
    _time,
    _relief,
    _junk,
    _wave,
    _work,
    _scan,
    _step,
    pressing,
  ]);

  void setReduced(bool value) {
    _reduced = value;
    _runClock();
  }

  /// Cincin yang tergulir keluar layar tidak digambar.
  void setVisible(bool value) {
    _visible = value;
    _runClock();
  }

  void _runClock() {
    final run = _visible && !_reduced;
    if (run == _clock.isActive) return;
    if (run) {
      _clock.start();
    } else {
      _clock.stop();
      _base = _time.value;
    }
  }

  void setScanning(bool active, double fraction) {
    if (active) scanned = fraction;
    final target = active ? 1.0 : 0.0;
    if (_reduced) {
      _scan.value = target;
    } else {
      active ? _scan.forward() : _scan.reverse();
    }
  }

  /// Menyedot terus sampai [succeed] atau [stop] dipanggil.
  void suck() {
    _wave.value = 0;
    field.setMode(FieldMode.suck, time);
    _to(_junk, 1, 500);
    _to(_relief, 0, 500);
    _to(_work, 1, 600);
  }

  /// Partikel terakhir jatuh, lalu kilat dan gelombang. Selesai saat kilat.
  Future<void> succeed() async {
    field.setMode(FieldMode.empty, time);
    if (!_reduced) await _to(_junk, 0, 900);
    _to(_junk, 0, 0);
    _to(_work, 0, 600);
    _to(_relief, 1, 1200);
    if (!_reduced) _wave.forward(from: 0);
  }

  /// Berhenti menyedot tanpa efek keberhasilan.
  void stop() => settle(calm: false);

  void settle({required bool calm}) {
    field.setMode(FieldMode.orbit, time);
    _to(_work, 0, 600);
    _to(_junk, calm ? 0 : 1, 1000);
    _to(_relief, calm ? 1 : 0, 1000);
  }

  /// Memutar ulang hasil yang sudah ada. Tidak menghapus apa pun.
  Future<void> replay() async {
    suck();
    if (!_reduced) await _hold.forward(from: 0);
    if (field.mode == FieldMode.suck) await succeed();
  }

  TickerFuture _to(AnimationController controller, double target, int ms) {
    if (_reduced || ms == 0) {
      controller.value = target;
      return TickerFuture.complete();
    }
    return controller.animateTo(
      target,
      duration: Duration(milliseconds: ms),
      curve: Curves.easeInOutSine,
    );
  }

  void _tick(Duration elapsed) {
    final now = _base + elapsed.inMicroseconds / Duration.microsecondsPerSecond;
    final passed = math.max(0.0, now - _time.value);
    _spin +=
        passed *
        (1 + 2.5 * work + (_collapsing ? 9 * press * press : 0) + 3 * warp);
    if (effect == HoldEffect.warp) {
      _warpClock += passed * Warp.speed(warp, glow);
    }
    field.advance(now);
    _time.value = now;
  }

  /// Mengurangi partikel bila seperempat dari 90 bingkai melewati 60 fps, dan
  /// mengembalikannya setelah lancar lagi sekitar enam detik.
  void _watchFrames(List<FrameTiming> timings) {
    for (final timing in timings) {
      _frames++;
      final slowest = timing.buildDuration > timing.rasterDuration
          ? timing.buildDuration
          : timing.rasterDuration;
      if (slowest.inMicroseconds > 16600) _slowFrames++;
    }
    if (_frames < 90) return;
    if (_slowFrames * 4 > _frames) {
      _smoothWindows = 0;
      if (_step.value < _particleSteps.length - 1) _step.value++;
    } else if (_step.value > 0 && ++_smoothWindows >= 4) {
      _smoothWindows = 0;
      _step.value--;
    }
    _frames = 0;
    _slowFrames = 0;
  }

  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(_watchFrames);
    _clock.dispose();
    for (final controller in [
      _relief,
      _junk,
      _wave,
      _hold,
      _work,
      _scan,
      _burst,
    ]) {
      controller.dispose();
    }
    _press.dispose();
    _time.dispose();
    _step.dispose();
  }
}
