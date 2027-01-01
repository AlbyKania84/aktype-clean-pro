import 'dart:async';

import 'package:aktype_clean_pro/data/cleaner_repository.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_repository.dart';
import 'screen_helpers.dart';

const _features = [
  'File sisa',
  'Manajer aplikasi',
  'File duplikat',
  'Analisis penyimpanan',
  'Izin aplikasi',
  'Aplikasi berjalan',
  'Info HP',
  'Info baterai',
  'Mode Gaming',
  'Terminal ADB',
  'Riwayat',
  'Mode pembersihan',
  'Hasil terakhir',
];

JunkFile _junk(
  String path,
  JunkKind kind, {
  int bytes = 0,
  String? title,
  String? note,
  int? inner,
}) => JunkFile(
  path: '$root/$path',
  name: path.split('/').last,
  bytes: bytes,
  kind: kind,
  modifiedMs: 1,
  title: title,
  note: note,
  innerCount: inner,
);

ScanResult _leftovers() => sampleScan(withFiles: false)
  ..files = [
    _junk(
      'Download/game.apk',
      JunkKind.apk,
      bytes: 210000000,
      title: 'Game Uji 2.1',
      note: 'Sudah terpasang',
    ),
    _junk(
      'Android/data/com.game.lama',
      JunkKind.orphan,
      bytes: 640000000,
      inner: 0,
    ),
    _junk(
      'Android/media/com.kamera.lama',
      JunkKind.orphanMedia,
      bytes: 90000000,
      inner: 12,
    ),
    _junk('Lama', JunkKind.emptyFolder, inner: 4),
    _junk('Pictures/Album', JunkKind.emptyFolder, inner: 1),
  ];

