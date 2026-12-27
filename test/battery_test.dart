import 'package:aktype_clean_pro/data/cleaner_repository.dart';
import 'package:aktype_clean_pro/ui/battery/battery_text.dart';
import 'package:aktype_clean_pro/ui/device/device_text.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_repository.dart';
import 'screen_helpers.dart';

BatteryLive _live({
  int? milliAmps = 1240,
  int? milliVolts = 4182,
  bool plugged = true,
}) => BatteryLive(
  percent: 64,
  tenthsCelsius: 341,
  milliVolts: milliVolts,
  milliAmps: milliAmps,
  charging: plugged,
  plugged: plugged,
  health: 2,
  technology: 'Li-poly',
  source: plugged ? PowerSource.ac : null,
);

ChargeRun _run(
  int day,
  int mah, {
  ChargeMethod method = ChargeMethod.counter,
}) => ChargeRun(
  endedMs: DateTime(2026, 12, day, 6, 30).millisecondsSinceEpoch,
  fromPercent: 21,
  toPercent: 71,
  milliAmpHours: mah,
  method: method,
);

Finder _row(String label, String value) => find.byWidgetPredicate(
  (w) => w is InfoLine && w.label == label && (w.value ?? refused) == value,
);

Future<void> _see(WidgetTester tester, Finder what) async {
  await tester.scrollUntilVisible(
    what,
    120,
    scrollable: find.byType(Scrollable).last,
  );
  await run(tester, 100);
}

Future<void> _open(WidgetTester tester, FakeRepository repository) async {
  await openApp(tester, repository);
  await openFeature(tester, 'Info baterai');
}

Future<void> _health(WidgetTester tester) async {
  await tester.tap(find.text('Kesehatan'));
  await run(tester, 600);
}

