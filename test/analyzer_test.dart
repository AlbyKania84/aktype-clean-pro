import 'dart:async';

import 'package:aktype_clean_pro/data/cleaner_repository.dart';
import 'package:aktype_clean_pro/ui/analyzer/category_style.dart';
import 'package:aktype_clean_pro/ui/analyzer/folder_browser.dart';
import 'package:aktype_clean_pro/ui/analyzer/storage_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_repository.dart';
import 'screen_helpers.dart';

List<String> _names(FolderBrowser browser) => [
  for (final item in browser.items!) item.name,
];

void main() {
  setUpAll(loadFonts);

  test('jumlah semua bagian bar sama dengan kapasitas', () {
    final overview = sampleOverview();
    final sum = storageSegments(overview).fold(0, (sum, s) => sum + s.bytes);
    expect(sum, overview.totalBytes);
    expect(
      storageSegments(overview).map((s) => s.color).toSet(),
      hasLength(StorageCategory.values.length + 2),
    );
  });

  test('urutan, jejak lokasi, dan naik satu folder', () async {
    final browser = FolderBrowser(volume: internalVolume(), FakeRepository());
    await browser.open('$root/Proyek');
    expect(_names(browser).first, 'Lama');
    browser.setOrder(ItemOrder.date);
    expect(_names(browser), ['arsip.zip', 'rekaman.mp4', 'Lama']);
    await browser.open('$root/Proyek/Lama');
    expect(browser.trail.map((c) => c.name), ['Penyimpanan', 'Proyek', 'Lama']);
    expect(browser.trail.last.path, '$root/Proyek/Lama');
    await browser.up();
    expect(browser.path, '$root/Proyek');
    expect(browser.atStart, isFalse);
    await browser.up();
    expect(browser.atStart, isTrue);
  });

  test('pilihan: tidak otomatis, tidak ganda, folder inti ditolak', () async {
    final repository = FakeRepository();
    final browser = FolderBrowser(volume: internalVolume(), repository);
    await browser.open(root);
    expect(browser.selected, isEmpty);
    browser.toggle(browser.items!.firstWhere((i) => i.name == 'DCIM'));
    expect(browser.selected, isEmpty);

    final project = browser.items!.firstWhere((i) => i.name == 'Proyek');
    await browser.open(project.path);
    final clip = browser.items!.firstWhere((i) => i.name == 'rekaman.mp4');
    browser.toggle(clip);
    expect(browser.selectedBytes, gb);
    browser.toggle(project);
    expect(browser.selectedBytes, 5 * gb, reason: 'isi folder tidak ganda');
    expect(browser.selectedFiles, 3);
    expect(browser.isSelected(clip), isTrue);
    browser.toggle(clip);
    expect(browser.selected.keys, [project.path]);
    await browser.plan();
    expect(repository.planned!.paths, [project.path]);
  });

  test('pilih semua hanya yang tampil dan boleh dipilih', () async {
    final browser = FolderBrowser(volume: internalVolume(), FakeRepository());
    await browser.open(root);
    expect(browser.choices.any((i) => i.name == 'DCIM'), isFalse);
    browser.toggleAll();
    expect(browser.allSelected, isTrue);
    expect(browser.selected.keys, browser.choices.map((i) => i.path));
    browser.toggleAll();
    expect(browser.selected, isEmpty);

    await browser.open('$root/Proyek');
    final elsewhere = browser.items!.first;
    browser.toggle(elsewhere);
    await browser.up();
    browser.toggleAll();
    expect(browser.isSelected(elsewhere), isTrue);
    expect(browser.selected.containsKey(elsewhere.path), isFalse);
    await browser.open('$root/Proyek');
    // Sudah ikut lewat foldernya, jadi tidak ada yang bisa dipilih lagi.
    expect(browser.choices, isEmpty);
    expect(browser.allSelected, isFalse);
  });

  test('folder yang hilang setelah menghapus kembali ke induknya', () async {
    final repository = FakeRepository();
    final browser = FolderBrowser(volume: internalVolume(), repository);
    await browser.open('$root/Proyek/Lama');
    repository.folders.remove('$root/Proyek/Lama');
    await browser.reload();
    expect(browser.path, '$root/Proyek');
    expect(browser.error, isNull);
  });

  test('lokasi dan jumlah mudah dibaca', () {
    expect(shortPath(root), 'Penyimpanan');
    expect(shortPath('$root/DCIM/Camera'), 'DCIM/Camera');
    expect(countFiles(12345), '12.345 file');
  });

  testWidgets('analisis, telusuri, tinjau, hapus, laporan jujur', (
    tester,
  ) async {
    final hold = Completer<void>();
    final repository = FakeRepository(reviewed: true)..holdAnalysis = hold;
    await openApp(tester, repository);
    await shot(tester, '1_beranda');
    await openFeature(tester, 'Analisis penyimpanan');
    repository.analyzeEvents.add(
      AnalyzeProgress(phase: AnalyzePhase.files, done: 12250, total: 0),
    );
    await run(tester, 100);
    expect(find.text('12.250 file ditemukan'), findsOneWidget);
    hold.complete();
    await run(tester, 600);
    expect(find.text('117 GB terpakai'), findsOneWidget);
    await shot(tester, '20_analisis');

    await tester.tap(find.text('Aplikasi'));
    await run(tester, 600);
    await tester.tap(find.text('TikTok'));
    await run(tester, 400);
    expect(find.text('Cek di Pengaturan Android'), findsOneWidget);
    await shot(tester, '21_aplikasi');
    await tester.pageBack();
    await run(tester, 600);

    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await run(tester, 600);
    await tester.tap(find.text('Semua folder'));
    await run(tester, 600);
    expect(find.byType(Checkbox), findsNWidgets(2), reason: 'DCIM terlindungi');
    await tester.tap(find.text('Proyek'));
    await run(tester, 400);
    expect(find.text('Penyimpanan'), findsOneWidget);
    await tester.tap(find.byType(Checkbox).at(1));
    await tester.tap(find.byType(Checkbox).at(2));
    await run(tester, 300);
    expect(find.textContaining('2 file dipilih, 2,00 GB'), findsOneWidget);
    await shot(tester, '22_telusur');

    await tester.tap(find.text('Tinjau penghapusan'));
    await run(tester, 400);
    expect(repository.ran, isNull);
    expect(find.textContaining('tidak bisa dikembalikan'), findsOneWidget);
    expect(find.textContaining('sekitar 30 hari'), findsOneWidget);
    await shot(tester, '23_konfirmasi');
    await tester.tap(find.text('Batal'));
    await run(tester, 400);
    expect(repository.ran, isNull);

    await tester.tap(find.text('Tinjau penghapusan'));
    await run(tester, 400);
    await tester.tap(find.text('Hapus permanen'));
    await run(tester, 1500);
    expect(repository.ran, 7);
    expect(repository.analyses, 2, reason: 'diukur ulang');
    expect(find.text('Selesai sebagian'), findsOneWidget);
    expect(find.textContaining('1 file gagal'), findsOneWidget);
    expect(find.textContaining('11.200 MB menjadi 12.200 MB'), findsOneWidget);
    await shot(tester, '24_laporan');
    await tester.tap(find.text('Tutup'));
    await run(tester, 800);
    expect(find.textContaining('dipilih'), findsNothing);

    // Tombol kembali naik satu folder, lalu ke peta, lalu ke Beranda.
    await tester.pageBack();
    await run(tester, 400);
    expect(find.text('DCIM'), findsOneWidget);
    await tester.pageBack();
    await run(tester, 600);
    expect(find.byTooltip('Analisis ulang'), findsOneWidget);
    final scans = repository.scans;
    await tester.pageBack();
    await run(tester, 1000);
    expect(repository.scans, scans + 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('membatalkan analisis kembali ke Beranda', (tester) async {
    final repository = FakeRepository(reviewed: true)
      ..holdAnalysis = Completer<void>();
    await openApp(tester, repository);
    await openFeature(tester, 'Analisis penyimpanan');
    await tester.tap(find.text('Batalkan'));
    await run(tester, 800);
    expect(repository.cancels, greaterThan(0));
    expect(find.text('Cache aplikasi'), findsOneWidget);
  });

  testWidgets('peta tidak meluap di layar kecil dengan teks besar', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final repository = FakeRepository(reviewed: true);
    await openApp(tester, repository);
    tester.view.physicalSize = const Size(720, 1280);
    tester.view.devicePixelRatio = 2;
    await run(tester, 300);
    await openFeature(tester, 'Analisis penyimpanan');
    await tester.drag(find.byType(ListView), const Offset(0, -3000));
    await run(tester, 600);
    await tester.drag(find.byType(ListView), const Offset(0, -3000));
    await run(tester, 600);
    await tester.tap(find.text('Semua folder'));
    await run(tester, 600);
    expect(tester.takeException(), isNull);
  });
}
