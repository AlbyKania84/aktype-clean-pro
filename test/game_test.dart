import 'package:flutter/rendering.dart';
import 'package:aktype_clean_pro/data/cleaner_repository.dart';
import 'package:aktype_clean_pro/ui/device/device_text.dart';
import 'package:aktype_clean_pro/ui/game/game_text.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_repository.dart';
import 'screen_helpers.dart';

const _ml = 'g.Mobile Legends';

Finder _row(String label, String value) => find.byWidgetPredicate(
  (w) => w is InfoLine && w.label == label && (w.value ?? refused) == value,
);

FakeRepository _games() => FakeRepository(reviewed: true)
  ..addGame('Mobile Legends', GameCategory.moba)
  ..addGame('PUBG Mobile', GameCategory.shooter, scale: 80)
  ..addGame('Catur', GameCategory.none);

Future<FakeRepository> _open(
  WidgetTester tester, [
  FakeRepository? repository,
]) async {
  final fake = repository ?? _games();
  await openApp(tester, fake);
  await openFeature(tester, 'Mode Gaming');
  return fake;
}

GameStatus _status(
  GamePhase phase, {
  bool withMode = true,
  int? closed,
  GameModeResult? mode,
  int? scale,
  int? before = 1900000000,
  int? after,
  String? report,
  String? problem,
  bool? running,
}) => GameStatus(
  gameRunning: running,
  phase: phase,
  packageName: _ml,
  withMode: withMode,
  closedApps: closed,
  mode: mode,
  scale: scale,
  ramBefore: before,
  ramAfter: after,
  report: report,
  problem: problem,
);

Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target,
    200,
    scrollable: find
        .byWidgetPredicate(
          (w) =>
              w is Scrollable &&
              axisDirectionToAxis(w.axisDirection) == Axis.vertical,
        )
        .last,
  );
  await run(tester, 300);
}

