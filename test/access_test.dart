import 'package:aktype_clean_pro/data/cleaner_repository.dart';
import 'package:aktype_clean_pro/ui/access/load_text.dart';
import 'package:aktype_clean_pro/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_repository.dart';
import 'screen_helpers.dart';

void main() {
  setUpAll(loadFonts);

  Future<FakeRepository> open(
    WidgetTester tester,
    String feature, [
    void Function(FakeRepository)? setUp,
  ]) async {
    final repository = FakeRepository(reviewed: true);
    setUp?.call(repository);
    await openApp(tester, repository);
    await openFeature(tester, feature);
    return repository;
  }

  Future<void> press(WidgetTester tester, Finder what) async {
    await tester.ensureVisible(what);
    await run(tester, 200);
    await tester.tap(what);
    await run(tester, 700);
  }

  test('urutan dan bagian RAM', () {
    final load = sampleLoads();
    expect(sortLoads(load.apps, 0).first.label, 'Sistem Android');
    expect(sortLoads(load.apps, 1).first.label, 'Game');
    expect(sortLoads(load.apps, 2).first.label, 'Musik');
    final parts = memoryParts(load);
    expect(parts.apps, 900000000);
    expect(parts.apps + parts.system + load.freeBytes, load.totalBytes);
    expect(runningTime(65000), '1 menit');
    expect(runningTime(7260000), '2 jam 1 menit');
  });

  testWidgets('membuka halaman tidak menyalakan jalur, ketukan baru boleh', (
    tester,
  ) async {
    final repository = await open(
      tester,
      'Izin aplikasi',
      (r) => r.access.asleep = true,
    );
    expect(repository.accessAsks, [false]);
    expect(find.text('Baca sekarang'), findsOneWidget);
    await press(tester, find.text('Baca sekarang'));
    expect(repository.accessAsks, [false, true]);
    expect(find.text('Baca sekarang'), findsNothing);
  });

  testWidgets('autostart: peringatan dulu, dan penolakan HP ditampilkan', (
    tester,
  ) async {
    final repository = await open(tester, 'Izin aplikasi');
    expect(find.text('2 aplikasi boleh autostart'), findsOneWidget);
    await shot(tester, '130_izin_autostart');
    await press(tester, find.bySemanticsLabel('Autostart Pesan'));
    expect(find.text('Matikan autostart Pesan?'), findsOneWidget);
    await press(tester, find.text('Batal'));
    expect(repository.accessChanges, isEmpty);
    await press(tester, find.bySemanticsLabel('Autostart Game'));
    expect(repository.accessChanges, ['start com.contoh.game false']);
    expect(find.text('1 aplikasi boleh autostart'), findsOneWidget);
    repository.accessProblem = 'HP ini tidak menerapkan perubahannya';
    await press(tester, find.bySemanticsLabel('Autostart Game'));
    expect(
      find.textContaining('HP ini tidak menerapkan perubahannya'),
      findsOneWidget,
    );
    expect(find.text('1 aplikasi boleh autostart'), findsOneWidget);
  });

  testWidgets('tanpa autostart pabrik namanya Batasi latar belakang', (
    tester,
  ) async {
    await open(
      tester,
      'Izin aplikasi',
      (r) => r.access.startKind = StartKind.background,
    );
    expect(find.text('Latar belakang'), findsOneWidget);
    expect(find.bySemanticsLabel('Batasi latar belakang Game'), findsOneWidget);
  });

  testWidgets('jaringan: pilih, baca ulang, dan pasang lagi', (tester) async {
    final repository = await open(
      tester,
      'Izin aplikasi',
      (r) => r.access.lostNetwork = 2,
    );
    await press(tester, find.text('Jaringan'));
    expect(find.textContaining('2 pilihan jaringan'), findsOneWidget);
    await press(tester, find.text('Pasang lagi'));
    expect(repository.accessChanges, ['reapply']);
    await press(tester, find.text('Game'));
    await shot(tester, '131_izin_jaringan');
    await press(tester, find.text('Wi-Fi saja'));
    repository.accessProblem = 'Tidak tersedia\tNoSuchMethodException';
    await press(tester, find.text('Game'));
    await press(tester, find.text('Bebas').last);
    expect(find.text('Tidak tersedia'), findsOneWidget);
    expect(find.textContaining('NoSuchMethod'), findsNothing);
    await press(tester, find.text('Detail'));
    expect(find.text('NoSuchMethodException'), findsOneWidget);
    repository.accessProblem = null;
    await press(tester, find.text('Game'));
    await press(tester, find.text('Diblokir'));
    expect(repository.accessChanges.last, 'network com.contoh.game blocked');
    expect(find.text('1 aplikasi dibatasi'), findsOneWidget);
  });

  testWidgets('sembunyikan: dijelaskan, lalu dibuka atau ditampilkan lagi', (
    tester,
  ) async {
    final repository = await open(tester, 'Izin aplikasi');
    await press(tester, find.text('Sembunyikan').first);
    await press(tester, find.byTooltip('Sembunyikan Game'));
    expect(find.textContaining('tidak menerima notifikasi'), findsWidgets);
    await press(tester, find.widgetWithText(FilledButton, 'Sembunyikan'));
    expect(repository.accessChanges, ['hidden com.contoh.game true']);
    expect(find.text('1 aplikasi disembunyikan'), findsOneWidget);
    expect(find.text('Dinonaktifkan di tempat lain'), findsOneWidget);
    await shot(tester, '132_izin_sembunyi');
    await press(tester, find.text('Game'));
    expect(repository.accessChanges.last, 'open com.contoh.game');
    await press(tester, find.byTooltip('Sembunyikan Game'));
    await press(tester, find.widgetWithText(FilledButton, 'Sembunyikan'));
    await press(tester, find.text('Tampilkan semua lagi'));
    expect(repository.accessChanges.last, 'show all');
  });

  testWidgets('pembatasan dari Setelan HP tidak dihitung', (tester) async {
    await open(
      tester,
      'Izin aplikasi',
      (r) => r.access.apps[1].network = NetworkMode.wifiOnly,
    );
    await press(tester, find.text('Jaringan'));
    expect(find.text('0 aplikasi dibatasi'), findsOneWidget);
    expect(find.text('Dibatasi dari luar aplikasi ini'), findsOneWidget);
  });

  testWidgets('kunci: pola dulu, lalu pilih aplikasi', (tester) async {
    final repository = await open(tester, 'Izin aplikasi');
    await press(tester, find.text('Kunci'));
    expect(find.textContaining('bukan enkripsi'), findsOneWidget);
    expect(find.text('Ganti pola'), findsNothing);
    await press(tester, find.text('Buat pola'));
    expect(repository.lockChanges, ['ask create']);
    repository.lockProblem = 'Izin tampil di atas aplikasi lain belum aktif';
    await press(tester, find.widgetWithText(SwitchListTile, 'Kunci aplikasi'));
    expect(
      find.text('Izin tampil di atas aplikasi lain belum aktif'),
      findsOneWidget,
    );
    repository.lockProblem = null;
    await press(tester, find.widgetWithText(SwitchListTile, 'Kunci aplikasi'));
    expect(find.textContaining('Kuncinya tidak bekerja'), findsOneWidget);
    await press(tester, find.text('1 menit'));
    expect(repository.lockChanges.last, 'options true oneMinute');
    await shot(tester, '135_kunci');
    await press(tester, find.text('Tanpa batas baterai'));
    expect(repository.lockChanges.last, 'open battery');
    await tester.drag(find.byType(ListView).last, const Offset(0, -2000));
    await run(tester, 500);
    expect(find.bySemanticsLabel('Kunci Telepon'), findsNothing);
    await press(tester, find.bySemanticsLabel('Kunci Galeri'));
    expect(repository.lockChanges.last, 'lock com.contoh.galeri true');
  });

  testWidgets('pengaturan kunci tertutup sampai dibuka', (tester) async {
    final repository = await open(
      tester,
      'Izin aplikasi',
      (r) => r.lock
        ..hasPattern = true
        ..mayChange = false,
    );
    await press(tester, find.text('Kunci'));
    expect(find.byType(SwitchListTile), findsNothing);
    expect(find.text('Lupa pola'), findsOneWidget);
    await press(tester, find.text('Buka'));
    expect(repository.lockChanges, ['ask verify']);
    expect(find.text('Ganti pola'), findsOneWidget);
  });

  testWidgets('aplikasi berjalan dibaca tiap tiga detik hanya saat terlihat', (
    tester,
  ) async {
    final repository = await open(tester, 'Aplikasi berjalan');
    expect(repository.loadAsks, [false]);
    expect(find.textContaining('RAM kosong'), findsWidgets);
    await shot(tester, '133_berjalan');
    final bar = find.byWidgetPredicate(
      (w) => w is ColoredBox && w.color == Neon.violet,
    );
    expect(tester.getSize(bar).height, 12);
    expect(find.text('CPU 3,4%'), findsOneWidget, reason: 'tanpa 0 layanan');
    await run(tester, 3000);
    expect(repository.loadAsks.length, 2);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await run(tester, 7000);
    expect(repository.loadAsks.length, 2);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await run(tester, 200);
    expect(repository.loadAsks.length, 3);
  });

  testWidgets('hentikan hanya lewat ketukan dan hasilnya jujur', (
    tester,
  ) async {
    final repository = await open(tester, 'Aplikasi berjalan');
    await press(tester, find.text('Sistem Android'));
    expect(find.text('Hentikan sekarang'), findsNothing);
    expect(find.textContaining('Bagian inti Android'), findsOneWidget);
    await tester.pageBack();
    await run(tester, 600);
    repository.stopReport = StopReport(
      outcome: StopOutcome.restarted,
      unapplied: ['Autostart belum mati\tditolak'],
    );
    await press(tester, find.text('Musik'));
    expect(find.text('com.contoh.musik.Pemutar'), findsOneWidget);
    await shot(tester, '134_berjalan_rincian');
    await press(tester, find.text('Hentikan sekarang'));
    expect(find.textContaining('sampai Anda membukanya'), findsOneWidget);
    expect(repository.stopped, isEmpty);
    await press(tester, find.text('Hentikan'));
    expect(repository.stopped, ['com.contoh.musik']);
    expect(find.textContaining('menyala lagi dengan sendirinya'), findsOne);
    expect(find.textContaining('Autostart belum mati'), findsOneWidget);
    await press(tester, find.text('Sembunyikan aplikasi ini'));
    expect(repository.accessChanges, isEmpty, reason: 'ditanya dulu');
    await press(tester, find.text('Batal'));
    await press(tester, find.text('Hentikan dan cegah menyala lagi'));
    await press(tester, find.text('Hentikan'));
    expect(repository.stopped.last, 'selamanya com.contoh.musik');
    await tester.pageBack();
    await run(tester, 600);
    await press(tester, find.text('Dicegah menyala'));
    await press(tester, find.text('Izinkan lagi'));
    expect(repository.accessChanges, ['allow com.contoh.musik']);
    expect(find.text('0 aplikasi'), findsOneWidget);
    await tester.pageBack();
    await run(tester, 600);
    await press(tester, find.text('Musik'));
    await press(tester, find.text('Izin aplikasi'));
    expect(find.text('Musik'), findsWidgets);
    final asked = repository.loadAsks.length;
    await run(tester, 7000);
    expect(repository.loadAsks.length, asked, reason: 'layarnya tertutup');
  });
}
