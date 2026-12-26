import 'package:aktype_clean_pro/data/cleaner_repository.dart';
import 'package:aktype_clean_pro/ui/apps/app_text.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_repository.dart';
import 'screen_helpers.dart';

Future<void> _openManager(
  WidgetTester tester,
  FakeRepository repository,
) async {
  await openApp(tester, repository);
  await tester.tap(find.byTooltip('Menu'));
  await run(tester, 400);
  await tester.tap(find.text('Manajer aplikasi'));
  await run(tester, 800);
}

Future<void> _pick(WidgetTester tester, String label) async {
  final box = find.bySemanticsLabel('Pilih $label');
  await tester.scrollUntilVisible(
    box,
    120,
    scrollable: find
        .descendant(
          of: find.byType(ListView).last,
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.ensureVisible(box);
  await run(tester, 200);
  await tester.tap(box);
  await run(tester, 200);
}

void main() {
  setUpAll(loadFonts);

  test('pencarian dan filter', () {
    final apps = sampleManaged();
    List<String> names({
      bool installed = true,
      String query = '',
      AppOrigin origin = AppOrigin.all,
      AppRisk? risk,
    }) => [
      for (final app in filterApps(
        apps,
        installed: installed,
        query: query,
        origin: origin,
        risk: risk,
      ))
        app.label,
    ];
    expect(names(), hasLength(7));
    expect(names(installed: false), ['Musik']);
    expect(names(query: '  BROW '), ['Browser']);
    expect(names(query: 'miui'), ['Analytics']);
    expect(names(query: 'contoh gal'), ['Galeri']);
    expect(names(query: 'tidak ada'), isEmpty);
    expect(names(origin: AppOrigin.user), ['Game']);
    expect(names(risk: AppRisk.safe), ['Analytics', 'Browser']);
    expect(names(risk: AppRisk.danger), ['UI Sistem']);
    expect(names(risk: AppRisk.unknown), [
      'Layanan pabrik',
    ], reason: 'aplikasi yang dipasang sendiri memang tidak didaftar');
  });

  test('daftar yang disalin berisi perintah pemulihan', () {
    final text = exportRemoved(
      sampleManaged().where((app) => !app.installed).toList(),
    );
    expect(text, contains('Musik | com.contoh.musik'));
    expect(text, contains('install-existing --user 0 com.contoh.musik'));
    expect(listDateText('2026-12-23'), '23 Desember 2026');
    expect(listDateText('rusak'), 'rusak');
  });

  testWidgets('hapus, satu per satu untuk yang berisiko, lalu pulihkan', (
    tester,
  ) async {
    final repository = FakeRepository(reviewed: true);
    await _openManager(tester, repository);
    expect(find.text('7 aplikasi'), findsOneWidget);
    expect(find.text('Tinjau penghapusan'), findsNothing);
    await shot(tester, '70_manajer');

    await _pick(tester, 'Analytics');
    await _pick(tester, 'Peluncur');
    await _pick(tester, 'Layanan pabrik');
    expect(find.text('3 aplikasi dipilih'), findsOneWidget);
    await shot(tester, '71_manajer_dipilih');
    await tester.tap(find.text('Tinjau penghapusan'));
    await run(tester, 400);

    // Berisiko: tombolnya mati sampai dicentang.
    expect(find.text('Hapus Peluncur?'), findsOneWidget);
    expect(find.textContaining('reset pabrik'), findsOneWidget);
    await tester.tap(find.text('Hapus'));
    await run(tester, 300);
    expect(find.text('Hapus Peluncur?'), findsOneWidget);
    await tester.tap(find.text('Saya paham risikonya'));
    await run(tester, 200);
    await shot(tester, '72_manajer_berisiko');
    await tester.tap(find.text('Hapus'));
    await run(tester, 400);
    expect(find.text('Hapus Layanan pabrik?'), findsOneWidget);
    await tester.tap(find.text('Lewati ini'));
    await run(tester, 400);
    expect(find.text('Hapus 1 aplikasi?'), findsOneWidget);
    expect(find.textContaining('tidak kembali'), findsOneWidget);
    await shot(tester, '73_manajer_konfirmasi');
    await tester.tap(find.text('Hapus'));
    await run(tester, 600);

    expect(repository.removedWith!.packages, [
      'com.miui.analytics',
      'com.contoh.peluncur',
    ]);
    expect(repository.removedWith!.consented, ['com.contoh.peluncur']);
    expect(find.text('2 aplikasi dihapus'), findsOneWidget);
    expect(find.textContaining('bisa dikembalikan'), findsOneWidget);
    await tester.tap(find.text('Tutup'));
    await run(tester, 400);

    await tester.tap(find.text('Sudah dihapus (3)'));
    await run(tester, 400);
    await _pick(tester, 'Musik');
    await shot(tester, '74_manajer_dihapus');
    await tester.tap(find.text('Pulihkan'));
    await run(tester, 600);
    expect(repository.restoredWith, ['com.contoh.musik']);
    expect(find.text('1 aplikasi dipulihkan'), findsOneWidget);
  });

  testWidgets('aplikasi sendiri tidak dijanjikan bisa dipulihkan', (
    tester,
  ) async {
    final repository = FakeRepository(reviewed: true);
    await _openManager(tester, repository);
    await _pick(tester, 'Game');
    await tester.tap(find.text('Tinjau penghapusan'));
    await run(tester, 400);
    expect(find.textContaining('Tidak bisa dipulihkan'), findsOneWidget);
    await tester.tap(find.text('Hapus'));
    await run(tester, 600);
    expect(find.text('1 aplikasi dihapus'), findsOneWidget);
    expect(find.textContaining('bisa dikembalikan'), findsNothing);
  });

  testWidgets('membatalkan satu dialog tidak menghapus apa pun', (
    tester,
  ) async {
    final repository = FakeRepository(reviewed: true);
    await _openManager(tester, repository);
    await _pick(tester, 'Analytics');
    await _pick(tester, 'Peluncur');
    await tester.tap(find.text('Tinjau penghapusan'));
    await run(tester, 400);
    await tester.tap(find.text('Batal'));
    await run(tester, 400);
    expect(repository.removedWith, isNull);
    expect(find.text('2 aplikasi dipilih'), findsOneWidget);
  });

  testWidgets('Hanya cache mengunci penghapusan, pemulihan tetap boleh', (
    tester,
  ) async {
    final repository = FakeRepository(
      reviewed: true,
      mode: CleanMode.cacheOnly,
    );
    await _openManager(tester, repository);
    expect(find.textContaining('Mode Hanya cache'), findsOneWidget);
    await _pick(tester, 'Analytics');
    await tester.tap(find.text('Tinjau penghapusan'));
    await run(tester, 400);
    expect(find.byType(AlertDialog), findsNothing);

    await tester.tap(find.text('Sudah dihapus (1)'));
    await run(tester, 400);
    await _pick(tester, 'Musik');
    await tester.tap(find.text('Pulihkan'));
    await run(tester, 400);
    expect(repository.restoredWith, ['com.contoh.musik']);
  });

  testWidgets('yang terkunci tidak punya kotak centang dan ada alasannya', (
    tester,
  ) async {
    await _openManager(tester, FakeRepository(reviewed: true));
    await tester.enterText(find.byType(TextField), 'systemui');
    await run(tester, 300);
    expect(find.text('1 aplikasi'), findsOneWidget);
    expect(find.byType(Checkbox), findsNothing);
    await tester.tap(find.text('UI Sistem'));
    await run(tester, 600);
    expect(
      find.text('Tidak bisa dihapus: Bagian inti Android.'),
      findsOneWidget,
    );
    await shot(tester, '75_manajer_rincian');
  });

  testWidgets('bilah pilihan tidak menutupi hasil saat keyboard terbuka', (
    tester,
  ) async {
    await _openManager(tester, FakeRepository(reviewed: true));
    await _pick(tester, 'Analytics');
    expect(find.text('Tinjau penghapusan'), findsOneWidget);
    tester.view.viewInsets = const FakeViewPadding(bottom: 900);
    addTearDown(tester.view.resetViewInsets);
    await run(tester, 200);
    expect(find.text('Tinjau penghapusan'), findsNothing);
    tester.view.resetViewInsets();
    await run(tester, 200);
    expect(find.text('1 aplikasi dipilih'), findsOneWidget);
  });

  testWidgets('daftar rusak dan jalur putus diberitahukan', (tester) async {
    final repository = FakeRepository(reviewed: true)
      ..listSize = 0
      ..stopAfterFirst = 'Sambungan ADB terputus';
    await _openManager(tester, repository);
    expect(find.textContaining('tidak terbaca'), findsOneWidget);
    await _pick(tester, 'Analytics');
    await _pick(tester, 'Browser');
    await tester.tap(find.text('Tinjau penghapusan'));
    await run(tester, 400);
    await tester.tap(find.text('Hapus'));
    await run(tester, 600);
    expect(find.text('Terhenti di tengah'), findsOneWidget);
    expect(find.textContaining('1 aplikasi sudah dihapus'), findsOneWidget);
  });

  testWidgets('daftar gagal: pesan jelas, tanpa angka nol, bisa dicoba lagi', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    final repository = FakeRepository(reviewed: true)
      ..managedError = const CleanerException(
        'Daftar aplikasi tidak bisa dibaca dari Android',
        'java.lang.NullPointerException: UUID.toString()',
      );
    await _openManager(tester, repository);
    expect(find.textContaining('tidak bisa dibaca'), findsOneWidget);
    expect(find.textContaining('NullPointer'), findsNothing);
    expect(find.textContaining('Tidak ada aplikasi'), findsNothing);
    expect(find.text('Sudah dihapus'), findsOneWidget);
    await shot(tester, '78_manajer_gagal');
    await tester.tap(find.text('Salin detail'));
    await run(tester, 200);
    expect(copied, contains('NullPointerException'));
    repository.managedError = null;
    await tester.tap(find.text('Coba lagi'));
    await run(tester, 400);
    expect(find.text('7 aplikasi'), findsOneWidget);
  });

  testWidgets('ukuran yang tidak terbaca disebutkan, bukan nol', (
    tester,
  ) async {
    final repository = FakeRepository(reviewed: true)
      ..managed = [
        managedApp('Aneh', 'com.contoh.aneh', AppRisk.safe, sizeUnread: true),
      ];
    await _openManager(tester, repository);
    expect(find.text('Ukuran tidak terbaca'), findsOneWidget);
    expect(find.text('0 KB'), findsNothing);
  });

  testWidgets('salin daftar dan halaman bantuan', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await _openManager(tester, FakeRepository(reviewed: true));
    await tester.tap(find.text('Sudah dihapus (1)'));
    await run(tester, 400);
    await tester.tap(find.text('Salin daftar'));
    await run(tester, 200);
    expect(copied, contains('com.contoh.musik'));
    await tester.tap(find.byTooltip('Bila HP bermasalah'));
    await run(tester, 600);
    expect(find.textContaining('install-existing'), findsOneWidget);
    await shot(tester, '76_manajer_bantuan');
  });

  testWidgets('Riwayat menyebut aplikasi dan menawarkan Pulihkan', (
    tester,
  ) async {
    final repository = FakeRepository(reviewed: true)
      ..entries = [
        HistoryEntry(
          summary: sampleSummary(
            id: 9,
            source: HistorySource.appsRemoved,
            cache: false,
            deleted: 1,
          ),
          apps: [
            HistoryApp(
              packageName: 'com.contoh.musik',
              label: 'Musik',
              beforeBytes: 0,
            ),
          ],
          files: [
            HistoryFile(
              path: 'com.contoh.musik',
              bytes: 0,
              outcome: FileOutcome.deleted,
            ),
          ],
          omittedFiles: 0,
        ),
      ];
    await openApp(tester, repository);
    await tester.tap(find.text('Riwayat'));
    await run(tester, 600);
    expect(find.textContaining('1 aplikasi dihapus'), findsOneWidget);
    expect(find.textContaining('file dihapus'), findsNothing);
    await tester.tap(find.text('Aplikasi dihapus'));
    await run(tester, 600);
    await tester.tap(find.text('Pulihkan 1 aplikasi'));
    await run(tester, 600);
    expect(repository.restoredWith, ['com.contoh.musik']);
    expect(find.text('1 aplikasi dipulihkan'), findsOneWidget);
  });

  testWidgets('layar kecil dengan teks besar tidak terpotong', (tester) async {
    await openApp(tester, FakeRepository(reviewed: true));
    tester.view.physicalSize = const Size(720, 1280);
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await run(tester, 300);
    await tester.tap(find.byTooltip('Menu'));
    await run(tester, 400);
    await tester.tap(find.text('Manajer aplikasi'));
    await run(tester, 800);
    await shot(tester, '77_manajer_kecil');
    expect(tester.takeException(), isNull);
  });
}
