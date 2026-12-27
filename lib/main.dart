import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'data/cleaner_repository.dart';
import 'ui/cleaner_view_model.dart';
import 'ui/shell/core_shell.dart';
import 'ui/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(_bundledLicenses);
  // Android 15 ke atas sudah memaksanya; versi lama harus diminta.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(AktypeApp(repository: AndroidCleanerRepository()));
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
  const AktypeApp({required this.repository, super.key});
  final CleanerRepository repository;

  @override
  State<AktypeApp> createState() => _AktypeAppState();
}

class _AktypeAppState extends State<AktypeApp> {
  late final _model = CleanerViewModel(widget.repository);

  @override
  void dispose() {
    _model.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Aktype Clean Pro',
      debugShowCheckedModeBanner: false,
      theme: Neon.theme(),
      // Di luar Navigator, jadi berlaku di semua layar.
      builder: (_, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light.copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarContrastEnforced: false,
        ),
        child: child!,
      ),
      home: CoreShell(model: _model),
    );
  }
}