void main() {
  setUpAll(loadFonts);

  testWidgets('grid memuat semua fitur sekali, menu hanya sisanya', (
    tester,
  ) async {
    await openApp(tester, FakeRepository(reviewed: true));
    for (final name in _features) {
      expect(find.text(name), findsOneWidget, reason: name);
    }
    await shot(tester, '80_beranda');
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    expect(
      tester.getBottomLeft(find.text('Cache aplikasi')).dy,
      lessThan(screen.height),
    );
    expect(
      tester.getBottomLeft(find.text('Semua fitur')).dy,
      lessThan(screen.height),
      reason: 'grid mengintip supaya terlihat bisa digulir',
    );
    await tester.tap(find.byTooltip('Menu'));
    await run(tester, 400);
    final items = find.byWidgetPredicate((w) => w is PopupMenuItem);
    expect(items, findsNWidgets(5));
    for (final name in [
      'Izin',
      'Tampilan',
      'Yang dihapus dan tidak disentuh',
      'Dukung pengembang',
      'Tentang aplikasi',
    ]) {
      expect(find.descendant(of: items, matching: find.text(name)), findsOne);
    }
  });

  testWidgets('judul Beranda ikut tergulir, tombol menu tetap di tempat', (
    tester,
  ) async {
    await openApp(tester, FakeRepository(reviewed: true));
    final menu = tester.getRect(find.byTooltip('Menu'));
    expect(menu.size, const Size(48, 48));
    final title = tester.getTopLeft(find.text('Aktype Clean Pro')).dy;
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -300),
    );
    await run(tester, 600);
    await shot(tester, '136_beranda_tergulir');
    expect(tester.getRect(find.byTooltip('Menu')), menu);
    expect(
      tester.getTopLeft(find.text('Aktype Clean Pro')).dy,
      lessThan(title - 200),
    );
  });

  testWidgets('gembok hanya di mode Hanya cache dan fiturnya tetap terbuka', (
    tester,
  ) async {
    final repository = FakeRepository(
      reviewed: true,
      mode: CleanMode.cacheOnly,
    );
    await openApp(tester, repository);
    final locks = find.byTooltip('Menghapus perlu mode Lengkap');
    expect(locks, findsNWidgets(4));
    await openFeature(tester, 'File sisa');
    expect(find.text('Sisa aplikasi yang dicopot'), findsOneWidget);
    final checks = tester.widgetList<Checkbox>(find.byType(Checkbox));
    expect(checks.every((check) => check.onChanged == null), isTrue);
    await tester.pageBack();
    await run(tester, 600);
    await openFeature(tester, 'Mode pembersihan');
    await tester.tap(find.text('Lengkap'));
    await run(tester, 300);
    await tester.tap(find.byType(Checkbox));
    await run(tester, 300);
    await tester.tap(find.text('Aktifkan mode Lengkap'));
    await run(tester, 800);
    expect(locks, findsNothing);
  });

  testWidgets('File sisa: sisa yang belum terbaca dipindai setelah diketuk', (
    tester,
  ) async {
    final repository = FakeRepository(
      scan: _leftovers()..orphansMeasured = false,
    );
    await openApp(tester, repository);
    expect(repository.lastScanByUser, isFalse);
    repository.nextScan = _leftovers();
    final before = repository.scans;
    await openFeature(tester, 'File sisa');
    await run(tester, 800);
    expect(repository.scans, before + 1);
    expect(repository.lastScanByUser, isTrue);
    expect(find.text('Sisa aplikasi yang dicopot'), findsOneWidget);
    expect(find.textContaining('Belum terukur'), findsNothing);
  });

  testWidgets('File sisa: pilih semua dan batal pilih semua', (tester) async {
    final repository = FakeRepository(reviewed: true);
    await openApp(tester, repository);
    await openFeature(tester, 'File sisa');
    await tester.tap(find.text('Pilih semua'));
    await run(tester, 300);
    expect(
      find.textContaining(RegExp(r'^Hapus \d+ yang dipilih$')),
      findsOneWidget,
    );
    await tester.tap(find.text('Batal pilih semua'));
    await run(tester, 300);
    expect(find.text('Hapus'), findsOneWidget);
  });

  testWidgets('File sisa: jalur yang gagal disebut, bukan izinnya', (
    tester,
  ) async {
    final repository = FakeRepository(
      scan: _leftovers()..orphansMeasured = false,
    );
    await openApp(tester, repository);
    await openFeature(tester, 'File sisa');
    await run(tester, 800);
    expect(
      find.text('Belum terukur, jalur pembersih belum tersambung'),
      findsWidgets,
    );
  });

  testWidgets('File sisa: tidak ada yang tercentang, cache tidak ikut', (
    tester,
  ) async {
    final repository = FakeRepository(scan: _leftovers());
    await openApp(tester, repository);
    await openFeature(tester, 'File sisa');
    await shot(tester, '82_file_sisa');
    expect(find.text('Cache aplikasi'), findsNothing);
    final checks = tester.widgetList<Checkbox>(find.byType(Checkbox));
    expect(checks.every((check) => check.value == false), isTrue);
    expect(find.text('5 folder'), findsOneWidget);
    expect(find.textContaining('Hanya APK di folder Download'), findsOneWidget);
    expect(find.textContaining('hampir tidak menambah ruang'), findsOneWidget);
    expect(find.textContaining('foto atau video pribadi'), findsOneWidget);

    await tester.tap(find.text('Sisa pemasangan (APK)'));
    await run(tester, 300);
    await tester.tap(find.text('Download'));
    await run(tester, 300);
    expect(find.textContaining('Game Uji 2.1'), findsOneWidget);
    expect(find.textContaining('Sudah terpasang'), findsOneWidget);
    await tester.tap(find.text('Sisa pemasangan (APK)'));
    await run(tester, 300);

    await tester.tap(find.text('Sisa di Android/media'));
    await run(tester, 300);
    expect(find.text('12 foto, video, atau audio'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, -1000));
    await run(tester, 600);
    await tester.tap(find.text('Folder kosong'));
    await run(tester, 300);
    await tester.drag(find.byType(ListView), const Offset(0, -1000));
    await run(tester, 600);
    expect(find.text('Pictures/Album'), findsOneWidget);
    expect(find.text('4 folder bersarang'), findsOneWidget);
    await shot(tester, '83_file_sisa_terbuka');

    // Mencentang kelompok folder kosong tidak ikut mencentang yang lain.
    final row = find.ancestor(
      of: find.text('Folder kosong'),
      matching: find.byType(Row),
    );
    await tester.tap(
      find.descendant(of: row.last, matching: find.byType(Checkbox)).first,
    );
    await run(tester, 300);
    await tester.tap(find.text('Hapus 2 yang dipilih'));
    await run(tester, 5500);
    expect(repository.lastRequest!.clearCache, isFalse);
    expect(repository.lastRequest!.paths.toSet(), {
      '$root/Lama',
      '$root/Pictures/Album',
    });
    expect(repository.reviewed, isFalse, reason: 'daftar cache belum ditinjau');
    await tester.tap(find.text('Selesai'));
    await run(tester, 1500);
    await holdCore(tester);
    await run(tester, 600);
    expect(
      tester
          .widget<CheckboxListTile>(find.byType(CheckboxListTile).first)
          .value,
      isTrue,
      reason: 'pilihan cache kembali seperti semula',
    );
  });

  testWidgets('media pribadi yang dipilih disebut sebelum menghapus', (
    tester,
  ) async {
    await openApp(tester, FakeRepository(scan: _leftovers()));
    await openFeature(tester, 'File sisa');
    final row = find.ancestor(
      of: find.text('Sisa di Android/media'),
      matching: find.byType(Row),
    );
    await tester.tap(
      find.descendant(of: row.last, matching: find.byType(Checkbox)).first,
    );
    await run(tester, 300);
    expect(
      find.textContaining('Termasuk 12 foto, video, atau audio'),
      findsOneWidget,
    );
  });

  testWidgets('cincin berhenti digambar saat tergulir keluar layar', (
    tester,
  ) async {
    await openApp(tester, FakeRepository(reviewed: true));
    tester.view.physicalSize = const Size(720, 1280);
    tester.view.devicePixelRatio = 2;
    await run(tester, 1500);
    expect(SchedulerBinding.instance.hasScheduledFrame, isTrue);
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -2000),
    );
    await run(tester, 3000);
    expect(SchedulerBinding.instance.hasScheduledFrame, isFalse);
    await toTop(tester);
    await run(tester, 200);
    expect(SchedulerBinding.instance.hasScheduledFrame, isTrue);
  });

  testWidgets('mulai bekerja setelah digulir kembali ke atas', (tester) async {
    final repository = FakeRepository(reviewed: true);
    await openApp(tester, repository);
    final top = tester.getTopLeft(find.text('Cache aplikasi')).dy;
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -80),
    );
    await run(tester, 400);
    expect(tester.getTopLeft(find.text('Cache aplikasi')).dy, lessThan(top));
    final hold = repository.holdClean = Completer<void>();
    await holdCore(tester);
    await run(tester, 1500);
    await tester.drag(find.byType(Scaffold), const Offset(0, -300));
    await run(tester, 300);
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    expect(
      tester.getCenter(find.text('–')).dy,
      inInclusiveRange(56, screen.height / 2),
    );
    hold.complete();
    await run(tester, 5000);
    expect(find.text('Selesai'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (size, scale, name) in const [
    (Size(720, 1280), 1.0, '84_kecil'),
    (Size(720, 1280), 1.3, '85_kecil_13'),
    (Size(720, 1280), 1.8, '86_kecil_18'),
    (Size(1600, 2400), 1.0, '87_lebar'),
  ]) {
    testWidgets('grid utuh di $size teks ${scale}x', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await openApp(tester, FakeRepository(reviewed: true));
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 2;
      await run(tester, 1500);
      await shot(tester, name);
      final height = size.height / 2;
      if (scale <= 1.3) {
        expect(
          tester.getBottomLeft(find.text('Cache aplikasi')).dy,
          lessThan(height),
        );
        expect(
          tester.getTopLeft(find.text('Semua fitur')).dy,
          lessThan(height),
        );
      }
      await tester.drag(
        find.byType(SingleChildScrollView).first,
        const Offset(0, -3000),
      );
      await run(tester, 600);
      await shot(tester, '${name}_grid');
      final columns = {
        for (final feature in _features)
          tester.getTopLeft(find.text(feature)).dx.round(),
      };
      expect(columns, hasLength(size.width > 1000 ? 3 : (scale > 1 ? 1 : 2)));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('lisensi GPL-3.0 dan tautan kode sumber', (tester) async {
    final repository = FakeRepository(reviewed: true);
    await openApp(tester, repository);
    await tester.tap(find.byTooltip('Menu'));
    await run(tester, 400);
    await tester.tap(find.text('Tentang aplikasi'));
    await run(tester, 600);
    await tester.drag(find.byType(ListView), const Offset(0, -4000));
    await run(tester, 600);
    expect(find.textContaining('GNU General Public License'), findsOneWidget);
    await tester.tap(find.text('Buka kode sumber'));
    await run(tester, 200);
    expect(repository.opened, [
      'https://github.com/AlbyKania84/aktype-clean-pro',
    ]);
    final text = await tester.runAsync(() => rootBundle.loadString('LICENSE'));
    expect(text, contains('Version 3, 29 June 2007'));
  });
}
