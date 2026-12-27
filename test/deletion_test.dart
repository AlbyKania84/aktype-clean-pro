import 'dart:async';

import 'package:aktype_clean_pro/data/cleaner_repository.dart';
import 'package:aktype_clean_pro/ui/analyzer/deletion_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_repository.dart';
import 'screen_helpers.dart';

const _video = '$root/DCIM/Camera/liburan.mp4';
const _clip = '$root/Proyek/rekaman.mp4';
const _zip = '$root/Proyek/arsip.zip';

DeleteProgress _progress(
  int done,
  int bytes, {
  int failed = 0,
  List<FileResult> results = const [],
  int plan = 7,
}) => DeleteProgress(
  planId: plan,
  doneCount: done,
  doneBytes: bytes,
  failedCount: failed,
  results: results,
);

Future<FakeRepository> _delete(WidgetTester tester) async {
  final repository = FakeRepository(reviewed: true)
    ..holdDelete = Completer<void>();
  await openApp(tester, repository);
  await openFeature(tester, 'Analisis penyimpanan');
  await tester.drag(find.byType(ListView), const Offset(0, -2000));
  await run(tester, 600);
  await tester.tap(find.text('Semua folder'));
  await run(tester, 600);
  await tester.tap(find.byType(Checkbox).first);
  await run(tester, 200);
  await tester.tap(find.text('Tinjau penghapusan'));
  await run(tester, 400);
  await tester.tap(find.text('Hapus permanen'));
  await run(tester, 600);
  return repository;
}

void main() {
  setUpAll(loadFonts);

  late StreamController<DeleteProgress> events;
  DeletionModel model() {
    events = StreamController<DeleteProgress>(sync: true);
    final made = DeletionModel(FakeRepository().nextPlan, events.stream);
    addTearDown(made.close);
    return made;
  }

  test('waktu saja tidak pernah menghapus apa pun', () {
    final m = model()..advance(60);
    expect(m.rows, hasLength(3));
    expect(m.fraction, 0);
    expect(m.flights, isEmpty);
    events.add(_progress(3, 4 * gb, plan: 6));
    expect(m.doneCount, 0, reason: 'kabar dari penghapusan lain');
  });

  test('hanya yang benar-benar hilang yang terbang', () {
    final m = model();
    events.add(
      _progress(
        1,
        2 * gb,
        failed: 1,
        results: [
          FileResult(path: _video),
          FileResult(path: _clip, reason: 'Ditolak oleh sistem'),
        ],
      ),
    );
    expect(m.flights.single.file.path, _video);
    expect(m.fraction, 0.5);
    expect(m.waiting, 1);
    m.advance(DeletionModel.fadeTime + 0.01);
    expect(m.rows.map((r) => r.file.path), [_clip, _zip]);
    expect(m.rows.first.state, RowState.failed);
    expect(m.rows.first.reason, 'Ditolak oleh sistem');
    // Kabar yang sama lagi tidak menerbangkannya dua kali.
    events.add(_progress(1, 2 * gb, results: [FileResult(path: _video)]));
    expect(m.flights, hasLength(1));
  });

  test('animasi tertinggal selesai dalam satu detik setelah penghapusan', () {
    final m = model()
      ..finish(
        DeleteReport(
          deletedCount: 3,
          deletedBytes: 4 * gb,
          trashedCount: 0,
          trashedBytes: 0,
          failed: [],
          spaces: [],
          cancelled: false,
          warnings: [],
        ),
      );
    expect(m.flights, hasLength(3));
    expect(m.settled, isFalse);
    m.advance(1);
    expect(m.settled, isTrue);
    expect(m.rows, isEmpty);
  });

  test('dialog Android ditolak: tidak ada yang terbang', () {
    final m = model()
      ..finish(
        DeleteReport(
          deletedCount: 0,
          deletedBytes: 0,
          trashedCount: 0,
          trashedBytes: 0,
          failed: [],
          spaces: [],
          cancelled: true,
          warnings: [],
        ),
      );
    expect(m.flights, isEmpty);
    expect(m.rows, hasLength(3));
    expect(m.settled, isTrue);
  });

  testWidgets('mengikuti hasil per file sampai hasil nyata', (tester) async {
    final repository = await _delete(tester);
    expect(find.text('Menghapus file'), findsOneWidget);
    expect(find.text('File 1 dari 3'), findsOneWidget);
    expect(find.text('liburan.mp4'), findsOneWidget);
    await run(tester, 3000);
    expect(find.text('File 1 dari 3'), findsOneWidget);

    repository.deleteEvents.add(
      _progress(1, 2 * gb, results: [FileResult(path: _video)]),
    );
    await run(tester, 650);
    await shot(tester, '60_hapus_terbang');
    await run(tester, 200);
    expect(find.text('liburan.mp4'), findsNothing);
    expect(find.text('File 2 dari 3'), findsOneWidget);
    repository.deleteEvents.add(
      _progress(
        1,
        2 * gb,
        failed: 1,
        results: [
          FileResult(path: _video),
          FileResult(path: _clip, reason: 'File berubah sejak dianalisis'),
        ],
      ),
    );
    await run(tester, 800);
    expect(find.text('Gagal: File berubah sejak dianalisis'), findsOneWidget);
    await shot(tester, '61_hapus_gagal');

    repository.holdDelete!.complete();
    await run(tester, 1200);
    expect(find.text('+1,00 GB'), findsOneWidget);
    expect(find.text('Selesai sebagian'), findsOneWidget);
    await shot(tester, '62_hapus_selesai');
    await tester.tap(find.text('Tutup'));
    await run(tester, 600);
    expect(find.byType(AlertDialog), findsNothing, reason: 'sudah dilihat');
    expect(tester.takeException(), isNull);
  });

  testWidgets('keluar dari layarnya tidak membatalkan, hasilnya tetap muncul', (
    tester,
  ) async {
    final repository = await _delete(tester);
    await tester.pageBack();
    await run(tester, 600);
    expect(find.text('Menghapus file'), findsNothing);
    repository.holdDelete!.complete();
    await run(tester, 800);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Selesai sebagian'), findsOneWidget);
  });

  testWidgets('galat menutup layarnya dan menyebut alasannya', (tester) async {
    final repository = await _delete(tester);
    repository.holdDelete!.completeError(
      const CleanerException('Kartu dilepas saat menghapus.'),
    );
    await run(tester, 800);
    expect(find.text('Menghapus file'), findsNothing);
    expect(find.text('Gagal: Kartu dilepas saat menghapus.'), findsOneWidget);
  });

  testWidgets('animasi dimatikan: kemajuan polos tanpa jam', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final repository = await _delete(tester);
    repository.deleteEvents.add(
      _progress(1, 2 * gb, results: [FileResult(path: _video)]),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('liburan.mp4'), findsNothing);
    expect(find.text('File 2 dari 3'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
    repository.holdDelete!.complete();
    await run(tester, 300);
    expect(find.text('+1,00 GB'), findsOneWidget);
  });

  for (final (size, scale) in const [
    (Size(320, 568), 2.0),
    (Size(800, 360), 1.3),
  ]) {
    testWidgets('tidak meluap di $size huruf $scale', (tester) async {
      final repository = await _delete(tester);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await run(tester, 200);
      expect(tester.takeException(), isNull);
      await shot(tester, '63_hapus_${size.width.toInt()}');
      repository.holdDelete!.complete();
      await run(tester, 1500);
      expect(tester.takeException(), isNull);
      expect(find.text('Tutup'), findsOneWidget);
    });
  }
}
