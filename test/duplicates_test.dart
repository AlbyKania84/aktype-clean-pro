import 'dart:async';

import 'package:aktype_clean_pro/data/cleaner_repository.dart';
import 'package:aktype_clean_pro/ui/analyzer/duplicate_selection.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_repository.dart';
import 'screen_helpers.dart';

Future<void> _menu(WidgetTester tester, String item) async {
  await tester.tap(find.byTooltip('Menu'));
  await run(tester, 400);
  await tester.tap(find.text(item));
  await run(tester, 800);
}

void main() {
  setUpAll(loadFonts);

  test('salinan terakhir tidak terpilih tanpa persetujuan', () {
    final selection = DuplicateSelection()..groups = sampleDuplicates().groups;
    final group = selection.groups.last;
    expect(selection.count, 0, reason: 'tidak ada yang tercentang otomatis');
    for (final copy in group.copies.take(3)) {
      expect(selection.toggle(group, copy), isTrue);
    }
    expect(selection.toggle(group, group.copies.last), isFalse);
    expect(selection.count, 3);
    expect(selection.bytes, 9000000);
    expect(selection.toggle(group, group.copies.first), isTrue);
    expect(selection.toggle(group, group.copies.last), isTrue);
  });

  test('pilih semua menyisakan satu salinan tiap kelompok', () {
    final selection = DuplicateSelection()..groups = sampleDuplicates().groups;
    bool any(DuplicateCopy _) => true;
    selection.takeAll(selection.groups.first);
    expect(selection.isEmptied(selection.groups.first), isTrue);
    selection.chooseSpare(any);
    expect(selection.emptied, isEmpty);
    expect(selection.allSpare(any), isTrue);
    for (final group in selection.groups) {
      final left = group.copies.where((c) => !selection.isChosen(c));
      expect(left, hasLength(1));
      expect(left.single, keepSuggestion(group)!.copy);
    }
    // Yang hanya bisa dibaca menjadi salinan yang disimpan.
    final locked = selection.groups.last.copies.last;
    selection.chooseSpare((copy) => copy != locked);
    expect(selection.isChosen(locked), isFalse);
    expect(
      selection.groups.last.copies.where(selection.isChosen),
      hasLength(3),
    );
  });

  test('membatalkan satu salinan mencabut persetujuan tanpa sisa', () {
    final selection = DuplicateSelection()..groups = sampleDuplicates().groups;
    final group = selection.groups.first;
    selection.takeAll(group);
    expect(selection.count, group.copies.length);
    expect(selection.emptied, [group.copies.first.path]);
    selection.toggle(group, group.copies.last);
    expect(selection.emptied, isEmpty);
    expect(selection.toggle(group, group.copies.last), isFalse);
  });

  testWidgets('semua salinan: disetujui per kelompok lalu sekali lagi', (
    tester,
  ) async {
    final repository = FakeRepository(reviewed: true);
    await openApp(tester, repository);
    await openFeature(tester, 'File duplikat');
    await tester.tap(find.text('Pilih semua'));
    await run(tester, 300);
    expect(find.text('Batal pilih semua'), findsOneWidget);
    expect(find.text('Tidak ada salinan yang tersisa'), findsNothing);
    await shot(tester, '56_duplikat_pilih_semua');
    await tester.ensureVisible(find.byType(Checkbox).first);
    await run(tester, 200);
    await tester.tap(find.byType(Checkbox).first);
    await run(tester, 400);
    expect(find.text('Pilih semua salinan?'), findsOneWidget);
    await tester.tap(find.text('Batal'));
    await run(tester, 400);
    expect(find.text('Tidak ada salinan yang tersisa'), findsNothing);
    await tester.ensureVisible(find.byType(Checkbox).first);
    await run(tester, 200);
    await tester.tap(find.byType(Checkbox).first);
    await run(tester, 400);
    await tester.tap(find.text('Pilih semuanya'));
    await run(tester, 400);
    expect(find.text('Tidak ada salinan yang tersisa'), findsOneWidget);
    await shot(tester, '57_duplikat_tanpa_sisa');
    await tester.tap(find.text('Tinjau penghapusan'));
    await run(tester, 400);
    expect(repository.plannedEmpty, [
      repository.duplicates.groups.first.copies.first.path,
    ]);
    await tester.tap(
      find.textContaining(RegExp(r'^(Hapus permanen|Pindahkan)$')),
    );
    await run(tester, 500);
    expect(repository.ran, isNull, reason: 'masih perlu persetujuan kedua');
    expect(find.text('Hapus tanpa menyisakan salinan?'), findsOneWidget);
    expect(find.textContaining('Semua salinan dari 2 file'), findsOneWidget);
    await shot(tester, '58_duplikat_persetujuan');
    await tester.tap(find.text('Batal'));
    await run(tester, 400);
    expect(repository.ran, isNull);
    await tester.tap(find.text('Tinjau penghapusan'));
    await run(tester, 400);
    await tester.tap(
      find.textContaining(RegExp(r'^(Hapus permanen|Pindahkan)$')),
    );
    await run(tester, 500);
    await tester.tap(find.text('Hapus semua salinan'));
    await run(tester, 800);
    expect(repository.ran, 9);
  });

  test('saran hanya bila alasannya jelas', () {
    final groups = sampleDuplicates().groups;
    expect(keepSuggestion(groups.first)!.reason, 'ada di folder kamera');
    expect(keepSuggestion(groups.last)!.reason, 'tanggalnya paling lama');
    final same = DuplicateGroup(
      bytes: 1,
      copies: [copyOf('a.jpg'), copyOf('b.jpg')],
    );
    expect(keepSuggestion(same), isNull);
  });

  testWidgets('sandingkan, pilih, konfirmasi, hapus', (tester) async {
    final hold = Completer<void>();
    final repository = FakeRepository(reviewed: true)..holdDuplicates = hold;
    await openApp(tester, repository);
    await openFeature(tester, 'File duplikat');
    repository.analyzeEvents.add(
      AnalyzeProgress(phase: AnalyzePhase.compare, done: 500000000, total: gb),
    );
    await run(tester, 100);
    expect(find.text('500 MB dari 1,00 GB'), findsOneWidget);
    await shot(tester, '50_duplikat_memindai');
    hold.complete();
    await run(tester, 600);
    expect(repository.searchedFresh, isTrue);
    expect(find.text('Bisa dihemat 93 MB'), findsOneWidget);
    expect(find.text('Disimpan'), findsWidgets);
    expect(find.text('Tinjau penghapusan'), findsNothing);
    expect(find.text('Bisa hilang dari chat WhatsApp'), findsOneWidget);
    // Dua salinan sejajar, bukan bertumpuk.
    final boxes = find.byType(Checkbox);
    expect(tester.getCenter(boxes.at(0)).dy, tester.getCenter(boxes.at(1)).dy);
    await shot(tester, '51_duplikat');

    await tester.tap(boxes.at(1));
    await run(tester, 200);
    await tester.tap(find.text('VID_20260301_083000.mp4'));
    await run(tester, 400);
    expect(find.text('Pilih semua salinan?'), findsOneWidget);
    await tester.tap(find.text('Batal'));
    await run(tester, 400);
    expect(find.text('1 file dipilih, 84 MB'), findsOneWidget);
    await run(tester, 5000);
    await shot(tester, '52_duplikat_dipilih');

    await tester.tap(find.text('Tinjau penghapusan'));
    await run(tester, 400);
    expect(repository.ran, isNull);
    expect(find.text('Pindahkan 1 file ke sampah?'), findsOneWidget);
    expect(find.textContaining('bisa hilang dari chat'), findsOneWidget);
    expect(find.textContaining('Disimpan: DCIM/Camera'), findsOneWidget);
    await shot(tester, '53_duplikat_konfirmasi');
    await tester.tap(find.text('Pindahkan'));
    await run(tester, 800);
    expect(repository.ran, 9);
    expect(find.textContaining('Ruangnya belum kosong'), findsOneWidget);
    await tester.tap(find.text('Tutup'));
    await run(tester, 400);
    expect(find.text('Bisa dihemat 9,0 MB'), findsWidgets);
    final scans = repository.scans;
    await tester.pageBack();
    await run(tester, 1000);
    expect(repository.scans, scans + 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Hanya cache: terlihat, tetapi tidak bisa dihapus', (
    tester,
  ) async {
    final repository = FakeRepository(
      reviewed: true,
      mode: CleanMode.cacheOnly,
    );
    await openApp(tester, repository);
    await openFeature(tester, 'File duplikat');
    expect(find.text('Ubah mode'), findsOneWidget);
    await tester.ensureVisible(find.byType(Checkbox).first);
    await run(tester, 200);
    await tester.tap(find.byType(Checkbox).first);
    await run(tester, 300);
    await tester.tap(find.text('Tinjau penghapusan'), warnIfMissed: false);
    await run(tester, 300);
    expect(repository.plannedCopies, isNull);
    await tester.tap(find.text('Ubah mode').last);
    await run(tester, 600);
    expect(find.text('Mode pembersihan'), findsOneWidget);
  });

  testWidgets('tanpa izin, dibatalkan, dan lewat Analisis', (tester) async {
    final repository = FakeRepository(reviewed: true)..allFiles = false;
    await openApp(tester, repository);
    await openFeature(tester, 'File duplikat');
    expect(find.text('Izin Akses semua file belum aktif.'), findsOneWidget);
    expect(repository.searchedFresh, isNull);
    await tester.pageBack();
    await run(tester, 800);

    repository.allFiles = true;
    await openFeature(tester, 'Analisis penyimpanan');
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await run(tester, 600);
    repository.holdDuplicates = Completer<void>();
    repository.holdAnalysis = repository.holdDuplicates;
    await tester.tap(find.text('File duplikat'));
    await run(tester, 600);
    expect(repository.searchedFresh, isFalse);
    await tester.tap(find.text('Batalkan'));
    await run(tester, 800);
    expect(find.text('Semua folder'), findsOneWidget);
    expect(repository.analyses, 1, reason: 'tidak ada yang dihapus');
  });

  testWidgets('duplikat dan dukungan muat di layar kecil, teks besar', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final repository = FakeRepository(reviewed: true);
    await openApp(tester, repository);
    tester.view.physicalSize = const Size(720, 1280);
    tester.view.devicePixelRatio = 2;
    await run(tester, 300);
    await openFeature(tester, 'File duplikat');
    await shot(tester, '54_duplikat_kecil');
    await tester.drag(find.byType(ListView), const Offset(0, -900));
    await run(tester, 600);
    expect(tester.takeException(), isNull);
    await tester.pageBack();
    await run(tester, 800);
    await _menu(tester, 'Dukung pengembang');
    await tester.drag(find.byType(ListView), const Offset(0, -900));
    await run(tester, 600);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tautan dukungan, dan salin bila tidak ada browser', (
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
    final repository = FakeRepository(reviewed: true);
    await openApp(tester, repository);
    await _menu(tester, 'Tentang aplikasi');
    await tester.drag(find.byType(ListView), const Offset(0, -3000));
    await run(tester, 600);
    await tester.tap(find.text('Dukung pengembang'));
    await run(tester, 800);
    expect(repository.opened, isEmpty);
    await shot(tester, '55_dukung');
    for (final label in ['Facebook', 'Instagram', 'GitHub']) {
      await tester.tap(find.text(label));
      await run(tester, 100);
    }
    expect(find.text('Salin tautan'), findsNothing);
    repository.browser = false;
    await tester.tap(find.text('Dukung lewat Saweria'));
    await run(tester, 600);
    await tester.tap(find.text('Salin tautan'));
    await run(tester, 100);
    expect(copied, 'https://saweria.co/Doniiskha');
    expect(repository.opened, [
      'https://www.facebook.com/share/1CtaFm7FfV/',
      'https://www.instagram.com/doniiskha',
      'https://github.com/AlbyKania84/aktype-clean-pro',
      'https://saweria.co/Doniiskha',
    ]);
  });
}
