import 'dart:io';
import 'dart:math' as math;

import 'package:aktype_clean_pro/main.dart';
import 'package:aktype_clean_pro/ui/shell/hold_core.dart';
import 'package:aktype_clean_pro/ui/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_repository.dart';

/// Simpan gambar layar ke build/layar dengan:
///   flutter test --update-goldens --dart-define=LAYAR=true
const _capture = bool.fromEnvironment('LAYAR');

Future<void> shot(WidgetTester tester, String name) async {
  if (!_capture) return;
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('../build/layar/$name.png'),
  );
}

Future<void> openApp(WidgetTester tester, FakeRepository repository) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.75;
  tester.view.padding = const FakeViewPadding(top: 80, bottom: 40);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(AktypeApp(repository: repository));
  await run(tester, 1500);
}

Future<void> run(WidgetTester tester, int ms) async {
  for (var t = 0; t < ms; t += 50) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Menahan Inti sampai penuh, seperti pengguna membersihkan.
Future<void> holdCore(WidgetTester tester, {int ms = 2250}) async {
  final finger = await tester.startGesture(
    tester.getCenter(find.byType(HoldCore)),
  );
  await run(tester, ms);
  await finger.up();
  await tester.pump();
}

/// Membuka fitur dari grid di bawah Beranda.
Future<void> openFeature(WidgetTester tester, String name) async {
  await tester.ensureVisible(find.text(name));
  await run(tester, 300);
  await tester.tap(find.text(name));
  await run(tester, 800);
}

/// Menggulir ke bagian atas Beranda.
Future<void> toTop(WidgetTester tester) async {
  await tester.drag(
    find.byType(SingleChildScrollView).first,
    const Offset(0, 3000),
  );
  await run(tester, 600);
}

Future<void> loadFonts() async {
  Future<void> load(String family, String path) async {
    final bytes = File(path).readAsBytesSync();
    await (FontLoader(
      family,
    )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  }

  await load('Oxanium', 'assets/fonts/Oxanium.ttf');
  await load('Manrope', 'assets/fonts/Manrope.ttf');
  final icons = File('build/unit_test_assets/fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) await load('MaterialIcons', icons.path);
}

double contrast(Color a, Color b) {
  final first = a.computeLuminance() + 0.05;
  final second = b.computeLuminance() + 0.05;
  return math.max(first, second) / math.min(first, second);
}

/// Semua tulisan dan ikon yang tampil punya warna, dan terbaca di latar tema.
/// Yang berwarna latar berada di atas tombol berwarna.
void expectReadable(WidgetTester tester, String where) {
  for (final label in tester.widgetList<RichText>(find.byType(RichText))) {
    final words = label.text.toPlainText().trim();
    if (words.isEmpty) continue;
    final color = label.text.style?.color;
    expect(color, isNotNull, reason: '$where: "$words" tanpa warna');
    if (color == Neon.ink) continue;
    // Gambar pengganti ikon aplikasi, sengaja redup di tema Gelap.
    if (color == Palette.dark.edge) continue;
    expect(
      contrast(color!, Neon.ink),
      greaterThanOrEqualTo(3),
      reason: '$where: "$words" $color',
    );
  }
}
