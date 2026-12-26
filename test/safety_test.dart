import 'package:aktype_clean_pro/data/cleaner_repository.dart';
import 'package:aktype_clean_pro/ui/cleaner_view_model.dart';
import 'package:aktype_clean_pro/ui/history_text.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_repository.dart';
import 'screen_helpers.dart';

void main() {
  setUpAll(loadFonts);

  FakeRepository cacheOnly({bool welcomeSeen = true}) => FakeRepository(
    reviewed: true,
    mode: CleanMode.cacheOnly,
    welcomeSeen: welcomeSeen,
  );

  test(
    'Hanya cache: file tidak dihitung, tidak terpilih, tidak dikirim',
    () async {
      final repository = cacheOnly();
      final model = CleanerViewModel(repository);
      await model.start();
      expect(model.totalBytes, model.cacheBytes);
      model.toggleFiles(model.scan!.files, true);
      expect(model.selectedPaths, isEmpty);
      expect(await model.setMode(CleanMode.full, understood: false), isNotNull);
      expect(model.cacheOnly, isTrue);
      expect(await model.setMode(CleanMode.full, understood: true), isNull);
      expect(
        model.selectedPaths,
        isEmpty,
        reason: 'tidak ada centang otomatis',
      );
      expect(model.totalBytes, greaterThan(model.cacheBytes));
      model.toggleFiles(model.scan!.files, true);
      await model.setMode(CleanMode.cacheOnly, understood: false);
      expect(model.selectedPaths, isEmpty);
      await model.clean();
      expect(repository.lastRequest!.paths, isEmpty);
      expect(repository.lastRequest!.clearCache, isTrue);
    },
  );

  test('kalimat Riwayat tidak mengaku terhapus tanpa bukti', () {
    HistoryApp app(int before, int? after) => HistoryApp(
      packageName: 'a',
      label: 'A',
      beforeBytes: before,
      afterBytes: after,
    );
    expect(
      appChange(app(9000000, 1000000)).text,
      'Cache dari 9,0 MB menjadi 1,0 MB',
    );
    expect(appChange(app(9000000, 9000000)).shrunk, isFalse);
    expect(appChange(app(9000000, 9500000)).text, startsWith('Tidak mengecil'));
    expect(appChange(app(9000000, null)).text, contains('tidak terukur'));
    expect(
      appChange(app(5800000000, 5799000000)).text,
      startsWith('Berkurang 1,0 MB'),
    );
    expect(sampleSummary(freed: 0).lines, ['Tidak ada cache yang mengecil']);
    expect(sampleSummary(interrupted: true).lines, [
      'Terputus, hasil tidak lengkap',
    ]);
    final trashOnly = sampleSummary(cache: false, trashed: 2);
    expect(trashOnly.removedBytes, 0, reason: 'sampah masih memakai ruang');
  });

  testWidgets('layar pembuka sekali, lalu Pindai dulu', (tester) async {
    final repository = cacheOnly(welcomeSeen: false);
    await openApp(tester, repository);
    expect(find.text('Yang dihapus, dan yang tidak disentuh'), findsOneWidget);
    expect(find.text('Chat dan media WhatsApp'), findsOneWidget);
    expect(find.text('File sisa yang Anda centang'), findsNothing);
    expect(repository.scans, 0);
    await shot(tester, '30_pembuka');
    await tester.tap(find.text('Pindai dulu'));
    await run(tester, 1500);
    expect(repository.welcomeSeen, isTrue);
    expect(repository.scans, 1);
    expect(find.text('Rincian'), findsOneWidget);
    expect(repository.lastRequest, isNull);
    await tester.pageBack();
    await run(tester, 600);

    await tester.tap(find.byTooltip('Menu'));
    await run(tester, 400);
    await tester.tap(find.text('Yang dihapus dan tidak'));
    await run(tester, 600);
    expect(find.text('Memindai tidak menghapus apa pun.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await openApp(tester, repository);
    expect(find.text('Memindai tidak menghapus apa pun.'), findsNothing);
  });

  testWidgets('layar pembuka tanpa izin membuka Izin', (tester) async {
    final repository = cacheOnly(welcomeSeen: false)..shizuku = false;
    await openApp(tester, repository);
    await tester.tap(find.text('Pindai dulu'));
    await run(tester, 800);
    expect(find.text('Izin membaca'), findsOneWidget);
    await tester.pageBack();
    await run(tester, 1000);
    expect(repository.scans, 1);
  });

  testWidgets('Beranda dan mode: Lengkap baru aktif setelah dicentang', (
    tester,
  ) async {
    final repository = cacheOnly();
    await openApp(tester, repository);
    expect(find.text('cache siap dihapus'), findsOneWidget);
    expect(find.text('Belum ada'), findsOneWidget);
    expect(find.text('File lain tidak bisa dihapus'), findsOneWidget);
    expect(find.text('Analisis penyimpanan'), findsNothing);
    final buttons = [find.text('Pindai dulu'), find.text('Bersihkan')];
    expect(
      tester.getCenter(buttons[0]).dy,
      tester.getCenter(buttons[1]).dy,
      reason: 'berdampingan',
    );
    await shot(tester, '31_beranda_cache');

    await tester.tap(find.text('Mode Hanya cache'));
    await run(tester, 600);
    expect(find.byType(OutlinedButton), findsNothing);
    await shot(tester, '32_mode');
    await tester.tap(find.text('Lengkap'));
    await run(tester, 300);
    OutlinedButton activate() => tester.widget(
      find.widgetWithText(OutlinedButton, 'Aktifkan mode Lengkap'),
    );
    expect(activate().onPressed, isNull);
    await tester.tap(find.byType(Checkbox));
    await run(tester, 300);
    expect(activate().onPressed, isNotNull);
    await shot(tester, '33_mode_lengkap');
    await tester.tap(find.text('Aktifkan mode Lengkap'));
    await run(tester, 800);
    expect(repository.mode, CleanMode.full);
    expect(find.text('Mode Lengkap'), findsOneWidget);
    expect(find.text('4 file sisa, belum dipilih'), findsOneWidget);
    expect(find.text('bisa dibersihkan'), findsOneWidget);
    await shot(tester, '34_beranda_lengkap');
  });

  testWidgets('Hanya cache: file terlihat, tetapi tombol hapus mati', (
    tester,
  ) async {
    final repository = cacheOnly();
    await openApp(tester, repository);
    await tester.tap(find.text('Cache aplikasi'));
    await run(tester, 600);
    expect(find.textContaining('file sisa hanya bisa dilihat'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await run(tester, 600);
    final checks = tester.widgetList<Checkbox>(find.byType(Checkbox));
    expect(checks, isNotEmpty);
    expect(checks.every((check) => check.onChanged == null), isTrue);
    await shot(tester, '35_rincian_cache');
    await tester.pageBack();
    await run(tester, 600);

    await tester.tap(find.byTooltip('Menu'));
    await run(tester, 400);
    await tester.tap(find.text('Analisis penyimpanan'));
    await run(tester, 800);
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await run(tester, 600);
    await tester.tap(find.text('Semua folder'));
    await run(tester, 600);
    await tester.tap(find.byType(Checkbox).first);
    await run(tester, 300);
    OutlinedButton review() => tester.widget(
      find.widgetWithText(OutlinedButton, 'Tinjau penghapusan'),
    );
    expect(review().onPressed, isNull);
    await shot(tester, '36_analisis_terkunci');
    await tester.tap(find.text('Ubah mode'));
    await run(tester, 600);
    await tester.tap(find.text('Lengkap'));
    await run(tester, 300);
    await tester.tap(find.byType(Checkbox).last);
    await run(tester, 300);
    await tester.tap(find.text('Aktifkan mode Lengkap'));
    await run(tester, 800);
    expect(review().onPressed, isNotNull);
    expect(repository.ran, isNull);
  });

  testWidgets('Riwayat: daftar, rincian, terputus, dan hapus catatan', (
    tester,
  ) async {
    final repository = cacheOnly()
      ..entries = sampleHistory()
      ..unreadable = 1;
    await openApp(tester, repository);
    expect(find.text('5,72 GB'), findsWidgets);
    await tester.tap(find.text('Riwayat'));
    await run(tester, 600);
    expect(
      find.textContaining('Terputus, hasil tidak lengkap'),
      findsOneWidget,
    );
    expect(find.textContaining('100 catatan terakhir'), findsOneWidget);
    expect(find.textContaining('1 catatan rusak'), findsOneWidget);
    await shot(tester, '37_riwayat');

    await tester.tap(find.text('Cache aplikasi').first);
    await run(tester, 600);
    expect(find.text('Cache dari 5,80 GB menjadi 100 MB'), findsOneWidget);
    expect(find.text('Tidak berubah, 50 MB'), findsNothing);
    await tester.tap(find.textContaining('Tampilkan 1 aplikasi'));
    await run(tester, 200);
    expect(find.text('Tidak berubah, 50 MB'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('TikTok')).dy,
      lessThan(tester.getTopLeft(find.text('Instagram')).dy),
    );
    await shot(tester, '38_riwayat_cache');
    await tester.pageBack();
    await run(tester, 600);

    await tester.tap(find.text('Analisis penyimpanan'));
    await run(tester, 600);
    expect(find.text('Di sampah Android sampai 1 Agu 2026'), findsOneWidget);
    expect(find.text('Di sampah Android'), findsOneWidget);
    expect(find.text('Gagal dihapus: Ditolak oleh sistem'), findsOneWidget);
    expect(find.textContaining('12.000 file lain'), findsOneWidget);
    await shot(tester, '39_riwayat_file');
    await tester.pageBack();
    await run(tester, 600);

    await tester.tap(find.byTooltip('Hapus catatan riwayat'));
    await run(tester, 400);
    await tester.tap(find.text('Batal'));
    await run(tester, 400);
    expect(repository.entries, isNotEmpty);
    await tester.tap(find.byTooltip('Hapus catatan riwayat'));
    await run(tester, 400);
    await tester.tap(find.text('Hapus catatan'));
    await run(tester, 600);
    expect(find.text('Belum ada'), findsOneWidget);
    expect(repository.lastRequest, isNull);
  });

  testWidgets('layar kecil dengan teks 1,3x tidak terpotong', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final repository = cacheOnly(welcomeSeen: false)..entries = sampleHistory();
    await openApp(tester, repository);
    tester.view.physicalSize = const Size(720, 1280);
    tester.view.devicePixelRatio = 2;
    await run(tester, 500);
    await shot(tester, '40_kecil_pembuka');
    await tester.tap(find.text('Pindai dulu'));
    await run(tester, 1500);
    await tester.pageBack();
    await run(tester, 600);
    await shot(tester, '41_kecil_beranda');
    await tester.ensureVisible(find.text('Mode Hanya cache'));
    await tester.tap(find.text('Mode Hanya cache'));
    await run(tester, 600);
    await tester.tap(find.text('Lengkap'));
    await run(tester, 300);
    await shot(tester, '42_kecil_mode');
    await tester.pageBack();
    await run(tester, 600);
    await tester.ensureVisible(find.text('Riwayat'));
    await tester.tap(find.text('Riwayat'));
    await run(tester, 600);
    await shot(tester, '43_kecil_riwayat');
    await tester.tap(find.text('Analisis penyimpanan'));
    await run(tester, 600);
    expect(tester.takeException(), isNull);
  });
}
