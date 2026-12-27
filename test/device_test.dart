import 'package:aktype_clean_pro/data/cleaner_repository.dart';
import 'package:aktype_clean_pro/ui/device/device_text.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_repository.dart';
import 'screen_helpers.dart';

Future<void> _tab(WidgetTester tester, String name) async {
  await tester.tap(find.text(name));
  await run(tester, 600);
}

Finder _row(String label, String value) => find.byWidgetPredicate(
  (w) => w is InfoLine && w.label == label && (w.value ?? refused) == value,
);

void main() {
  setUpAll(loadFonts);

  test('kelompok inti dari kecepatan tertinggi, bukan susunan tetap', () {
    CpuCoreInfo core(int i, int? khz, String type) =>
        CpuCoreInfo(index: i, maxKhz: khz, type: type);
    final three = coreGroups([
      core(0, 1800000, 'Cortex-A55'),
      core(1, 1800000, 'Cortex-A55'),
      core(2, 2400000, 'Cortex-A78'),
      core(3, 3000000, '0xd99'),
      core(4, null, 'Cortex-A55'),
    ]);
    expect(three.map((g) => g.cores.length), [1, 1, 2, 1]);
    expect(three.map((g) => g.maxKhz), [3000000, 2400000, 1800000, null]);
    expect(three.first.describe(), '1 × 0xd99, 3,00 GHz');
    expect(three.last.name, 'Inti lain');
    expect(coreGroups([core(0, 2000000, 'A')]).single.name, 'Inti');
    expect(coreGroups([]), isEmpty);
  });

  test('angka memakai koma dan dibulatkan seperti biasa', () {
    expect(decimal(2.05, 1), '2,1');
    expect(decimal(-0.02, 1), '0,0');
    expect(decimal(-412, 0), '−412');
  });

  test('lama menyala dan tanggal ditulis lengkap', () {
    expect(uptimeText(59000), '0 menit');
    expect(uptimeText(65 * 60000), '1 jam 5 menit');
    expect(uptimeText(52 * 3600000), '2 hari 4 jam');
    expect(patchText('2024-08-01'), '1 Agu 2024');
    expect(patchText('aneh'), 'aneh');
  });

  test('empat kelompok dan sepuluh inti tetap terbaca', () {
    final groups = coreGroups([
      for (var i = 0; i < 10; i++)
        CpuCoreInfo(
          index: i,
          maxKhz: i < 4
              ? 1950000
              : i < 7
              ? 2600000
              : i < 9
              ? 2900000
              : 3300000,
          type: 'Cortex-A520',
        ),
    ]);
    expect(groups.map((g) => g.cores.length), [1, 2, 3, 4]);
    expect(groups.last.describe(), '4 × Cortex-A520, 1,95 GHz');
  });

  testWidgets('tab CPU: chip, inti yang mati, dan yang ditutup HP', (
    tester,
  ) async {
    final repository = FakeRepository(reviewed: true);
    await openApp(tester, repository);
    await openFeature(tester, 'Info HP');
    await shot(tester, '90_info_cpu');
    expect(find.text('Helio G95'), findsOneWidget);
    expect(find.text('Mediatek MT6785V/CD, 12 nm, 8 inti'), findsOneWidget);
    expect(find.text('2 inti kencang'), findsOneWidget);
    expect(find.text('6 inti hemat daya'), findsOneWidget);
    expect(find.text('-'), findsOneWidget, reason: 'satu inti mati');
    expect(_row('Inti kencang', '2 × Cortex-A76, 2,05 GHz'), findsOneWidget);
    expect(_row('Status panas', 'Normal'), findsOneWidget);
    expect(_row('Beban GPU', 'Tidak dibuka oleh HP ini'), findsOneWidget);
  });

  testWidgets('isi tab lain', (tester) async {
    final repository = FakeRepository(reviewed: true);
    await openApp(tester, repository);
    await openFeature(tester, 'Info HP');
    await _tab(tester, 'Memori');
    await shot(tester, '91_info_memori');
    expect(find.text('2,1 GB kosong'), findsOneWidget);
    expect(_row('Memori tambahan (swap)', '1,2 dari 3,0 GB'), findsOneWidget);
    expect(_row('RAM terpasang', refused), findsOneWidget);
    expect(find.text('Terpakai 3,6 GB'), findsOneWidget);

    await _tab(tester, 'Baterai');
    await shot(tester, '92_info_baterai');
    expect(find.text('78%'), findsOneWidget);
    expect(find.text('Dipakai, tidak sedang diisi'), findsOneWidget);
    expect(_row('Suhu', '33,4 °C'), findsOneWidget);
    expect(_row('Tegangan', '4,08 V'), findsOneWidget);
    expect(_row('Arus', '−412 mA'), findsOneWidget);
    expect(_row('Jumlah siklus isi ulang', refused), findsOneWidget);

    await _tab(tester, 'Layar');
    await shot(tester, '93_info_layar');
    expect(find.text('6,43 inci'), findsOneWidget);
    expect(_row('Kecepatan layar', '60 Hz'), findsOneWidget);
    expect(_row('Kecerahan sekarang', '118 dari 255'), findsOneWidget);
    expect(_row('Kamera belakang', '64 + 8 MP'), findsOneWidget);

    await _tab(tester, 'Sistem');
    await shot(tester, '94_info_sistem');
    expect(find.text('POCO M5s'), findsOneWidget);
    expect(find.text('Android 13, MIUI 14'), findsOneWidget);
    expect(_row('Patch keamanan', '1 Agu 2024'), findsOneWidget);
    expect(_row('Menyala sejak', '2 hari 4 jam'), findsOneWidget);
    expect(_row('Akses aplikasi', 'Shizuku'), findsOneWidget);
    expect(_row('Akselerometer', '0,1  9,7  0,0'), findsOneWidget);
    expect(_row('Sensor cahaya', '118 lux'), findsOneWidget);
  });

  testWidgets('tab bisa digeser dan tetap seirama dengan namanya', (
    tester,
  ) async {
    final repository = FakeRepository(reviewed: true);
    await openApp(tester, repository);
    await openFeature(tester, 'Info HP');
    bool on(String name) => tester
        .widgetList<Semantics>(
          find.ancestor(of: find.text(name), matching: find.byType(Semantics)),
        )
        .any((s) => s.properties.selected ?? false);
    expect(on('CPU'), isTrue);
    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
    await run(tester, 800);
    expect(on('Memori'), isTrue);
    final cpu = repository.cpuReads;
    await run(tester, 2000);
    expect(repository.cpuReads, cpu);
    await tester.fling(find.byType(PageView), const Offset(300, 0), 1000);
    await run(tester, 800);
    expect(on('CPU'), isTrue);
    // Tab yang hanya dilewati tidak ikut dibaca.
    final battery = repository.batteryReads;
    await _tab(tester, 'Sistem');
    expect(on('Sistem'), isTrue);
    expect(repository.batteryReads, battery);
    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
    await run(tester, 800);
    expect(on('Sistem'), isTrue);
  });

  testWidgets('hanya membaca tab yang terlihat dan berhenti di latar', (
    tester,
  ) async {
    final repository = FakeRepository(reviewed: true);
    await openApp(tester, repository);
    await openFeature(tester, 'Info HP');
    final before = repository.cpuReads;
    await run(tester, 3000);
    expect(repository.cpuReads - before, inInclusiveRange(2, 4));

    await _tab(tester, 'Baterai');
    final cpu = repository.cpuReads;
    await run(tester, 2500);
    expect(repository.cpuReads, cpu);
    expect(repository.batteryReads, greaterThan(1));

    await _tab(tester, 'Sistem');
    expect(repository.sensorListeners, 1);
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await run(tester, 200);
    expect(repository.sensorListeners, 0);
    final battery = repository.batteryReads;
    await run(tester, 3000);
    expect(repository.batteryReads, battery);
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await run(tester, 200);
    expect(repository.sensorListeners, 1);
    await tester.pageBack();
    await run(tester, 800);
    expect(repository.sensorListeners, 0);
  });

  for (final scale in [1.3, 1.8]) {
    testWidgets('Info HP utuh di layar kecil teks ${scale}x', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await openApp(tester, FakeRepository(reviewed: true));
      tester.view.physicalSize = const Size(720, 1280);
      tester.view.devicePixelRatio = 2;
      await run(tester, 1000);
      await openFeature(tester, 'Info HP');
      for (final name in ['CPU', 'Memori', 'Baterai', 'Layar', 'Sistem']) {
        await _tab(tester, name);
        expect(tester.takeException(), isNull, reason: name);
      }
      await shot(tester, '95_info_kecil_$scale');
    });
  }
}
