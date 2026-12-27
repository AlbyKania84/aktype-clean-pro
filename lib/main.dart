import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'data/cleaner_repository.dart';
import 'ui/appearance.dart';
import 'ui/cleaner_view_model.dart';
import 'ui/shell/core_shell.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(_bundledLicenses);
  // Android 15 ke atas sudah memaksanya; versi lama harus diminta.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  final repository = AndroidCleanerRepository();
  final appearance = Appearance.of(repository);
  // Sebelum gambar pertama, supaya tidak berkedip dengan warna yang salah.
  await appearance.load();
  runApp(AktypeApp(repository: repository, appearance: appearance));
}

/// Lisensi yang tidak dikumpulkan Flutter sendiri: huruf dan pustaka Android.
Stream<LicenseEntry> _bundledLicenses() async* {
  const files = {
    'Aktype Clean Pro (GPL-3.0)': 'LICENSE',
    'Oxanium': 'assets/fonts/Oxanium-OFL.txt',
    'Manrope': 'assets/fonts/Manrope-OFL.txt',
    'Universal Android Debloater NG (daftar aplikasi)':
        'assets/licenses/uad-ng-gpl-3.0.txt',
    'Shizuku API': 'assets/licenses/shizuku-api.txt',
    'LibADB Android': 'assets/licenses/libadb-android.txt',
    'Spake2-Java': 'assets/licenses/spake2-java.txt',
    'Conscrypt': 'assets/licenses/conscrypt.txt',
    'Bouncy Castle': 'assets/licenses/bouncy-castle.txt',
  };
  for (final MapEntry(:key, :value) in files.entries) {
    yield LicenseEntryWithLineBreaks([key], await rootBundle.loadString(value));
  }
}

class AktypeApp extends StatefulWidget {
  const AktypeApp({required this.repository, this.appearance, super.key});
  final CleanerRepository repository;

  /// Dibaca sendiri bila belum dimuat.
  final Appearance? appearance;

  @override
  State<AktypeApp> createState() => _AktypeAppState();
}

class _AktypeAppState extends State<AktypeApp> with WidgetsBindingObserver {
  late final _model = CleanerViewModel(widget.repository);

  late final Appearance _appearance;

  @override
  void initState() {
    super.initState();
    _appearance =
        widget.appearance ?? (Appearance.of(widget.repository)..load());
    Neon.use(_wanted);
    _appearance.addListener(_repaint);
    WidgetsBinding.instance.addObserver(this);
  }

  Palette get _wanted => _appearance.palette(
    WidgetsBinding.instance.platformDispatcher.platformBrightness,
  );

  @override
  void didChangePlatformBrightness() => _repaint();

  /// Warna dibaca langsung, bukan lewat Theme.of, jadi semua layar yang sedang
  /// terbuka dibangun dan digambar ulang. Isian dan posisinya tetap.
  void _repaint() {
    final wanted = _wanted;
    if (!mounted || identical(wanted, Neon.palette)) return;
    Neon.use(wanted);
    void renew(Element element) {
      element.markNeedsBuild();
      if (element is RenderObjectElement) element.renderObject.markNeedsPaint();
      element.visitChildren(renew);
    }

    renew(context as Element);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _appearance.removeListener(_repaint);
    if (widget.appearance == null) _appearance.dispose();
    _model.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Aktype Clean Pro',
      debugShowCheckedModeBanner: false,
      theme: Neon.theme(),
      themeAnimationDuration: Duration.zero,
      // Di luar Navigator, jadi berlaku di semua layar.
      builder: (_, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value:
            (Neon.light
                    ? SystemUiOverlayStyle.dark
                    : SystemUiOverlayStyle.light)
                .copyWith(
                  statusBarColor: Colors.transparent,
                  systemNavigationBarColor: Colors.transparent,
                  systemNavigationBarIconBrightness: Neon.light
                      ? Brightness.dark
                      : Brightness.light,
                  systemNavigationBarContrastEnforced: false,
                ),
        child: child!,
      ),
      home: CoreShell(model: _model, appearance: _appearance),
    );
  }
}
