import 'dart:async';

import 'package:aktype_clean_pro/data/cleaner_repository.dart';
import 'package:aktype_clean_pro/ui/analyzer/category_style.dart';
import 'package:aktype_clean_pro/ui/analyzer/volume_picker.dart';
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

Future<void> _bottom(WidgetTester tester) async {
  for (var i = 0; i < 2; i++) {
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await run(tester, 600);
  }
}

FakeRepository _withCard({bool readOnly = false}) {
  final repository = FakeRepository(reviewed: true)
    ..mounted = [internalVolume(), cardVolume(readOnly: readOnly)];
  repository.folders[cardRoot] = [
    StorageItem(
      path: '$cardRoot/film.mp4',
      name: 'film.mp4',
      isFolder: false,
      bytes: 12 * gb,
      fileCount: 1,
      modifiedMs: 1,
      selectable: !readOnly,
      readable: true,
    ),
  ];
  return repository;
}

Future<void> _pull(WidgetTester tester, FakeRepository repository) async {
  repository.mounted = [internalVolume()];
  // Android mengabari tiap tahap: ejecting, unmounted, lalu bad_removal.
  for (var i = 0; i < 3; i++) {
    repository.volumeEvents.add(true);
  }
  await run(tester, 1200);
}

void main() {
  setUpAll(loadFonts);

  test('lokasi menyebut volumenya', () {
    expect(shortPath('$cardRoot/DCIM/a.jpg'), 'DCIM/a.jpg');
    expect(
      placedPath('$cardRoot/DCIM/a.jpg', 'Kartu SD'),
      'Kartu SD: DCIM/a.jpg',
    );
    expect(placedPath('$root/DCIM/a.jpg', null), 'DCIM/a.jpg');
    expect(
      volumeOf([internalVolume(), cardVolume()], '$cardRoot/x')!.label,
      'Kartu SD',
    );
    expect(volumeOf([cardVolume()], '${cardRoot}X/x'), isNull);
  });

  testWidgets('tanpa kartu SD tidak ada pilihan', (tester) async {
    final repository = FakeRepository(reviewed: true);
    await openApp(tester, repository);
    await _menu(tester, 'Analisis penyimpanan');
    expect(find.byType(VolumePicker), findsNothing);
    expect(find.text('Aplikasi'), findsOneWidget);
  });

  testWidgets('kartu SD punya angka sendiri tanpa Aplikasi dan Sistem', (
    tester,
  ) async {
    final repository = _withCard();
    await openApp(tester, repository);
    await _menu(tester, 'Analisis penyimpanan');
    await shot(tester, '60_volume_internal');
    await tester.tap(find.text('Kartu SD'));
    await run(tester, 800);
    expect(repository.analyzedRoots, [root, cardRoot]);
    expect(find.text('24,0 GB terpakai'), findsOneWidget);
    expect(find.text('40,0 GB kosong dari 64,0 GB'), findsOneWidget);
    await shot(tester, '61_volume_kartu');
    expect(find.text('Aplikasi'), findsNothing);
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await run(tester, 600);
    expect(find.text('Tidak terinci'), findsOneWidget);
    expect(find.text('Sistem dan lainnya'), findsNothing);
    // Kembali ke memori internal tidak memindai ulang.
    await tester.drag(find.byType(ListView), const Offset(0, 2000));
    await run(tester, 600);
    await tester.tap(find.text('Memori internal'));
    await run(tester, 600);
    expect(repository.analyses, 2);
  });

  testWidgets('kartu dilepas saat menelusuri kembali ke memori internal', (
    tester,
  ) async {
    final repository = _withCard();
    await openApp(tester, repository);
    await _menu(tester, 'Analisis penyimpanan');
    await tester.tap(find.text('Kartu SD'));
    await run(tester, 800);
    await _bottom(tester);
    await tester.tap(find.text('Semua folder'));
    await run(tester, 800);
    await tester.tap(find.text('film.mp4'));
    await run(tester, 400);
    expect(find.text('Tinjau penghapusan'), findsOneWidget);
    await _pull(tester, repository);
    expect(find.text('Kartu SD dilepas.'), findsOneWidget);
    expect(find.text('film.mp4'), findsNothing);
    expect(find.byType(VolumePicker), findsNothing);
    expect(find.text('Analisis penyimpanan'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('kartu dilepas saat memindai: pesan jelas, tanpa angka', (
    tester,
  ) async {
    final repository = _withCard();
    await openApp(tester, repository);
    await _menu(tester, 'Analisis penyimpanan');
    final hold = Completer<void>();
    repository.holdAnalysis = hold;
    await tester.tap(find.text('Kartu SD'));
    await run(tester, 400);
    expect(find.text('Batalkan'), findsOneWidget);
    await _pull(tester, repository);
    hold.complete();
    await run(tester, 800);
    expect(
      find.textContaining('Kartu SD dilepas saat dipindai'),
      findsOneWidget,
    );
    expect(find.text('24,0 GB terpakai'), findsNothing);
    await tester.tap(find.text('Coba lagi'));
    await run(tester, 800);
    expect(repository.analyzedRoots.last, root);
  });

  testWidgets('kartu hanya-baca tidak bisa dipilih untuk dihapus', (
    tester,
  ) async {
    final repository = _withCard(readOnly: true);
    await openApp(tester, repository);
    await _menu(tester, 'Analisis penyimpanan');
    await tester.tap(find.text('Kartu SD'));
    await run(tester, 800);
    await _bottom(tester);
    await tester.tap(find.text('Semua folder'));
    await run(tester, 800);
    expect(find.textContaining('hanya bisa dibaca'), findsOneWidget);
    expect(find.byType(Checkbox), findsNothing);
    await tester.tap(find.text('film.mp4'));
    await run(tester, 400);
    expect(find.text('Tinjau penghapusan'), findsNothing);
  });

  testWidgets('duplikat lintas volume: label, catatan cadangan, dilepas', (
    tester,
  ) async {
    final repository = _withCard();
    final path = '$cardRoot/DCIM/Camera/VID_20260301_083000.mp4';
    final found = repository.duplicates;
    found.volumes = repository.mounted;
    found.groups.first.copies[1] = DuplicateCopy(
      path: path,
      modifiedMs: found.groups.first.copies.first.modifiedMs,
      kind: StorageCategory.videos,
      place: CopyPlace.normal,
      goesToTrash: true,
    );
    await openApp(tester, repository);
    await _menu(tester, 'File duplikat');
    expect(find.text('Kartu SD'), findsOneWidget);
    expect(find.text('Memori internal'), findsWidgets);
    expect(find.textContaining('mungkin cadangan'), findsOneWidget);
    await shot(tester, '62_duplikat_volume');
    repository.duplicates = DuplicateResult(
      groups: found.groups.skip(1).toList(),
      totalGroups: 1,
      savableBytes: 9000000,
      filesRead: 0,
      unreadable: 0,
      durationMs: 0,
      volumes: [internalVolume()],
    );
    await _pull(tester, repository);
    expect(find.text('Kartu SD dilepas.'), findsOneWidget);
    expect(find.textContaining('mungkin cadangan'), findsNothing);
  });

  testWidgets('menu berikon, tinggi sentuh cukup, teks besar utuh', (
    tester,
  ) async {
    await openApp(tester, FakeRepository(reviewed: true));
    await tester.tap(find.byTooltip('Menu'));
    await run(tester, 600);
    await shot(tester, '63_menu');
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    tester.view.physicalSize = const Size(720, 1280);
    tester.view.devicePixelRatio = 2;
    await run(tester, 600);
    final items = find.byWidgetPredicate((w) => w is PopupMenuItem);
    expect(items, findsNWidgets(7));
    final icons = <IconData?>{};
    for (final element in items.evaluate()) {
      expect(element.size!.height, greaterThanOrEqualTo(48));
      icons.add(
        tester
            .widget<Icon>(
              find.descendant(
                of: find.byWidget(element.widget),
                matching: find.byType(Icon),
              ),
            )
            .icon,
      );
    }
    expect(icons, hasLength(7), reason: 'tiap menu ikonnya berbeda');
    await shot(tester, '64_menu_besar');
    expect(tester.takeException(), isNull);
  });
}
