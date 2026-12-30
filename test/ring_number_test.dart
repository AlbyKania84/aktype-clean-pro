import 'package:aktype_clean_pro/data/cleaner_repository.dart';
import 'package:aktype_clean_pro/ui/cleaner_view_model.dart';
import 'package:aktype_clean_pro/util/format.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_repository.dart';
import 'screen_helpers.dart';

/// Cincin hanya boleh menampilkan yang benar-benar dihapus saat ditahan.
void main() {
  setUpAll(loadFonts);

  ScanResult withoutCache() => sampleScan()..apps = [];

  test('angka cincin sama dengan ukuran yang dikirim untuk dihapus', () async {
    for (final mode in CleanMode.values) {
      for (final cache in [true, false]) {
        for (final chosen in [0, 1, 4]) {
          final repository = FakeRepository(reviewed: true, mode: mode);
          final model = CleanerViewModel(repository);
          await model.start();
          final scan = model.scan!;
          model
            ..setIncludeCache(cache)
            ..toggleFiles(scan.files.take(chosen), true);
          final shown = model.selectedBytes;
          expect(
            shown + model.waitingBytes,
            (cache ? model.cacheBytes : 0) +
                (model.cacheOnly ? 0 : model.filesBytes),
          );
          final cleaned = await model.clean();
          final sent = repository.lastRequest;
          expect(cleaned, sent != null);
          final deleted = sent == null
              ? 0
              : (sent.clearCache ? model.cacheBytes : 0) +
                    scan.files
                        .where((f) => sent.paths.contains(f.path))
                        .fold<int>(0, (sum, f) => sum + f.bytes);
          expect(shown, deleted, reason: '$mode cache $cache pilih $chosen');
        }
      }
    }
  });

  testWidgets('cache bersih, File sisa ada: angkanya nol dan ditunjukkan', (
    tester,
  ) async {
    final repository = FakeRepository(reviewed: true, scan: withoutCache());
    await openApp(tester, repository);
    final waiting = formatBytes(942200000);
    expect(find.text('cache sudah bersih'), findsOneWidget);
    expect(find.text('bisa dibersihkan'), findsNothing);
    expect(find.text('Tahan untuk membersihkan'), findsNothing);
    expect(find.text('0'), findsOneWidget);
    expect(find.text('$waiting lagi di File sisa'), findsOneWidget);
    await shot(tester, '160_cache_bersih');

    await holdCore(tester);
    await run(tester, 100);
    expect(repository.lastRequest, isNull);
    expect(
      find.text('Cache sudah bersih. Pilih File sisa di bawah'),
      findsOneWidget,
    );
    await run(tester, 3500);

    await tester.tap(find.text('$waiting lagi di File sisa'));
    await run(tester, 800);
    expect(find.text('Pilih semua'), findsOneWidget);
    await tester.tap(find.text('Pilih semua'));
    await run(tester, 300);
    await tester.tap(find.text('Hapus 4 yang dipilih'));
    await run(tester, 600);
    expect(repository.lastRequest!.paths, hasLength(4));
    expect(repository.lastRequest!.clearCache, isFalse);
    await run(tester, 5000);
  });

  testWidgets('pilihan di File sisa ikut dihitung dan ikut dihapus', (
    tester,
  ) async {
    final repository = FakeRepository(reviewed: true, scan: withoutCache());
    await openApp(tester, repository);
    await tester.tap(find.textContaining('lagi di File sisa'));
    await run(tester, 800);
    await tester.tap(find.text('Pilih semua'));
    await run(tester, 300);
    await tester.pageBack();
    await run(tester, 800);
    expect(find.text('bisa dibersihkan'), findsOneWidget);
    expect(find.text('942'), findsOneWidget);
    expect(find.textContaining('lagi di File sisa'), findsNothing);
    await holdCore(tester);
    await run(tester, 600);
    expect(repository.lastRequest!.paths, hasLength(4));
    await run(tester, 5000);
  });

  testWidgets('Hanya cache tidak mengajak memilih file', (tester) async {
    final repository = FakeRepository(
      reviewed: true,
      mode: CleanMode.cacheOnly,
      scan: withoutCache(),
    );
    await openApp(tester, repository);
    expect(find.text('cache sudah bersih'), findsOneWidget);
    expect(find.textContaining('lagi di File sisa'), findsNothing);
  });

  testWidgets('tanpa jalur pembersih, cincin tidak menjanjikan apa pun', (
    tester,
  ) async {
    final repository = FakeRepository(reviewed: true, shizuku: false);
    await openApp(tester, repository);
    expect(find.text('perlu izin dulu'), findsOneWidget);
    expect(find.text('bisa dibersihkan'), findsNothing);
    expect(find.text('Tahan untuk membuka Izin'), findsOneWidget);
  });

  testWidgets('yang gagal dihapus langsung terlihat dengan alasannya', (
    tester,
  ) async {
    final repository = FakeRepository(reviewed: true, scan: withoutCache())
      ..freed = 0
      ..failed = [
        FailedItem(
          path: '/storage/emulated/0/Download/game.apk',
          reason: 'File berubah sejak dipindai',
        ),
      ];
    await openApp(tester, repository);
    await tester.tap(find.textContaining('lagi di File sisa'));
    await run(tester, 800);
    await tester.tap(find.text('Pilih semua'));
    await run(tester, 300);
    await tester.tap(find.text('Hapus 4 yang dipilih'));
    await run(tester, 6000);
    expect(find.text('1 tidak terhapus'), findsOneWidget);
    expect(find.text('game.apk'), findsOneWidget);
    expect(find.text('File berubah sejak dipindai'), findsOneWidget);
    await shot(tester, '161_gagal');
  });
}
