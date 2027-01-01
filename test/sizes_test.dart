import 'package:aktype_clean_pro/data/cleaner_repository.dart';
import 'package:aktype_clean_pro/ui/about_screen.dart';
import 'package:aktype_clean_pro/ui/access/access_screen.dart';
import 'package:aktype_clean_pro/ui/access/lock_tab.dart';
import 'package:aktype_clean_pro/ui/access/running_screen.dart';
import 'package:aktype_clean_pro/ui/analyzer/apps_screen.dart';
import 'package:aktype_clean_pro/ui/analyzer/duplicates_screen.dart';
import 'package:aktype_clean_pro/ui/analyzer/overview_screen.dart';
import 'package:aktype_clean_pro/ui/apps/apps_manager_screen.dart';
import 'package:aktype_clean_pro/ui/apps/trouble_screen.dart';
import 'package:aktype_clean_pro/ui/appearance.dart';
import 'package:aktype_clean_pro/ui/appearance_screen.dart';
import 'package:aktype_clean_pro/ui/battery/battery_screen.dart';
import 'package:aktype_clean_pro/ui/cleaner_view_model.dart';
import 'package:aktype_clean_pro/ui/details_screen.dart';
import 'package:aktype_clean_pro/ui/device/device_screen.dart';
import 'package:aktype_clean_pro/ui/game/fps_look_screen.dart';
import 'package:aktype_clean_pro/ui/game/game_report_screen.dart';
import 'package:aktype_clean_pro/ui/game/game_screen.dart';
import 'package:aktype_clean_pro/ui/history_screen.dart';
import 'package:aktype_clean_pro/ui/mode_screen.dart';
import 'package:aktype_clean_pro/ui/pairing_screen.dart';
import 'package:aktype_clean_pro/ui/permissions_screen.dart';
import 'package:aktype_clean_pro/ui/shell/core_shell.dart';
import 'package:aktype_clean_pro/ui/support_screen.dart';
import 'package:aktype_clean_pro/ui/terminal/ready_commands.dart';
import 'package:aktype_clean_pro/ui/terminal/terminal_screen.dart';
import 'package:aktype_clean_pro/ui/terminal/terminal_sheets.dart';
import 'package:aktype_clean_pro/ui/theme.dart';
import 'package:aktype_clean_pro/ui/welcome_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_repository.dart';
import 'screen_helpers.dart';

/// HP kecil, HP besar dengan lubang kamera dan tiga tombol, layar lipat terbuka, tablet tegak dan rebah.
const _screens = [
  (Size(320, 568), 24.0, 0.0),
  (Size(360, 640), 24.0, 48.0),
  (Size(412, 915), 48.0, 24.0),
  (Size(673, 841), 24.0, 24.0),
  (Size(800, 1280), 24.0, 24.0),
  (Size(1280, 800), 24.0, 48.0),
];

typedef _Build = Widget Function(
  FakeRepository repository,
  CleanerViewModel model,
);

