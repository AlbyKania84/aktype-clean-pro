import 'dart:async';

import 'package:aktype_clean_pro/data/cleaner_repository.dart';
import 'package:aktype_clean_pro/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_repository.dart';
import 'screen_helpers.dart';

void main() {
  setUpAll(loadFonts);

  testWidgets('alur lengkap: Rincian, Proses menunggu, Hasil, Selesai', (
    tester,
  ) async {
    final hold = Completer<void>();
    final repository = FakeRepository()..holdClean = hold;
    await openApp(tester, repository);
    await shot(tester, '1_beranda');

    await tester.tap(find.text('Tinjau dan bersihkan'));
    await run(tester, 600);
    expect(find.text('Rincian'), findsOneWidget);
    expect(repository.lastRequest, isNull);
    await shot(tester, '2_rincian');
    expect(find.text('Telegram'), findsNothing);
    await tester.tap(find.text('Tampilkan semua 7 aplikasi'));
    await run(tester, 200);
    expect(find.text('Telegram'), findsOneWidget);
    expect(find.text('Cache internal'), findsNothing);
    await tester.tap(find.text('TikTok'));
    await run(tester, 400);
    expect(find.text('Cache internal'), findsOneWidget);
    expect(find.text('video'), findsOneWidget);
    expect(find.textContaining('412 file'), findsOneWidget);
    await shot(tester, '2b_rincian_folder');
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await run(tester, 600);
    await tester.tap(find.text('File APK di Download'));
    await run(tester, 300);
    await tester.tap(find.text('Download'));
    await run(tester, 300);
    expect(find.text('game.apk'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await run(tester, 600);
    await shot(tester, '2c_rincian_file');

    await tester.tap(find.textContaining('Bersihkan '));
    await run(tester, 1400);
    await shot(tester, '3_proses');
    expect(find.text('–'), findsOneWidget, reason: 'belum ada pengukuran');
    repository.events.add(
      WorkProgress(
        phase: WorkPhase.trimCache,
        done: 0,
        total: 0,
        freedBytes: 1230000000,
      ),
    );
    await run(tester, 100);
    expect(find.text('+1,23'), findsOneWidget);
    for (var frame = 0; frame < 4; frame++) {
      await run(tester, 50);
      await shot(tester, '3_urut_$frame');
    }
    await run(tester, 8000);
    expect(
      find.text('Selesai'),
      findsNothing,
      reason: 'pembersihan nyata belum selesai',
    );
    await shot(tester, '4_menunggu');

    hold.complete();
    await run(tester, 1700);
    await shot(tester, '5_gelombang');
    await run(tester, 1800);
    expect(find.text('+5,76'), findsOneWidget);
    expect(find.text('ruang kosong bertambah'), findsOneWidget);
    expect(find.text('11,2 GB'), findsOneWidget);
    expect(find.text('17,0 GB'), findsOneWidget);
    expect(find.text('Dibebaskan'), findsOneWidget);
    expect(find.text('TikTok'), findsOneWidget);
    await shot(tester, '6_hasil');
    await tester.drag(find.byType(ListView), const Offset(0, -1500));
    await run(tester, 600);
    await shot(tester, '6b_hasil_bawah');
    await tester.tap(find.text('Lihat rincian folder'));
    await run(tester, 600);
    await tester.tap(find.text('TikTok'));
    await run(tester, 1200);
    expect(find.text('video'), findsOneWidget);
    expect(find.textContaining('412 file, tersisa 2'), findsOneWidget);
    expect(find.textContaining('5 Jul 2026, 09.04'), findsOneWidget);
    expect(find.textContaining('11.200 MB menjadi 16.960 MB'), findsOneWidget);
    expect(find.text('Cek di Pengaturan Android'), findsOneWidget);
    await shot(tester, '6c_rincian_hasil');
    await tester.pageBack();
    await run(tester, 600);
    await tester.drag(find.byType(ListView), const Offset(0, 1500));
    await run(tester, 600);

    await tester.tap(find.text('Sebelum'));
    await run(tester, 1400);
    expect(find.textContaining('putar ulang hasil tadi'), findsOneWidget);
    await shot(tester, '7_sebelum');
    await tester.tap(find.text('Sesudah'));
    await run(tester, 4600);

    repository.nextScan = sampleScan(cacheScale: 60, withFiles: false);
    await tester.tap(find.text('Selesai'));
    await run(tester, 1600);
    expect(find.text('bisa dibersihkan'), findsOneWidget);
    await shot(tester, '8_beranda_lega');

    await tester.tap(find.byTooltip('Menu'));
    await run(tester, 400);
    await shot(tester, '8b_menu');
    await tester.tap(find.text('Hasil terakhir'));
    await run(tester, 600);
    expect(find.text('Rincian hasil'), findsOneWidget);
    await tester.pageBack();
    await run(tester, 600);

    await tester.tap(find.byTooltip('Menu'));
    await run(tester, 400);
    await tester.tap(find.text('Tentang aplikasi'));
    await run(tester, 600);
    expect(find.text('Versi 1.2.0 (4)'), findsOneWidget);
    await tester.runAsync(
      () => precacheImage(
        const AssetImage('assets/images/aktype_studio.png'),
        tester.element(find.text('Tentang aplikasi')),
      ),
    );
    await run(tester, 100);
    await shot(tester, '11_tentang');
    await tester.pageBack();
    await run(tester, 600);

    await tester.tap(find.byTooltip('Menu'));
    await run(tester, 400);
    await tester.tap(find.text('Izin'));
    await run(tester, 600);
    expect(find.text('Uji sambungan'), findsOneWidget);
    await shot(tester, '9_izin');
  });

  testWidgets('Pindai dulu: kemajuan nyata, lalu Rincian tanpa menghapus', (
    tester,
  ) async {
    final repository = FakeRepository(reviewed: true);
    await openApp(tester, repository);
    final hold = repository.holdScan = Completer<void>();
    await tester.tap(find.text('Pindai dulu'));
    await run(tester, 600);
    repository.events.add(
      WorkProgress(phase: WorkPhase.scanApps, done: 124, total: 310),
    );
    await run(tester, 600);
    expect(find.text('124'), findsOneWidget);
    expect(find.text('Rincian'), findsNothing);
    await shot(tester, '1b_pindai');
    hold.complete();
    await run(tester, 1200);
    expect(find.text('Rincian'), findsOneWidget);
    expect(find.textContaining('Bersihkan '), findsOneWidget);
    expect(repository.lastRequest, isNull);
  });

  testWidgets('tanpa Shizuku diarahkan ke Izin dan tidak menghapus', (
    tester,
  ) async {
    final repository = FakeRepository(reviewed: true, shizuku: false);
    await openApp(tester, repository);
    await tester.tap(find.textContaining('Bersihkan '));
    await run(tester, 600);
    expect(find.text('Buka Shizuku'), findsOneWidget);
    expect(repository.lastRequest, isNull);
  });

  testWidgets('tidak mengaku lega bila ruang tidak bertambah', (tester) async {
    final repository = FakeRepository(reviewed: true)
      ..freed = 0
      ..cacheError = 'SecurityException';
    await openApp(tester, repository);
    await tester.tap(find.textContaining('Bersihkan '));
    await run(tester, 5500);
    expect(find.text('ruang tidak bertambah'), findsOneWidget);
    expect(find.textContaining('Cache belum dibersihkan'), findsOneWidget);
    expect(find.text('ruang kosong bertambah'), findsNothing);
  });

  testWidgets('kurangi animasi: hasil muncul tanpa menunggu gerakan', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await openApp(tester, FakeRepository(reviewed: true));
    await tester.tap(find.textContaining('Bersihkan '));
    await run(tester, 500);
    expect(find.text('ruang kosong bertambah'), findsOneWidget);
  });

  testWidgets('teks besar di layar kecil tidak meluap', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final repository = FakeRepository(reviewed: true, shizuku: false);
    await openApp(tester, repository);
    tester.view.physicalSize = const Size(720, 1280);
    tester.view.devicePixelRatio = 2;
    await run(tester, 300);
    expect(tester.takeException(), isNull);
    repository.shizuku = true;
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(AktypeApp(repository: repository));
    await run(tester, 1500);
    await tester.ensureVisible(find.textContaining('Bersihkan '));
    await tester.tap(find.textContaining('Bersihkan '));
    await run(tester, 5500);
    expect(find.text('Selesai'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await shot(tester, '10_hasil_kecil');
  });
}