void main() {
  setUpAll(loadFonts);

  test('batas grafik mencakup semua nilai dan garis nol', () {
    expect(chartRange([1200, 1240]), (0, 1500));
    expect(chartRange([-300, -412]), (-500, 0));
    expect(chartRange([-300, 900]), (-500, 1000));
    expect(chartRange([5]), (0, 100));
  });

  testWidgets('Sekarang: arus, tegangan, daya, dan sumbernya', (tester) async {
    final repository = FakeRepository(reviewed: true)..battery = _live();
    await _open(tester, repository);
    await run(tester, 1000);
    repository.battery = _live(milliAmps: 980);
    await run(tester, 2000);
    repository.battery = _live();
    await run(tester, 2000);
    expect(find.text('+1240'), findsOneWidget);
    expect(find.text('Sedang diisi, 64%'), findsOneWidget);
    expect(find.text('980 sampai 1240 mA'), findsOneWidget);
    expect(_row('Tegangan', '4,182 V'), findsOneWidget);
    expect(_row('Daya ke baterai', '5,2 W'), findsOneWidget);
    expect(_row('Sumber daya', 'Pengisi daya (AC)'), findsOneWidget);
    await shot(tester, '120_baterai_sekarang');

    repository.battery = _live(milliAmps: -412, plugged: false);
    await run(tester, 1200);
    expect(find.text('−412'), findsOneWidget);
    expect(find.text('Dipakai, 64%'), findsOneWidget);
    expect(_row('Daya terpakai', '1,7 W'), findsOneWidget);
    expect(_row('Sumber daya', 'Baterai'), findsOneWidget);
    await shot(tester, '121_baterai_dipakai');
  });

  testWidgets('arus yang ditutup HP tidak diganti angka', (tester) async {
    await _open(
      tester,
      FakeRepository(reviewed: true)..battery = _live(milliAmps: null),
    );
    expect(find.text('Arus tidak dibuka oleh HP ini'), findsOneWidget);
    expect(find.byKey(const Key('grafik arus')), findsNothing);
    expect(_row('Daya ke baterai', refused), findsOneWidget);
  });

  testWidgets('hanya membaca selama layarnya terlihat', (tester) async {
    final repository = FakeRepository(reviewed: true);
    await _open(tester, repository);
    final before = repository.batteryReads;
    await run(tester, 3000);
    expect(repository.batteryReads, inInclusiveRange(before + 2, before + 4));
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    final paused = repository.batteryReads;
    await run(tester, 3000);
    expect(repository.batteryReads, paused);
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await run(tester, 100);
    await tester.pageBack();
    await run(tester, 800);
    final closed = repository.batteryReads;
    await run(tester, 2000);
    expect(repository.batteryReads, closed);
  });

  testWidgets('Kesehatan bisa dibuka dengan menggeser', (tester) async {
    await _open(tester, FakeRepository(reviewed: true));
    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
    await run(tester, 800);
    expect(find.text('Belum terukur'), findsOneWidget);
    await tester.fling(find.byType(PageView), const Offset(300, 0), 1000);
    await run(tester, 800);
    expect(find.byKey(const Key('grafik arus')), findsOneWidget);
  });

  testWidgets('di bawah tiga sesi tidak ada persentase', (tester) async {
    final repository = FakeRepository(reviewed: true)
      ..health.runs = [_run(26, 2050), _run(24, 2075)]
      ..health.valid = 2;
    await _open(tester, repository);
    await _health(tester);
    expect(find.text('Belum terukur'), findsOneWidget);
    expect(find.textContaining('baru ada 2'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^\d+%$')), findsNothing);
    await shot(tester, '122_kesehatan_belum');
  });

  testWidgets('tiga sesi: kesehatan, daftar sesi, dan catatan Android', (
    tester,
  ) async {
    final repository = FakeRepository(reviewed: true)
      ..learned = LearnedBattery(last: 4210, min: 4100, max: 4380)
      ..health.capacityMah = 4150
      ..health.valid = 4
      ..health.discarded = 1
      ..health.runs = [
        _run(26, 2050),
        _run(24, 2075),
        _run(22, 2100),
        _run(20, 2090, method: ChargeMethod.current),
      ];
    await _open(tester, repository);
    await _health(tester);
    expect(find.text('83%'), findsOneWidget);
    expect(find.text('Sekitar 4150 dari 5000 mAh saat baru'), findsOneWidget);
    expect(find.textContaining('bukan data pabrik'), findsOneWidget);
    await shot(tester, '123_kesehatan');
    await _see(tester, _row('Menurut Android', '4210 mAh (4100 sampai 4380)'));
    await _see(tester, _row('Sesi yang dibuang', '1'));
    await _see(tester, find.text('26 Des 2026, 06.30'));
    expect(find.text('21% ke 71%, 2050 mAh'), findsOneWidget);
    await shot(tester, '124_kesehatan_bawah');
  });

  testWidgets('catatan Android dari jalur padam dibaca setelah diketuk', (
    tester,
  ) async {
    final repository = FakeRepository(reviewed: true)
      ..learned = LearnedBattery(asleep: true)
      ..learnedAwake = LearnedBattery(last: 3000, asleep: false)
      ..learnedProblem = 'Wi-Fi mati.';
    await _open(tester, repository);
    await _health(tester);
    final ask = _row('Menurut Android', 'Ketuk untuk membaca');
    await _see(tester, ask);
    expect(repository.learnedByUser, isFalse);
    await tester.tap(ask);
    await run(tester, 300);
    expect(repository.learnedByUser, isTrue);
    expect(find.textContaining('Wi-Fi mati.'), findsOneWidget);
    repository.learnedProblem = null;
    await tester.tap(ask);
    await run(tester, 300);
    await _see(tester, _row('Menurut Android', '3000 mAh'));
    expect(find.textContaining('Wi-Fi mati.'), findsNothing);
  });

  testWidgets('di atas 100% tidak dipotong, dan dua sel dijelaskan', (
    tester,
  ) async {
    final repository = FakeRepository(reviewed: true)
      ..health.capacityMah = 5200
      ..health.valid = 3;
    await _open(tester, repository);
    await _health(tester);
    expect(find.text('104%'), findsOneWidget);
    expect(find.textContaining('dua sel'), findsNothing);
    repository.health.capacityMah = 2450;
    await run(tester, 2500);
    expect(find.text('49%'), findsOneWidget);
    expect(find.textContaining('dua sel'), findsOneWidget);
  });

  testWidgets('kapasitas saat baru diminta dan bisa dibetulkan', (
    tester,
  ) async {
    final repository = FakeRepository(reviewed: true)
      ..health.designMah = null
      ..health.capacityMah = 4150
      ..health.valid = 3;
    await _open(tester, repository);
    await _health(tester);
    expect(find.text('4150 mAh'), findsOneWidget);
    expect(find.textContaining(RegExp(r'^\d+%$')), findsNothing);
    await _see(tester, find.text('Kapasitas saat baru'));
    await tester.tap(find.text('Kapasitas saat baru'));
    await run(tester, 600);
    await tester.enterText(find.byType(TextField), '12');
    await tester.tap(find.text('Simpan'));
    await run(tester, 400);
    expect(find.text('Isi antara 500 dan 30000 mAh'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '5000');
    await tester.tap(find.text('Simpan'));
    await run(tester, 800);
    expect(repository.health.designMah, 5000);
    expect(find.text('83%'), findsOneWidget);
  });

  testWidgets('mulai ukur, berjalan, dihentikan, dan alasannya', (
    tester,
  ) async {
    final repository = FakeRepository(reviewed: true)
      ..chargeProblem = 'Sambungkan pengisi daya dulu';
    await _open(tester, repository);
    await _health(tester);
    await tester.tap(find.text('Mulai ukur'));
    await run(tester, 600);
    expect(find.text('Sambungkan pengisi daya dulu'), findsOneWidget);

    repository.chargeProblem = null;
    await tester.tap(find.text('Mulai ukur'));
    await run(tester, 600);
    expect(find.text('Mengukur, dari 21% ke 34%'), findsOneWidget);
    await shot(tester, '125_kesehatan_mengukur');
    await tester.tap(find.text('Hentikan'));
    await run(tester, 2600);
    expect(find.textContaining('Baterai baru naik 13%'), findsOneWidget);
    expect(find.text('Mulai ukur'), findsOneWidget);
  });

  testWidgets('hapus sesi menanyakan dulu', (tester) async {
    final repository = FakeRepository(reviewed: true)
      ..health.capacityMah = 4150
      ..health.valid = 3
      ..health.runs = [_run(26, 2050), _run(24, 2075), _run(22, 2100)];
    await _open(tester, repository);
    await _health(tester);
    await _see(tester, find.text('Hapus semua sesi'));
    await tester.tap(find.text('Hapus semua sesi'));
    await run(tester, 600);
    await tester.tap(find.text('Batal'));
    await run(tester, 600);
    expect(repository.health.valid, 3);
    await tester.tap(find.text('Hapus semua sesi'));
    await run(tester, 600);
    await tester.tap(find.text('Hapus sesi'));
    await run(tester, 800);
    expect(repository.health.valid, 0);
    expect(find.text('Hapus semua sesi'), findsNothing);
  });

  testWidgets('dibuka juga dari tab Baterai di Info HP', (tester) async {
    await openApp(tester, FakeRepository(reviewed: true));
    await openFeature(tester, 'Info HP');
    await tester.tap(find.text('Baterai'));
    await run(tester, 600);
    await _see(tester, find.text('Selengkapnya'));
    await tester.tap(find.text('Selengkapnya'));
    await run(tester, 800);
    expect(find.text('Info baterai'), findsOneWidget);
  });

  for (final (width, height, scale) in [
    (320.0, 568.0, 1.0),
    (320.0, 568.0, 1.6),
    (393.0, 851.0, 1.3),
    (800.0, 1280.0, 1.0),
    (1280.0, 800.0, 1.3),
  ]) {
    testWidgets('utuh di ${width.toInt()} teks ${scale}x', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final repository = FakeRepository(reviewed: true)
        ..battery = _live()
        ..learned = LearnedBattery(last: 4210, min: 4100, max: 4380)
        ..health.capacityMah = 2450
        ..health.valid = 3
        ..health.problem =
            'Baterai baru naik 13%, butuh paling sedikit 40% tanpa dicabut.'
        ..health.runs = [_run(26, 2050), _run(24, 2075), _run(22, 2100)];
      await openApp(tester, repository);
      tester.view.physicalSize = Size(width * 2, height * 2);
      tester.view.devicePixelRatio = 2;
      await run(tester, 1000);
      await openFeature(tester, 'Info baterai');
      expect(tester.takeException(), isNull);
      await shot(tester, '126_baterai_${width.toInt()}_$scale');
      await _health(tester);
      expect(tester.takeException(), isNull);
      await _see(tester, find.text('Hapus semua sesi'));
      expect(tester.takeException(), isNull);
      await shot(tester, '127_kesehatan_${width.toInt()}_$scale');
    });
  }
}
