import 'package:aktype_clean_pro/main.dart';
import 'package:aktype_clean_pro/ui/core/collapse.dart';
import 'package:aktype_clean_pro/ui/core/core_motion.dart';
import 'package:aktype_clean_pro/ui/shell/hold_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_repository.dart';
import 'screen_helpers.dart';

void main() {
  setUpAll(loadFonts);

  const ask = 'Tahan 2 detik untuk membersihkan';
  Offset core(WidgetTester tester) => tester.getCenter(find.byType(HoldCore));

  List<String> feels(WidgetTester tester) {
    final felt = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          felt.add('${call.arguments}'.split('.').last);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    return felt;
  }

  testWidgets('baru membersihkan setelah dua detik penuh', (tester) async {
    final repository = FakeRepository(reviewed: true);
    final felt = feels(tester);
    await openApp(tester, repository);
    expect(find.text('Tahan untuk membersihkan'), findsOneWidget);
    final finger = await tester.startGesture(core(tester));
    await run(tester, 1100);
    expect(
      find.text('Tahan untuk membersihkan'),
      findsNothing,
      reason: 'tidak menabrak cincin yang mengecil',
    );
    await shot(tester, '140_tahan_1');
    await run(tester, 800);
    expect(repository.lastRequest, isNull);
    expect(felt, ['lightImpact']);
    await shot(tester, '140_tahan');
    await run(tester, 300);
    expect(repository.lastRequest, isNotNull);
    expect(felt, ['lightImpact', 'heavyImpact']);
    await shot(tester, '140_tahan_3');
    await run(tester, 250);
    await shot(tester, '140_tahan_4');
    await finger.up();
    await run(tester, 5000);
    expect(find.text(ask), findsNothing);
    expect(find.text('Selesai'), findsOneWidget);
  });

  testWidgets('runtuh tanpa loncatan, lalu kembali utuh', (tester) async {
    final motion = CoreMotion(tester);
    addTearDown(motion.dispose);
    motion.setPress(0);
    expect(motion.ringScale, 1);
    motion.setPress(1);
    expect(motion.ringScale, closeTo(Collapse.smallest, 0.001));
    expect(motion.labelScale, closeTo(0.74, 0.001));
    motion
      ..explode()
      ..setPress(0);
    expect(motion.ringScale, closeTo(Collapse.smallest, 0.02));
    expect(motion.hole, closeTo(1, 0.02));
    await run(tester, 1000);
    expect(motion.ringScale, 1);
    expect(motion.hole, 0);
    expect(motion.orbit, 1);
    motion
      ..setReduced(true)
      ..setPress(1)
      ..explode();
    expect(motion.ringScale, 1);
    expect(motion.shake, 0);
  });

  testWidgets('ketukan, geseran, dan guliran tidak membersihkan', (
    tester,
  ) async {
    final repository = FakeRepository(reviewed: true);
    await openApp(tester, repository);
    await tester.tapAt(core(tester));
    await run(tester, 200);
    expect(find.text(ask), findsOneWidget);
    await run(tester, 3200);
    expect(find.text(ask), findsNothing);

    await holdCore(tester, ms: 1800);
    await run(tester, 2500);
    expect(find.text(ask), findsOneWidget);

    final sideways = await tester.startGesture(core(tester));
    await run(tester, 1000);
    await sideways.moveBy(const Offset(200, 0));
    await run(tester, 2500);
    await sideways.up();

    final top = tester.getTopLeft(find.text('Cache aplikasi')).dy;
    final scroll = await tester.startGesture(core(tester));
    await run(tester, 1000);
    await scroll.moveBy(const Offset(0, -40));
    await scroll.moveBy(const Offset(0, -60));
    await run(tester, 2500);
    await scroll.up();
    expect(tester.getTopLeft(find.text('Cache aplikasi')).dy, lessThan(top));
    expect(repository.lastRequest, isNull);
  });

  testWidgets('tetap dua detik bila animasi Android mati', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final repository = FakeRepository(reviewed: true);
    await openApp(tester, repository);
    await holdCore(tester, ms: 1800);
    await run(tester, 600);
    expect(repository.lastRequest, isNull);
    await holdCore(tester);
    expect(repository.lastRequest, isNotNull);
  });

  testWidgets('tidak ada yang dibersihkan: tanpa efek, hanya tulisan', (
    tester,
  ) async {
    final repository = FakeRepository(
      reviewed: true,
      scan: sampleScan(withFiles: false)..apps = [],
    );
    final felt = feels(tester);
    await openApp(tester, repository);
    expect(find.text('Tahan untuk membersihkan'), findsNothing);
    await holdCore(tester);
    await run(tester, 100);
    expect(find.text('Tidak ada yang perlu dibersihkan'), findsOneWidget);
    expect(felt, isEmpty);
    expect(repository.lastRequest, isNull);
  });

  testWidgets('pembaca layar mendapat konfirmasi, bukan harus menahan', (
    tester,
  ) async {
    final repository = FakeRepository(reviewed: true);
    final semantics = tester.ensureSemantics();
    await openApp(tester, repository);
    tester.semantics.tap(find.semantics.byLabel('Bersihkan'));
    await run(tester, 600);
    expect(find.text('Bersihkan sekarang?'), findsOneWidget);
    await tester.tap(find.text('Batal'));
    await run(tester, 600);
    expect(repository.lastRequest, isNull);
    tester.semantics.tap(find.semantics.byLabel('Bersihkan'));
    await run(tester, 600);
    await tester.tap(find.widgetWithText(FilledButton, 'Bersihkan'));
    await run(tester, 600);
    expect(repository.lastRequest, isNotNull);
    await run(tester, 5000);
    semantics.dispose();
  });

  testWidgets('bilah navigasi transparan dan isi terakhir di atasnya', (
    tester,
  ) async {
    await openApp(tester, FakeRepository(reviewed: true));
    tester.view.padding = const FakeViewPadding(top: 80, bottom: 132);
    await run(tester, 300);
    SystemUiOverlayStyle style() => tester
        .widget<AnnotatedRegion<SystemUiOverlayStyle>>(
          find
              .descendant(
                of: find.byType(AktypeApp),
                matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
              )
              .first,
        )
        .value;
    expect(style().systemNavigationBarColor, Colors.transparent);
    expect(style().systemNavigationBarContrastEnforced, isFalse);
    expect(style().systemNavigationBarIconBrightness, Brightness.light);
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -3000),
    );
    await run(tester, 600);
    expect(
      tester.getBottomLeft(find.text('Hasil terakhir')).dy,
      lessThan(screen.height - 48),
    );
    expect(
      tester.getRect(find.byType(SingleChildScrollView).first).bottom,
      screen.height,
    );
    await shot(tester, '141_navigasi');
  });
}