final Map<String, _Build> _pages = {
  'Beranda': (repository, model) =>
      CoreShell(model: model, appearance: Appearance.of(repository)),
  'Tampilan': (repository, _) =>
      AppearanceScreen(appearance: Appearance.of(repository)),
  'Selamat datang': (_, _) => const WelcomeScreen(mode: CleanMode.cacheOnly),
  'Mode': (_, model) => ModeScreen(model: model),
  'Izin': (_, model) => PermissionsScreen(model: model),
  'Sandingkan': (_, model) => PairingScreen(model: model),
  'Izin aplikasi': (repository, _) => AccessScreen(repository: repository),
  'Kunci': (repository, _) =>
      Scaffold(body: LockTab(repository: repository..lock.hasPattern = true)),
  'Aplikasi berjalan': (repository, _) => RunningScreen(repository: repository),
  'Rincian aplikasi berjalan': (repository, _) => RunningAppScreen(
    repository: repository,
    app: repository.load.apps[1],
    loads: ValueNotifier(repository.load),
    onAccess: () async {},
    onStopped: () async {},
  ),
  'Rincian': (_, model) => DetailsScreen(model: model),
  'File sisa': (_, model) => DetailsScreen(model: model, filesOnly: true),
  'Riwayat': (_, model) => HistoryScreen(model: model),
  'Dukung': (repository, _) => SupportScreen(repository: repository),
  'Tentang': (repository, _) =>
      AboutScreen(version: '1.16.0', onSupport: () {}, repository: repository),
  'Analisis': (repository, _) => OverviewScreen(
    repository: repository,
    onPermissions: () async {},
    cacheOnly: () => false,
    onMode: () async {},
  ),
  'Ukuran aplikasi': (repository, _) => AppsScreen(repository: repository),
  'Duplikat': (repository, _) => DuplicatesScreen(
    repository: repository,
    fresh: true,
    cacheOnly: () => false,
    onMode: () async {},
    onPermissions: () async {},
  ),
  'Manajer aplikasi': (repository, _) => AppsManagerScreen(
    repository: repository,
    cacheOnly: () => false,
    onMode: () async {},
    onPermissions: () async {},
  ),
  'Tampilan FPS': (repository, _) => FpsLookScreen(
    repository: repository,
    game: GameEntry(
      packageName: 'g.Uji',
      label: 'Mobile Legends: Bang Bang',
      settings: repository.gameSettings.values.first,
    ),
    onSettings: (_) {},
  ),
  'HP bermasalah': (_, _) => const TroubleScreen(),
  'Info HP': (repository, _) => DeviceScreen(repository: repository),
  'Info baterai': (repository, _) => BatteryScreen(repository: repository),
  'Mode Gaming': (repository, _) =>
      GameScreen(repository: repository, onPermissions: () async {}),
  'Terminal': (repository, _) =>
      TerminalScreen(repository: repository, onPermissions: () async {}),
  'Perintah siap pakai': (repository, _) =>
      Scaffold(body: ReadyDrawer(repository: repository)),
  'Pilih aplikasi': (repository, _) => Scaffold(
    body: AppPicker(
      repository: repository,
      title: 'Hapus aplikasi',
      apps: AppsFor.change,
    ),
  ),
  'Laporan main': (repository, _) => GameReportScreen(
    repository: repository,
    packageName: 'g.Mobile Legends',
    label: 'Mobile Legends',
  ),
};

void main() {
  setUpAll(loadFonts);

  for (final MapEntry(key: name, value: build) in _pages.entries) {
    testWidgets('$name utuh di semua ukuran layar dan teks', (tester) async {
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      tester.view.devicePixelRatio = 1;
      addTearDown(() => Neon.use(Palette.dark));
      // Tata letaknya sama di semua tema, jadi dua tema lain cukup satu ukuran.
      for (final (palette, screens, scales) in [
        (Palette.dark, _screens, const [1.0, 1.3, 2.0]),
        (Palette.light, [_screens[1]], const [1.0, 2.0]),
        (Palette.amoled, [_screens[1]], const [1.0, 2.0]),
      ]) {
        Neon.use(palette);
        for (final (size, top, bottom, scale) in [
          for (final (size, top, bottom) in screens)
            for (final scale in scales) (size, top, bottom, scale),
        ]) {
          tester.view.physicalSize = size;
          tester.view.padding = FakeViewPadding(top: top, bottom: bottom);
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          final repository = FakeRepository(reviewed: true)
            ..entries = sampleHistory()
            ..addGame('Mobile Legends', GameCategory.moba)
            ..reports['g.Mobile Legends'] = GameReports(
              withMode: gameReport(),
              withoutMode: gameReport(withMode: false),
            );
          final model = CleanerViewModel(repository);
          await tester.pumpWidget(
            MaterialApp(
              key: UniqueKey(),
              theme: Neon.theme(),
              home: build(repository, model),
            ),
          );
          await run(tester, 800);
          final where =
              '$name ${palette.brightness.name} ${size.width.round()}x${size.height.round()} ×$scale';
          expect(tester.takeException(), isNull, reason: where);
          expectReadable(tester, where);
          if (size.width == 360 && scale == 1) {
            await shot(
              tester,
              'tema/${palette == Palette.amoled ? 'amoled' : palette.brightness.name}/$name',
            );
          }
          final lists = find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          );
          if (lists.evaluate().isNotEmpty) {
            for (var i = 0; i < 6; i++) {
              await tester.drag(
                lists.last,
                const Offset(0, -400),
                warnIfMissed: false,
              );
              await tester.pump(const Duration(milliseconds: 300));
            }
          }
          expect(tester.takeException(), isNull, reason: '$where, digulir');
          await tester.pumpWidget(const SizedBox());
          model.dispose();
          await tester.pump(const Duration(seconds: 2));
        }
      }
    });
  }
}