void main() {
  setUpAll(loadFonts);

  test('titik terendah dan puncak sumbu tidak mengarang angka', () {
    expect(chartTop([58, 60, null]), 60);
    expect(chartTop([88]), 90);
    expect(chartTop([119, 121]), 144);
    expect(chartTop([200]), 240);
    expect(chartTop([null]), 60);
  });

  test('lama main ditulis wajar', () {
    expect(playedText(42 * 60000), '42 menit');
    expect(playedText(45000), '45 detik');
    expect(playedText(65 * 60000), '1 jam 5 menit');
  });

  testWidgets('tanpa game ada ajakan memilih', (tester) async {
    final fake = FakeRepository(reviewed: true);
    fake.gameApps.addAll([
      gameApp('Mobile Legends', _ml, isGame: true),
      gameApp('Kalkulator', 'a.kalkulator'),
    ]);
    await _open(tester, fake);
    await shot(tester, '100_game_kosong');
    expect(find.text('Siapkan dan main'), findsNothing);
    await tester.tap(find.text('Pilih game'));
    await run(tester, 800);
    await shot(tester, '101_game_pilih');
    await tester.tap(find.text('Mobile Legends'));
    await run(tester, 300);
    await tester.tap(find.byTooltip('Back'));
    await run(tester, 800);
    expect(find.text('Siapkan dan main'), findsOneWidget);
    expect(find.text('Mobile Legends'), findsOneWidget);
  });

  testWidgets('kategori hanya tampil bila berisi game', (tester) async {
    await _open(tester);
    await shot(tester, '102_game_siap');
    expect(find.text('MOBA'), findsOneWidget);
    expect(find.text('Shooter'), findsOneWidget);
    expect(find.text('Racing'), findsNothing);
    expect(find.text('Sport'), findsNothing);
    expect(find.text('Tanpa kategori'), findsNothing);
    expect(_row('Aplikasi di latar belakang', '14 aplikasi'), findsOneWidget);
    expect(_row('Mode game Android', 'Standar'), findsOneWidget);
    expect(_row('RAM kosong', '1,9 GB'), findsOneWidget);
    expect(_row('Notifikasi', 'Tetap masuk'), findsOneWidget);
  });

  testWidgets('semua game terjangkau, termasuk yang tanpa kategori', (
    tester,
  ) async {
    await _open(tester);
    bool chosen(String name) => tester
        .getSemantics(find.text(name))
        .getSemanticsData()
        .flagsCollection
        .isSelected
        .toString()
        .contains('isTrue');
    await tester.tap(find.text('Shooter'));
    await run(tester, 500);
    expect(find.text('PUBG Mobile'), findsOneWidget);
    expect(chosen('Shooter'), isTrue);
    await tester.tap(find.byTooltip('Game berikutnya'));
    await run(tester, 500);
    expect(find.text('Catur'), findsOneWidget);
    expect(chosen('Shooter'), isFalse);
    expect(chosen('MOBA'), isFalse);
    // Geser di cincin memutar kembali ke game pertama.
    await tester.drag(find.text('Catur'), const Offset(-200, 0));
    await run(tester, 500);
    expect(find.text('Mobile Legends'), findsOneWidget);
    await tester.tap(find.byTooltip('Game sebelumnya'));
    await run(tester, 500);
    expect(find.text('Catur'), findsOneWidget);
  });

  testWidgets('langkah mengikuti kerja nyata sampai laporan', (tester) async {
    final fake = await _open(tester);
    await tester.tap(find.text('Siapkan dan main'));
    await run(tester, 200);
    expect(fake.gameCalls, ['mulai $_ml true']);
    // Tidak ada kabar dari Android, jadi waktu saja tidak memajukan apa pun.
    await run(tester, 4000);
    expect(find.textContaining('Buka Mobile'), findsNothing);

    fake.emitGame(_status(GamePhase.closing));
    await run(tester, 300);
    expect(_row('Aplikasi di latar belakang', 'Menutup…'), findsOneWidget);
    fake.emitGame(_status(GamePhase.setting, closed: 13));
    await run(tester, 300);
    expect(_row('Aplikasi di latar belakang', '13 ditutup'), findsOneWidget);
    expect(_row('Mode game Android', 'Mengatur…'), findsOneWidget);
    await shot(tester, '103_game_menyiapkan');
    fake.emitGame(
      _status(
        GamePhase.ready,
        closed: 13,
        mode: GameModeResult.applied,
        scale: 80,
        after: 1850000000,
      ),
    );
    await run(tester, 300);
    expect(_row('Mode game Android', 'Performa, gambar 80%'), findsOneWidget);
    // RAM yang tidak naik tetap ditulis apa adanya.
    expect(_row('RAM kosong', '1,9 → 1,9 GB'), findsOneWidget);
    await shot(tester, '104_game_tersiapkan');
    await tester.tap(find.text('Buka Mobile Legends'));
    await run(tester, 200);
    expect(fake.gameCalls.last, 'buka');

    fake.emitGame(_status(GamePhase.playing, closed: 13));
    await run(tester, 300);
    await tester.tap(find.text('Selesai main'));
    await run(tester, 200);
    expect(fake.gameCalls.last, 'selesai');
    fake.reports[_ml] = GameReports(withMode: gameReport());
    fake.emitGame(_status(GamePhase.idle, report: _ml));
    await run(tester, 900);
    expect(find.text('Laporan main'), findsOneWidget);
  });

  testWidgets('kembali saat game masih hidup: hasil, lalu lanjut main', (
    tester,
  ) async {
    final fake = await _open(tester);
    fake.emitGame(_status(GamePhase.playing, closed: 3));
    await run(tester, 200);
    fake.reports[_ml] = GameReports(withMode: gameReport());
    fake.emitGame(_status(GamePhase.idle, report: _ml, running: true));
    await run(tester, 900);
    expect(find.text('Laporan main'), findsOneWidget);
    await shot(tester, '113_game_lanjut');
    await tester.tap(find.text('Lanjut main'));
    await run(tester, 900);
    expect(fake.gameCalls.last, 'mulai $_ml true lanjut');
    fake.emitGame(_status(GamePhase.ready));
    await run(tester, 200);
    expect(fake.gameCalls.last, 'buka');
  });

  testWidgets('game yang sudah ditutup tidak menawarkan lanjut', (
    tester,
  ) async {
    final fake = await _open(tester);
    fake.emitGame(_status(GamePhase.playing));
    await run(tester, 200);
    fake.reports[_ml] = GameReports(withMode: gameReport());
    fake.emitGame(_status(GamePhase.idle, report: _ml, running: false));
    await run(tester, 900);
    expect(find.text('Lanjut main'), findsNothing);
    expect(find.text('Ukur tanpa Mode Gaming'), findsOneWidget);
  });

  testWidgets('hasil tampil walau Mode Gaming tidak terbuka, sekali saja', (
    tester,
  ) async {
    final fake = _games()
      ..reports[_ml] = GameReports(withMode: gameReport())
      ..unseen = _status(GamePhase.idle, report: _ml, running: true);
    await openApp(tester, fake);
    await run(tester, 1500);
    expect(find.text('Laporan main'), findsOneWidget);
    expect(find.text('Lanjut main'), findsOneWidget);
    await tester.pageBack();
    await run(tester, 900);
    await tester.pageBack();
    await run(tester, 900);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await run(tester, 900);
    expect(find.text('Laporan main'), findsNothing);
  });

  testWidgets('mode yang tidak berlaku ditulis tidak didukung', (tester) async {
    final fake = await _open(tester);
    fake.emitGame(
      _status(GamePhase.ready, mode: GameModeResult.unsupported, after: 2),
    );
    await run(tester, 300);
    expect(
      _row('Mode game Android', 'Tidak didukung game ini'),
      findsOneWidget,
    );
    expect(_row('Aplikasi di latar belakang', 'Tidak ditutup'), findsOneWidget);
  });

  testWidgets('yang tidak terbaca tidak diganti angka', (tester) async {
    final fake = _games()..check = GameCheck(freeRam: 1900000000);
    await _open(tester, fake);
    expect(
      _row('Aplikasi di latar belakang', 'Dibaca saat disiapkan'),
      findsOneWidget,
    );
    expect(_row('Mode game Android', 'Dibaca saat disiapkan'), findsOneWidget);
  });

  testWidgets('menyambungkan terlihat, dan kegagalannya membuka izin jalur', (
    tester,
  ) async {
    final fake = await _open(tester);
    await tester.tap(find.text('Siapkan dan main'));
    await run(tester, 100);
    fake.emitGame(_status(GamePhase.connecting, before: null));
    await run(tester, 300);
    expect(find.text('Menyambungkan jalur'), findsOneWidget);
    expect(find.text('Menyambungkan…'), findsOneWidget);
    expect(_row('Aplikasi di latar belakang', 'Menunggu'), findsOneWidget);
    expect(_row('Mode game Android', 'Menunggu'), findsOneWidget);
    fake.emitGame(
      _status(GamePhase.idle, before: null, problem: 'Wi-Fi mati.')
        ..routeFailed = true,
    );
    await run(tester, 300);
    expect(find.text('Wi-Fi mati.'), findsOneWidget);
    await tester.tap(find.text('Atur jalur'));
    await run(tester, 800);
    expect(find.text('Jalur pembersih'), findsOneWidget);
  });

  testWidgets('mengukur tanpa mode tidak menulis Menunggu', (tester) async {
    final fake = await _open(tester);
    fake.emitGame(_status(GamePhase.connecting, withMode: false, before: null));
    await run(tester, 300);
    expect(_row('Mode game Android', 'Tidak diubah'), findsOneWidget);
    expect(_row('RAM kosong', 'Tidak diubah'), findsOneWidget);
  });

  testWidgets('izin yang kurang dan masalah ditampilkan', (tester) async {
    final fake = _games()
      ..usageForGames = false
      ..restoreProblem = 'Shizuku tidak berjalan';
    await _open(tester, fake);
    expect(find.textContaining('Akses penggunaan'), findsOneWidget);
    expect(find.textContaining('Shizuku tidak berjalan'), findsOneWidget);
    await tester.tap(find.text('Coba lagi'));
    await run(tester, 500);
    expect(fake.gameCalls, ['kembalikan']);
    expect(find.textContaining('Shizuku tidak berjalan'), findsNothing);
    await tester.tap(find.text('Siapkan dan main'));
    await run(tester, 300);
    expect(fake.gameCalls, ['kembalikan']);
  });

  // Pengaturan

  Future<FakeRepository> settings(WidgetTester tester) async {
    final fake = await _open(tester);
    await tester.tap(find.byTooltip('Pengaturan game'));
    await run(tester, 800);
    return fake;
  }

  testWidgets('kategori dipilih sendiri dan ketajaman manual ditandai', (
    tester,
  ) async {
    final fake = await settings(tester);
    await shot(tester, '105_game_atur');
    await tester.tap(find.text('Kategori'));
    await run(tester, 600);
    await shot(tester, '106_game_kategori');
    expect(find.text('Tanpa kategori'), findsOneWidget);
    await tester.tap(find.text('Racing'));
    await run(tester, 600);
    var saved = fake.gameSettings[_ml]!;
    expect((saved.category, saved.categoryChosen), (GameCategory.racing, true));
    expect(saved.scaleChosen, isFalse);
    await tester.tap(find.text('70%'));
    await run(tester, 300);
    saved = fake.gameSettings[_ml]!;
    expect((saved.scale, saved.scaleChosen), (70, true));
  });

  testWidgets('ketajaman ikut mati bila mode performa dimatikan', (
    tester,
  ) async {
    final fake = await settings(tester);
    await tester.tap(find.text('Mode performa Android'));
    await run(tester, 300);
    expect(fake.gameSettings[_ml]!.performance, isFalse);
    await tester.tap(find.text('70%'));
    await run(tester, 300);
    expect(fake.gameSettings[_ml]!.scale, 100);
    expect(find.textContaining('butuh Mode performa'), findsOneWidget);
  });

  testWidgets('izin tampil diminta hanya saat FPS dinyalakan', (tester) async {
    final fake = await settings(tester);
    expect(fake.gameCalls, isEmpty);
    await _scrollTo(tester, find.text('Tampilan FPS'));
    await tester.tap(find.text('Tampilan FPS'));
    await run(tester, 800);
    await tester.tap(find.text('Tampilkan saat main'));
    await run(tester, 300);
    expect(fake.gameCalls, ['izin tampil']);
    expect(fake.gameSettings[_ml]!.overlay, isTrue);
    await tester.tap(find.text('Buka izin'));
    expect(fake.gameCalls, ['izin tampil', 'izin tampil']);
    await tester.pageBack();
    await run(tester, 800);
    // Setelan game yang disimpan sesudahnya tidak mematikannya lagi.
    await _scrollTo(tester, find.text('Tutup aplikasi latar'));
    await tester.tap(find.text('Tutup aplikasi latar'));
    await run(tester, 300);
    expect(fake.gameSettings[_ml]!.overlay, isTrue);
  });

  // Tampilan FPS

  Future<FakeRepository> look(
    WidgetTester tester, [
    FakeRepository? repository,
  ]) async {
    final fake = await _open(tester, repository);
    await _scrollTo(tester, find.text('Tampilan FPS'));
    await tester.tap(find.text('Tampilan FPS'));
    await run(tester, 800);
    return fake;
  }

  testWidgets('tampilan FPS: tiap pilihan tersimpan dan contohnya ikut', (
    tester,
  ) async {
    final fake = await look(tester);
    await shot(tester, '111_fps_atur');
    expect(find.textContaining('Contoh'), findsOneWidget);
    await _scrollTo(tester, find.text('Sedang'));
    await tester.tap(find.text('Sedang'));
    await run(tester, 200);
    expect((fake.look.size, fake.previewed!.size), (1, 1));
    await _scrollTo(tester, find.text('FPS dan suhu'));
    await tester.tap(find.text('FPS dan suhu'));
    await run(tester, 200);
    expect(fake.look.temperature, isTrue);
    await _scrollTo(tester, find.text('Kanan atas'));
    await tester.tap(find.text('Kanan atas'));
    await run(tester, 200);
    expect(
      (fake.look.portrait, fake.look.landscape),
      (FpsSpot.topRight, FpsSpot.topRight),
    );
    await _scrollTo(tester, find.text('Kunci posisi'));
    await tester.tap(find.text('Kunci posisi'));
    await run(tester, 200);
    expect(fake.look.locked, isTrue);
    expect(find.textContaining('tembus ke game'), findsOneWidget);
    await shot(tester, '112_fps_atur_bawah');
    await _scrollTo(tester, find.text('Kembalikan ke awal'));
    await tester.tap(find.text('Kembalikan ke awal'));
    await run(tester, 200);
    expect(fake.look, FakeRepository.firstLook());
  });

  testWidgets('tampilan FPS: transparansi disimpan saat geseran dilepas', (
    tester,
  ) async {
    final fake = await look(tester);
    await _scrollTo(tester, find.byType(Slider));
    expect(find.text('40%'), findsOneWidget);
    await tester.drag(find.byType(Slider), const Offset(600, 0));
    await run(tester, 200);
    expect(find.text('70%'), findsOneWidget);
    expect((fake.look.opacity, fake.previewed!.opacity), (30, 30));
  });

  testWidgets(
    'tampilan FPS: hasil geser bisa dipilih lagi dan tidak tertimpa',
    (tester) async {
      final fake = await look(tester);
      await _scrollTo(tester, find.text('Hasil geser'));
      await tester.tap(find.text('Hasil geser'));
      await run(tester, 200);
      expect(fake.look.landscape, FpsSpot.topLeft);
      // Digeser di dalam game selagi halaman ini terbuka.
      fake.look = FakeRepository.firstLook()
        ..landscape = FpsSpot.dragged
        ..landscapeX = 0.4
        ..landscapeY = 0.2;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await run(tester, 200);
      await tester.tap(find.text('Kiri bawah'));
      await run(tester, 200);
      expect(fake.look.landscape, FpsSpot.bottomLeft);
      expect(fake.look.landscapeX, 0.4);
      await tester.tap(find.text('Hasil geser'));
      await run(tester, 200);
      expect(fake.look.landscape, FpsSpot.dragged);
      // Tegak belum pernah digeser, jadi tetap di sudutnya.
      expect(fake.look.portrait, FpsSpot.bottomLeft);
    },
  );

  testWidgets('tampilan FPS: nama posisi tidak terpotong', (tester) async {
    await look(tester);
    for (final name in ['Tengah atas', 'Kanan bawah', 'Hasil geser']) {
      await _scrollTo(tester, find.text(name));
      final words = tester.renderObject<RenderParagraph>(
        find.descendant(of: find.text(name), matching: find.byType(RichText)),
      );
      expect(words.didExceedMaxLines, isFalse, reason: name);
    }
  });

  testWidgets('tampilan FPS bisa diatur selagi game berjalan', (tester) async {
    final fake = await _open(tester);
    fake.emitGame(_status(GamePhase.playing, closed: 3));
    await run(tester, 300);
    await _scrollTo(tester, find.text('Tampilan FPS'));
    await tester.tap(find.text('Tampilan FPS'));
    await run(tester, 800);
    expect(find.text('Tampilkan saat main'), findsOneWidget);
  });

  testWidgets('daftar yang dijaga bisa diubah kecuali telepon', (tester) async {
    final fake = await settings(tester);
    fake.kept.add(gameApp('Bank', 'a.bank'));
    await _scrollTo(tester, find.text('Tambah'));
    expect(find.byTooltip('Lepas WhatsApp'), findsOneWidget);
    expect(find.byTooltip('Lepas Telepon'), findsNothing);
    await tester.tap(find.byTooltip('Lepas WhatsApp'));
    await run(tester, 300);
    expect(find.text('WhatsApp'), findsNothing);
    await tester.tap(find.text('Tambah'));
    await run(tester, 800);
    await tester.tap(find.text('Bank'));
    await run(tester, 300);
    await tester.tap(find.byTooltip('Back'));
    await run(tester, 800);
    expect(fake.kept.last.selected, isTrue);
    expect(find.text('Bank'), findsOneWidget);
    await _scrollTo(tester, find.textContaining('tidak bisa menaikkan'));
    await shot(tester, '107_game_batas');
  });

  // Laporan

  Future<FakeRepository> report(
    WidgetTester tester,
    GameReports reports,
  ) async {
    final fake = _games()..reports[_ml] = reports;
    await _open(tester, fake);
    await tester.tap(find.text('Laporan terakhir'));
    await run(tester, 900);
    return fake;
  }

  testWidgets('laporan tanpa pembanding mengajak mengukur tanpa mode', (
    tester,
  ) async {
    final fake = await report(tester, GameReports(withMode: gameReport()));
    await shot(tester, '108_game_laporan');
    expect(find.text('57'), findsOneWidget);
    expect(find.text('Terendah 46 FPS'), findsOneWidget);
    expect(_row('Suhu baterai', '34 → 41 °C'), findsOneWidget);
    expect(_row('Baterai terpakai', '11%'), findsOneWidget);
    expect(_row('Notifikasi masuk', '6'), findsOneWidget);
    // Sentuhan membaca satu titik.
    await tester.tapAt(tester.getCenter(find.byKey(const Key('grafik'))));
    await run(tester, 200);
    expect(find.text('Menit 19: 58 FPS'), findsOneWidget);
    await tester.tap(find.text('Ukur tanpa Mode Gaming'));
    await run(tester, 900);
    expect(fake.gameCalls, ['mulai $_ml false']);
    fake.emitGame(_status(GamePhase.ready, withMode: false, before: null));
    await run(tester, 300);
    expect(_row('Mode game Android', 'Tidak diubah'), findsOneWidget);
    expect(_row('Aplikasi di latar belakang', 'Tidak diubah'), findsOneWidget);
  });

  testWidgets('dua hasil bersebelahan tanpa kesimpulan', (tester) async {
    await report(
      tester,
      GameReports(
        withMode: gameReport(average: 57),
        withoutMode: gameReport(withMode: false, average: 58),
      ),
    );
    await _scrollTo(tester, find.text('Perbandingan'));
    await shot(tester, '109_game_banding');
    expect(find.text('Dengan mode'), findsOneWidget);
    expect(find.text('Tanpa mode'), findsOneWidget);
    expect(find.text('Belum ada pembanding'), findsNothing);
    expect(find.textContaining('lebih cepat'), findsNothing);
  });

  testWidgets('FPS yang tidak terbaca dan sesi terputus ditulis jujur', (
    tester,
  ) async {
    await report(
      tester,
      GameReports(
        withMode: gameReport(
          average: null,
          fps: [null, null],
          interrupted: true,
          notifications: null,
        ),
      ),
    );
    await shot(tester, '110_game_tanpa_fps');
    expect(find.text('FPS tidak terbaca'), findsOneWidget);
    expect(find.textContaining('Terputus'), findsOneWidget);
    expect(find.text('Notifikasi masuk'), findsNothing);
    expect(find.byKey(const Key('grafik')), findsNothing);
  });

  for (final (width, scale) in const [
    (320.0, 1.0),
    (320.0, 1.6),
    (393.0, 1.3),
    (800.0, 1.0),
    (1280.0, 1.3),
  ]) {
    testWidgets('layar game utuh di lebar $width teks $scale', (tester) async {
      final fake = _games()
        ..addGame('Asphalt', GameCategory.racing, scale: 90)
        ..addGame('eFootball', GameCategory.sport, scale: 90)
        ..reports[_ml] = GameReports(
          withMode: gameReport(),
          withoutMode: gameReport(withMode: false),
        );
      await _open(tester, fake);
      tester.view.physicalSize = Size(width, 640);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = FakeViewPadding.zero;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await run(tester, 300);
      expect(tester.takeException(), isNull);
      await shot(tester, '111_game_${width.round()}_$scale');
      await tester.tap(find.byTooltip('Pengaturan game'));
      await run(tester, 800);
      await _scrollTo(tester, find.textContaining('tidak bisa menaikkan'));
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Back'));
      await run(tester, 800);
      await _scrollTo(tester, find.text('Laporan terakhir'));
      await tester.tap(find.text('Laporan terakhir'));
      await run(tester, 800);
      await _scrollTo(tester, find.text('Perbandingan'));
      expect(tester.takeException(), isNull);
    });
  }
}
