import 'dart:io';

import 'package:aktype_clean_pro/data/cleaner_repository.dart';
import 'package:aktype_clean_pro/main.dart';
import 'package:aktype_clean_pro/ui/appearance.dart';
import 'package:aktype_clean_pro/ui/core/core_motion.dart';
import 'package:aktype_clean_pro/ui/core/hold_effects.dart';
import 'package:aktype_clean_pro/ui/core/warp.dart';
import 'package:aktype_clean_pro/ui/shell/hold_core.dart';
import 'package:aktype_clean_pro/ui/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_repository.dart';
import 'screen_helpers.dart';

Future<void> _openLook(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.more_vert));
  await run(tester, 500);
  await tester.tap(find.text('Tampilan'));
  await run(tester, 800);
}

Future<void> _pick(WidgetTester tester, String name) async {
  await tester.scrollUntilVisible(
    find.text(name),
    120,
    scrollable: find.byType(Scrollable).last,
  );
  await run(tester, 200);
  await tester.tap(find.text(name));
  await run(tester, 200);
}

Color _background(WidgetTester tester) => tester
    .widget<Material>(
      find
          .descendant(
            of: find.byType(Scaffold).last,
            matching: find.byType(Material),
          )
          .first,
    )
    .color!;

SystemUiOverlayStyle _bars(WidgetTester tester) => tester
    .widget<AnnotatedRegion<SystemUiOverlayStyle>>(
      find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first,
    )
    .value;

