import 'package:aktype_clean_pro/data/cleaner_repository.dart';
import 'package:aktype_clean_pro/ui/terminal/ready_commands.dart';
import 'package:aktype_clean_pro/ui/terminal/terminal_controller.dart';
import 'package:aktype_clean_pro/ui/terminal/terminal_screen.dart';
import 'package:aktype_clean_pro/ui/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_repository.dart';
import 'screen_helpers.dart';

void main() {
  setUpAll(loadFonts);

  late FakeRepository repository;
  late List<String> copied;
  var permissions = 0;

  setUp(() {
    repository = FakeRepository(reviewed: true);
    copied = [];
    permissions = 0;
  });

  Future<void> open(
    WidgetTester tester, {
    double scale = 1,
    Size size = const Size(360, 720),
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size
      ..padding = const FakeViewPadding(top: 24, bottom: 48);
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: Neon.theme(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => TerminalScreen(
                  repository: repository,
                  onPermissions: () async => permissions++,
                ),
              ),
            ),
            child: const Text('masuk'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('masuk'));
    await run(tester, 600);
  }

  String typed(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField).first).controller!.text;

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(find.text(label).last);
    await run(tester, 500);
  }

  Future<void> send(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField).first, text);
    await tap(tester, 'Jalankan');
  }

  Iterable<String> ran() =>
      repository.terminalCalls.where((call) => call.startsWith('jalan'));

  TerminalEnd end({int? code = 0, bool stopped = false, String? problem}) =>
      TerminalEnd(
        exitCode: code,
        stopped: stopped,
        durationMs: 200,
        folder: '/',
        problem: problem,
      );

  testWidgets('hasil tampil langsung, lalu selesai dan bisa disalin', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('ADB nirkabel, sebagai shell'), findsOne);
    await send(tester, 'df -h');
    expect(ran(), ['jalan 0 df -h']);
    expect(typed(tester), isEmpty);
    expect(find.text('Hentikan'), findsOne);
    repository.terminalSays(0, 'satu\n', errors: 'gagal\n');
    await run(tester, 100);
    expect(find.text('satu', findRichText: true), findsOne);
    final failed = tester.widget<Text>(
      find.byWidgetPredicate(
        (w) => w is Text && w.textSpan?.toPlainText() == 'gagal',
      ),
    );
    expect(failed.textSpan!.style!.color, Neon.failure);
    expect(find.textContaining('2 baris'), findsOne);
    repository.terminalSays(0, '', end: end(code: 1));
    await run(tester, 100);
    expect(find.text('Selesai dalam 0,2 detik, kode keluar 1'), findsOne);
    expect(find.text('Jalankan'), findsOne);
    await shot(tester, 'terminal/hasil');
    await tap(tester, 'Salin');
    expect(copied, ['\$ df -h\nsatu\ngagal']);
  });

  testWidgets('Hentikan dan Ctrl+C mengirim berhenti sekali', (tester) async {
    await open(tester);
    await send(tester, 'logcat');
    await tap(tester, 'Hentikan');
    await tap(tester, 'Ctrl+C');
    expect(repository.terminalCalls.where((c) => c == 'henti').length, 1);
    repository.terminalSays(0, '', end: end(code: 130, stopped: true));
    await run(tester, 100);
    expect(find.text('Dihentikan setelah 0,2 detik'), findsOne);
  });

  testWidgets('perintah berisiko hanya jalan setelah disetujui', (
    tester,
  ) async {
    repository.terminalCheck = (text) => TerminalCheck(
      command: text,
      risks: ['Menghapus Musik beserta datanya'],
      danger: 'Musik: Bagian inti Android.',
    );
    await open(tester);
    await send(tester, 'pm uninstall com.musik');
    expect(find.text('Menghapus Musik beserta datanya.'), findsOne);
    expect(find.textContaining('Bahaya. Musik'), findsOne);
    await shot(tester, 'terminal/konfirmasi');
    await tap(tester, 'Batal');
    expect(ran(), isEmpty);
    expect(typed(tester), 'pm uninstall com.musik');
    await tap(tester, 'Jalankan');
    await tap(tester, 'Jalankan');
    expect(ran(), ['jalan 0 disetujui pm uninstall com.musik']);
  });

  testWidgets('perintah PC dijelaskan tanpa dijalankan', (tester) async {
    repository.terminalCheck = (text) =>
        TerminalCheck(command: text, refusal: 'Ini perintah PC.', risks: []);
    await open(tester);
    await send(tester, 'adb install a.apk');
    expect(find.text('Ini perintah PC.'), findsOne);
    expect(find.text('Buka halaman Izin'), findsNothing);
    expect(ran(), isEmpty);
  });

  testWidgets('jalur gagal memberi alasan dan tombol ke Izin', (tester) async {
    repository.terminalStart = TerminalStart(
      problem: 'Wi-Fi mati.',
      root: false,
      fresh: false,
    );
    await open(tester);
    await send(tester, 'id');
    expect(find.text('Wi-Fi mati.'), findsOne);
    await tap(tester, 'Buka halaman Izin');
    expect(permissions, 1);
  });

  testWidgets('sambungan putus dan sambungan baru dijelaskan', (tester) async {
    await open(tester);
    await send(tester, 'logcat');
    repository.terminalSays(
      0,
      'a',
      end: end(code: null, problem: 'Sambungan terputus.'),
    );
    await run(tester, 100);
    expect(find.text('Sambungan terputus.'), findsOne);
    repository.terminalStart = TerminalStart(
      path: ShellPath.adb,
      root: false,
      fresh: true,
    );
    await send(tester, 'id');
    expect(find.textContaining('mulai dari awal'), findsOne);
    repository.terminalSays(1, '', end: end());
    await run(tester, 100);
  });

  testWidgets('tempelan banyak baris ditunjukkan dulu', (tester) async {
    await open(tester);
    await tester.enterText(find.byType(TextField).first, 'ls\nrm a\n');
    await run(tester, 500);
    expect(typed(tester), isEmpty);
    expect(find.text('Tempelan berisi 2 baris'), findsOne);
    await tap(tester, 'Batal');
    expect(typed(tester), isEmpty);
    await tester.enterText(find.byType(TextField).first, 'ls\nrm a\n');
    await run(tester, 500);
    await tap(tester, 'Masukkan');
    expect(typed(tester), 'ls\nrm a');
    expect(ran(), isEmpty);
  });

  testWidgets('siap pakai dan riwayat hanya mengisi kolom ketik', (
    tester,
  ) async {
    repository.animation = ['0.5', '1', '1'];
    await open(tester);
    await tap(tester, 'Siap pakai');
    await shot(tester, 'terminal/siap');
    await tap(tester, 'Fitur HP');
    await tap(tester, 'Kembalikan');
    expect(typed(tester), contains('window_animation_scale 0.5; '));
    await tap(tester, 'Siap pakai');
    await tap(tester, 'Lihat info');
    await tap(tester, 'Ruang penyimpanan');
    expect(typed(tester), 'df -h /data');
    await tap(tester, 'Riwayat');
    await tap(tester, 'id');
    expect(typed(tester), 'id');
    expect(ran(), isEmpty);
  });

  testWidgets('memilih aplikasi mengisi nama paketnya', (tester) async {
    await open(tester);
    await tap(tester, 'Siap pakai');
    await tap(tester, 'Hapus aplikasi');
    expect(find.text('Pilih aplikasi'), findsOne);
    final offered = (await repository.managedApps()).apps
        .where(AppsFor.change.offers)
        .first;
    await tester.enterText(find.byType(TextField).last, offered.packageName);
    await run(tester, 300);
    await shot(tester, 'terminal/pilih');
    await tap(tester, offered.label);
    expect(typed(tester), 'pm uninstall --user 0 ${offered.packageName}');
    expect(ran(), isEmpty);
  });

  test('penyaring aplikasi dan perintah kebalikan', () {
    final normal = managedApp('Musik', 'a.musik', AppRisk.safe);
    final off = managedApp('Mati', 'a.mati', AppRisk.safe)..enabled = false;
    final core = managedApp('Inti', 'a.inti', AppRisk.danger, locked: 'inti');
    final gone = managedApp(
      'Hilang',
      'a.hilang',
      AppRisk.safe,
      installed: false,
    );
    final own = managedApp('Ini', AppsFor.own, AppRisk.unknown, system: false);
    final all = [normal, off, core, gone, own];
    List<String> offered(AppsFor kind) => [
      for (final app in all)
        if (kind.offers(app)) app.label,
    ];
    expect(offered(AppsFor.change), ['Musik', 'Mati']);
    expect(offered(AppsFor.disable), ['Musik']);
    expect(offered(AppsFor.stop), ['Musik', 'Inti']);
    expect(offered(AppsFor.removed), ['Hilang']);
    expect(offered(AppsFor.disabled), ['Mati']);

    final rows = {
      for (final row in readyCommands(['1', '1', '1']).values.expand((r) => r))
        row.name: row,
    };
    String? back(String name) => rows[name]!.reverse?.fill('a.b');
    expect(back('Hapus aplikasi'), 'cmd package install-existing a.b');
    expect(back('Nonaktifkan aplikasi'), 'pm enable a.b');
    expect(back('Matikan Bluetooth'), 'svc bluetooth enable');
    expect(back('Matikan data seluler'), 'svc data enable');
    expect(back('Mode gelap'), 'cmd uimode night no');
    expect(back('Kosongkan data'), isNull);
    expect(
      rows['Matikan animasi']!.main.command,
      'settings put global window_animation_scale 0; '
      'settings put global transition_animation_scale 0; '
      'settings put global animator_duration_scale 0',
    );
    expect(
      rows.values.any((row) => row.main.command.contains('wifi')),
      isFalse,
    );
  });

  test('petunjuk Xiaomi hanya untuk penolakan izin', () {
    const refused = ['java.lang.SecurityException: Permission denial'];
    expect(xiaomiHint('settings put global a 0', refused), isNotNull);
    expect(xiaomiHint('settings put global a 0', ['ok']), isNull);
    expect(xiaomiHint('cat a', refused), isNull);
  });

  testWidgets('penjelasan pertama harus disetujui dan menawarkan kunci', (
    tester,
  ) async {
    repository.terminal
      ..noticeSeen = false
      ..hasPattern = true;
    repository.lock
      ..hasPattern = true
      ..mayChange = true;
    await open(tester, size: const Size(360, 900));
    expect(find.textContaining('tidak menangkap semuanya'), findsOne);
    await shot(tester, 'terminal/penjelasan');
    await tap(tester, 'Lindungi Terminal dengan pola kunci aplikasi');
    await tap(tester, 'Saya mengerti');
    expect(
      repository.terminalCalls,
      containsAllInOrder(['mengerti', 'lindungi true']),
    );
  });

  testWidgets('terkunci tidak menampilkan kolom ketik sampai dibuka', (
    tester,
  ) async {
    repository.terminal.locked = true;
    await open(tester);
    expect(find.byType(TextField), findsNothing);
    repository.terminal.locked = false;
    await tap(tester, 'Buka');
    expect(repository.lockChanges, ['ask verify']);
    expect(find.byType(TextField), findsOne);
  });

  testWidgets('keluar saat berjalan ditanya, lalu terminalnya ditutup', (
    tester,
  ) async {
    await open(tester);
    await send(tester, 'logcat');
    await tester.binding.handlePopRoute();
    await run(tester, 400);
    expect(find.text('Hentikan dan keluar?'), findsOne);
    await tap(tester, 'Hentikan');
    await run(tester, 600);
    expect(find.text('masuk'), findsOne);
    expect(repository.terminalCalls.last, 'tutup');
  });

  testWidgets('tampilan tidak bergeser selama dibaca ke atas', (tester) async {
    await open(tester);
    await send(tester, 'logcat');
    repository.terminalSays(0, [for (var i = 0; i < 300; i++) '$i\n'].join());
    await run(tester, 100);
    expect(find.text('299', findRichText: true), findsOne);
    await tester.drag(find.byType(ListView), const Offset(0, 900));
    await run(tester, 600);
    final top = tester.widgetList<RichText>(find.byType(RichText)).toList();
    repository.terminalSays(0, 'baru\n' * 50);
    await run(tester, 200);
    expect(
      tester
          .widgetList<RichText>(find.byType(RichText))
          .map((r) => r.text.toPlainText()),
      top.map((r) => r.text.toPlainText()),
    );
    await tester.tap(find.byTooltip('Ke baris terbaru'));
    await run(tester, 200);
    expect(find.text('baru', findRichText: true), findsWidgets);
    repository.terminalSays(0, '', end: end());
    await run(tester, 100);
  });

  testWidgets('root diberi warna peringatan', (tester) async {
    repository.terminal
      ..path = ShellPath.root
      ..root = true;
    await open(tester);
    expect(find.text('su, sebagai root'), findsOne);
    expect(
      tester.widget<AppBar>(find.byType(AppBar)).backgroundColor,
      Neon.tint(Neon.orange, 0.22),
    );
  });

  testWidgets('berisi hasil tetap utuh di teks besar dan di atas keyboard', (
    tester,
  ) async {
    await open(tester, scale: 2, size: const Size(360, 640));
    await send(tester, 'dumpsys battery');
    repository.terminalSays(0, '${'x' * 400}\n', errors: 'e\n', end: end());
    await run(tester, 200);
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await run(tester, 300);
    expect(tester.takeException(), isNull);
    expectReadable(tester, 'terminal');
    expect(tester.getBottomLeft(find.byType(TextField)).dy, lessThan(380));
  });

  test('riwayat ditelusuri dan ketikan sementara kembali', () async {
    final terminal = TerminalController(repository);
    await terminal.load();
    expect(terminal.browse(older: false, typed: 'x'), isNull);
    expect(terminal.browse(older: true, typed: 'x'), 'df -h');
    expect(terminal.browse(older: true, typed: ''), 'id');
    expect(terminal.browse(older: true, typed: ''), isNull);
    expect(terminal.browse(older: false, typed: ''), 'df -h');
    expect(terminal.browse(older: false, typed: ''), 'x');
    terminal.dispose();
  });
}
