import 'package:aktype_clean_pro/data/cleaner_repository.dart';
import 'package:aktype_clean_pro/ui/cleaner_view_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_repository.dart';
import 'screen_helpers.dart';

void main() {
  setUpAll(loadFonts);

  Future<CleanerViewModel> started(FakeRepository repository) async {
    final model = CleanerViewModel(repository);
    addTearDown(model.dispose);
    await model.start();
    return model;
  }

  Future<void> openPermissions(WidgetTester tester) async {
    await tester.tap(find.byTooltip(RegExp('^Menu')));
    await run(tester, 500);
    await tester.tap(find.textContaining('Izin').last);
    await run(tester, 500);
  }

  test('ADB bawaan saja cukup untuk membersihkan', () async {
    final repository = FakeRepository(reviewed: true, shizuku: false)
      ..adbPaired = true;
    final model = await started(repository);
    expect(model.gate, CleanGate.ready);
    await model.setPathChoice(PathChoice.shizuku);
    expect(model.gate, CleanGate.needsPath);
  });

  test('hanya pemindaian dari pengguna yang boleh menyalakan ADB', () async {
    final repository = FakeRepository(reviewed: true);
    final model = await started(repository);
    expect(repository.lastScanByUser, isFalse);
    await model.scanForReview();
    expect(repository.lastScanByUser, isTrue);
  });

  test('uji sambungan melaporkan jalur dan tidak menghapus', () async {
    final repository = FakeRepository(reviewed: true);
    final model = await started(repository);
    await model.testConnection();
    expect(model.pathMessage, contains('ADB bawaan sebagai shell'));
    expect(model.pathFailed, isFalse);
    repository.pathProblem = 'Wi-Fi mati.';
    await model.testConnection();
    expect(model.pathMessage, 'Wi-Fi mati.');
    expect(model.pathFailed, isTrue);
    expect(repository.lastRequest, isNull);
  });

  testWidgets('layar Izin menampilkan semua jalur', (tester) async {
    final repository = FakeRepository(reviewed: true, shizuku: false);
    await openApp(tester, repository);
    await openPermissions(tester);
    expect(find.text('Jalur pembersih'), findsOneWidget);
    expect(find.text('Root'), findsNothing);
    expect(find.textContaining('belum tersedia'), findsNothing);
    await shot(tester, '20_izin_jalur');
  });

  testWidgets('Sambung otomatis butuh persetujuan', (tester) async {
    final repository = FakeRepository(reviewed: true, shizuku: false)
      ..adbPaired = true
      ..wireless = false
      ..rootDetected = true;
    await openApp(tester, repository);
    await openPermissions(tester);
    await tester.scrollUntilVisible(
      find.byType(Switch),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await run(tester, 300);
    await tester.ensureVisible(find.byType(Switch));
    await run(tester, 300);
    await tester.tap(find.byType(Switch));
    await run(tester, 400);
    await shot(tester, '21_sambung_otomatis');
    await tester.tap(find.text('Batal'));
    await run(tester, 400);
    expect(repository.autoConnect, isFalse);
    await tester.tap(find.byType(Switch));
    await run(tester, 400);
    await tester.tap(find.text('Nyalakan'));
    await run(tester, 400);
    expect(repository.autoConnect, isTrue);
    expect(find.textContaining('dinyalakan sebentar'), findsOneWidget);
    await shot(tester, '22_izin_tersanding');
  });

  testWidgets('kode salah ditampilkan, kode benar menutup layar', (
    tester,
  ) async {
    final repository = FakeRepository(reviewed: true, shizuku: false)
      ..notifications = false
      ..pathProblem = 'Kode salah atau sudah kedaluwarsa.';
    await openApp(tester, repository);
    await openPermissions(tester);
    await tester.ensureVisible(find.text('Sandingkan'));
    await run(tester, 200);
    await tester.tap(find.text('Sandingkan'));
    await run(tester, 600);
    await shot(tester, '23_sandingkan');
    await tester.tap(find.text('Mulai penyandingan'));
    await run(tester, 300);
    expect(find.textContaining('Notifikasi belum diizinkan'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Masukkan kode dan port sendiri'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await run(tester, 200);
    await tester.tap(find.text('Masukkan kode dan port sendiri'));
    await run(tester, 600);
    await tester.enterText(find.byType(TextField).at(0), '123456');
    await tester.enterText(find.byType(TextField).at(1), '37123');
    await tester.ensureVisible(find.text('Sandingkan'));
    await run(tester, 300);
    await tester.tap(find.text('Sandingkan'));
    await run(tester, 400);
    expect(find.textContaining('Kode salah'), findsOneWidget);
    repository.pathProblem = null;
    await tester.ensureVisible(find.text('Sandingkan'));
    await run(tester, 300);
    await tester.tap(find.text('Sandingkan'));
    await run(tester, 600);
    expect(repository.pairedWith, (
      port: 37123,
      code: '123456',
      connectPort: 0,
    ));
    expect(find.text('Jalur pembersih'), findsOneWidget);
  });

  testWidgets('tersanding lewat notifikasi terlihat saat kembali', (
    tester,
  ) async {
    final repository = FakeRepository(reviewed: true, shizuku: false);
    await openApp(tester, repository);
    await openPermissions(tester);
    await tester.ensureVisible(find.text('Sandingkan'));
    await run(tester, 200);
    await tester.tap(find.text('Sandingkan'));
    await run(tester, 600);
    expect(find.text('Sudah tersanding'), findsNothing);
    repository.adbPaired = true;
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await run(tester, 400);
    expect(find.text('Sudah tersanding'), findsOneWidget);
  });

  testWidgets('Hasil menyebut jalur yang dipakai', (tester) async {
    final repository = FakeRepository(reviewed: true, shizuku: false)
      ..adbPaired = true;
    await openApp(tester, repository);
    await tester.tap(find.textContaining('Bersihkan '));
    await run(tester, 5500);
    expect(find.textContaining('Lewat ADB bawaan'), findsOneWidget);
  });
}