void main() {
  setUpAll(loadFonts);
  tearDown(() => Neon.use(Palette.dark));

  test('teks dan tanda terbaca di latar dan kartu', () {
    for (final (name, p) in [
      ('gelap', Palette.dark),
      ('amoled', Palette.amoled),
      ('terang', Palette.light),
    ]) {
      for (final under in [p.ink, p.surface]) {
        for (final (what, color) in [
          ('teks', p.text),
          ('teks kedua', p.textSoft),
          ('peringatan', p.warning),
          ('jingga', p.orange),
          ('cyan', p.cyan),
          ('hati-hati', p.careful),
          ('magenta', p.magenta),
        ]) {
          expect(
            contrast(color, under),
            greaterThanOrEqualTo(4.5),
            reason: '$name: $what',
          );
        }
        for (final (what, color) in [
          ('ungu', p.violet),
          ('biru', p.blue),
          ('sistem', p.system),
          ('unduhan', p.downloads),
          ('lain', p.other),
          // Tepi tema Gelap sengaja dibiarkan seperti versi sebelumnya.
          if (p != Palette.dark) ('tepi', p.edge),
        ]) {
          expect(
            contrast(color, under),
            greaterThanOrEqualTo(3),
            reason: '$name: $what',
          );
        }
      }
    }
  });

  test('AMOLED hitam murni, aksennya sama dengan Gelap', () {
    const p = Palette.amoled;
    expect(p.ink, const Color(0xFF000000));
    expect(p.surface, const Color(0xFF000000));
    expect(p.text, Palette.dark.text);
    expect(p.cyan, Palette.dark.cyan);
    expect(p.magenta, Palette.dark.magenta);
    expect(
      p.line.computeLuminance(),
      greaterThan(Palette.dark.line.computeLuminance()),
    );
    Neon.use(p);
    expect(Neon.tint(Neon.magenta, 0.5), const Color(0xFF000000));
    final theme = Neon.theme();
    expect(theme.scaffoldBackgroundColor, const Color(0xFF000000));
    expect(theme.appBarTheme.backgroundColor, const Color(0xFF000000));
    expect(theme.colorScheme.surfaceContainerHigh, const Color(0xFF000000));
  });

  test('tema Gelap tetap seperti versi sebelumnya', () {
    Neon.use(Palette.dark);
    final now = Neon.theme().colorScheme;
    const before = ColorScheme.dark(
      primary: Color(0xFF1FF2D5),
      onPrimary: Color(0xFF04060C),
      secondary: Color(0xFFFF2D88),
      onSecondary: Color(0xFF04060C),
      error: Color(0xFFFF7A2F),
      surface: Color(0xFF04060C),
      onSurface: Color(0xFFF3F7FF),
      onSurfaceVariant: Color(0xFFC3CDE0),
      outline: Color(0xFF26304A),
    );
    expect(now.secondaryContainer, before.secondaryContainer);
    expect(now.onSecondaryContainer, before.onSecondaryContainer);
    expect(now.primaryContainer, before.primaryContainer);
    expect(now.surfaceContainerHigh, before.surfaceContainerHigh);
    expect(now.surfaceContainerHighest, before.surfaceContainerHighest);
    expect(now.surfaceContainerLow, before.surfaceContainerLow);
    expect(now.inverseSurface, before.inverseSurface);
    expect(now.onInverseSurface, before.onInverseSurface);
    expect(now.outline, before.outline);
    expect(now.outlineVariant, before.outlineVariant);
  });

  test('tidak ada warna tetap di luar theme.dart', () {
    final loose =
        [
          for (final file in Directory('lib').listSync(recursive: true))
            if (file is File && file.path.endsWith('.dart'))
              for (final line in file.readAsLinesSync())
                if (RegExp(r'Color\(0x|Colors\.(?!transparent)').hasMatch(line))
                  '${file.uri.pathSegments.last}: ${line.trim()}',
        ].where(
          (line) =>
              !line.startsWith('theme.dart') &&
              // Contoh latar game: setengah terang, setengah gelap.
              !line.startsWith('fps_look_screen.dart'),
        );
    expect(loose, isEmpty);
  });

  test('layar kunci dan layar awal memakai warna yang sama', () {
    String hex(Color c) =>
        c.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase();
    final kotlin = File(
      'android/app/src/main/kotlin/id/abukania/aktype_clean_pro/Appearance.kt',
    ).readAsStringSync();
    for (final (name, p) in [
      ('DARK', Palette.dark),
      ('AMOLED', Palette.amoled),
      ('LIGHT', Palette.light),
    ]) {
      final entry = kotlin
          .split('    $name(\n')[1]
          .split(RegExp(r'(true|false),\n'))[0];
      for (final c in [p.ink, p.text, p.textSoft, p.edge, p.cyan, p.orange]) {
        expect(entry, contains(hex(c)), reason: name);
      }
    }
    String colors(String folder) =>
        File('android/app/src/main/res/$folder/colors.xml').readAsStringSync();
    expect(colors('values'), contains('"amoled">#000000<'));
    expect(colors('values'), contains('"paper">#F4F7FC<'));
    expect(colors('values-night'), contains('"follow_amoled">#000000<'));
  });

  test('pilihan diingat, dan kegagalan menyimpan disebut', () async {
    final repository = FakeRepository();
    final first = Appearance.of(repository);
    first.choose(theme: AppTheme.phone, amoledAtNight: true);
    first.choose(effect: HoldEffect.waves);
    await Future<void>.delayed(Duration.zero);
    final second = Appearance.of(repository);
    await second.load();
    expect(second.theme, AppTheme.phone);
    expect(second.amoledAtNight, isTrue);
    expect(second.effect, HoldEffect.waves);
    expect(second.unsaved, isFalse);

    final broken = Appearance(
      read: () async => throw const CleanerException('ditolak'),
      save: (_) async => throw const CleanerException('ditolak'),
    );
    await broken.load();
    expect(broken.theme, AppTheme.dark);
    broken.choose(theme: AppTheme.light);
    await Future<void>.delayed(Duration.zero);
    expect(broken.theme, AppTheme.light);
    expect(broken.unsaved, isTrue);
  });

  testWidgets('tema langsung berlaku di layar yang terbuka', (tester) async {
    final repository = FakeRepository(reviewed: true);
    await openApp(tester, repository);
    expect(_bars(tester).statusBarIconBrightness, Brightness.light);
    await _openLook(tester);
    await shot(tester, '150_tampilan_gelap');
    await _pick(tester, 'AMOLED');
    expect(_background(tester), const Color(0xFF000000));
    await shot(tester, '150_tampilan_amoled');
    await _pick(tester, 'Terang');
    expect(repository.savedLook.theme, AppTheme.light);
    expect(_background(tester), Palette.light.ink);
    expect(_bars(tester).statusBarIconBrightness, Brightness.dark);
    expect(_bars(tester).systemNavigationBarIconBrightness, Brightness.dark);
    expect(_bars(tester).systemNavigationBarColor, Colors.transparent);
    await shot(tester, '150_tampilan_terang');
    expect(find.text('Pakai AMOLED saat gelap'), findsNothing);
    await tester.pageBack();
    await run(tester, 800);
    expectReadable(tester, 'Beranda');
    await shot(tester, '151_beranda_terang');
    await holdCore(tester, ms: 1900);
    await shot(tester, '151_tahan_terang');
    await run(tester, 800);
  });

  testWidgets('Ikuti HP berganti selagi aplikasi terbuka', (tester) async {
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    final repository = FakeRepository(reviewed: true);
    await openApp(tester, repository);
    expect(Neon.palette, Palette.dark, reason: 'bawaan tidak mengikuti HP');
    await _openLook(tester);
    await _pick(tester, 'Ikuti HP');
    expect(_background(tester), Palette.light.ink);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await run(tester, 200);
    expect(_background(tester), Palette.dark.ink);
    await _pick(tester, 'Pakai AMOLED saat gelap');
    expect(_background(tester), const Color(0xFF000000));
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await run(tester, 200);
    expect(_background(tester), Palette.light.ink);
  });

  testWidgets('contoh bisa ditahan dan tidak pernah membersihkan', (
    tester,
  ) async {
    final repository = FakeRepository(reviewed: true);
    await openApp(tester, repository);
    await _openLook(tester);
    for (final (i, name) in const [
      'Runtuh ke dalam',
      'Cincin terisi',
      'Gelombang menutup',
      'Lompat ruang',
    ].indexed) {
      await _pick(tester, name);
      expect(repository.savedLook.effect, HoldEffect.values[i]);
      await tester.scrollUntilVisible(
        find.byType(HoldCore),
        -120,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.ensureVisible(find.byType(HoldCore).last);
      await run(tester, 200);
      final finger = await tester.startGesture(
        tester.getCenter(find.byType(HoldCore).last),
      );
      await run(tester, 1500);
      await shot(tester, '152_efek_$i');
      await run(tester, 750);
      await finger.up();
      await run(tester, 1200);
      expect(tester.takeException(), isNull, reason: name);
    }
    expect(find.text('Sederhana'), findsNothing);
    expect(find.text('Contoh, tidak membersihkan'), findsOneWidget);
    expect(repository.lastRequest, isNull);
    final page = File('lib/ui/appearance_screen.dart').readAsStringSync();
    expect(page, isNot(contains('CleanerRepository')));
    expect(page, isNot(contains('CleanerViewModel')));
  });

  testWidgets('efek lain tidak mengecilkan cincin dan tetap dua detik', (
    tester,
  ) async {
    final motion = CoreMotion(tester);
    for (final effect in [HoldEffect.ring, HoldEffect.waves, HoldEffect.warp]) {
      motion
        ..effect = effect
        ..setPress(1);
      expect(motion.press, 1);
      expect(motion.ringScale, 1);
      expect(motion.shake, 0);
    }
    expect(HoldCore.time, const Duration(seconds: 2));
    expect(ClosingWaves.locked(0.3), 0);
    expect(ClosingWaves.locked(0.62), 3);
    expect(ClosingWaves.locked(1), 6);
    expect(FillRing.lit(0.5, 0, 35, 72), 1);
    expect(FillRing.lit(0.5, 0, 36, 72), 0);
    await tester.pump();
    motion.dispose();
  });

  test('Lompat ruang: bintang memanjang keluar dan tidak menutupi angka', () {
    for (var i = 0; i < Warp.count; i++) {
      for (final clock in [0.0, 0.7, 31.4]) {
        final rest = Warp.star(i, clock, 0);
        final half = Warp.star(i, clock, 0.5);
        final full = Warp.star(i, clock, 1);
        expect(rest.from, greaterThan(1), reason: 'di luar cincin');
        expect(rest.length, 0);
        expect(half.length, greaterThan(0));
        expect(full.length, greaterThan(half.length));
        expect(full.from, rest.from);
        expect(full.shown, inInclusiveRange(0, 1));
      }
    }
  });

  testWidgets('Lompat ruang melaju menurut waktu, makin cepat saat ditahan', (
    tester,
  ) async {
    final motion = CoreMotion(tester)..effect = HoldEffect.warp;
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final slow = motion.warpClock;
    motion.setPress(1);
    await tester.pump(const Duration(seconds: 1));
    final oneStep = motion.warpClock - slow;
    for (var i = 0; i < 50; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(slow, closeTo(0.09, 0.001));
    expect(oneStep, closeTo(1.89, 0.001));
    expect(motion.warpClock - slow - oneStep, closeTo(oneStep, 0.001));
    motion.dispose();
  });

  testWidgets('tema tersimpan dipakai sejak gambar pertama', (tester) async {
    final repository = FakeRepository(reviewed: true)
      ..savedLook = Look(
        theme: AppTheme.light,
        amoledAtNight: false,
        effect: HoldEffect.ring,
      );
    final appearance = Appearance.of(repository);
    await appearance.load();
    await tester.pumpWidget(
      AktypeApp(repository: repository, appearance: appearance),
    );
    expect(_background(tester), Palette.light.ink);
    await run(tester, 500);
  });
}
