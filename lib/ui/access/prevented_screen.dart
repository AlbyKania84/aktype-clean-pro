import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../theme.dart';
import 'access_widgets.dart';
import 'problem_notice.dart';
import '../widgets.dart';

/// Aplikasi yang pemicu menyalanya dimatikan dari sini.
class PreventedScreen extends StatefulWidget {
  const PreventedScreen({
    required this.repository,
    required this.loads,
    required this.onChanged,
    super.key,
  });
  final CleanerRepository repository;
  final ValueNotifier<LoadOverview?> loads;
  final Future<void> Function() onChanged;

  @override
  State<PreventedScreen> createState() => _PreventedScreenState();
}

class _PreventedScreenState extends State<PreventedScreen> {
  String? _problem;
  bool _working = false;

  Future<void> _allow(PreventedApp app) async {
    setState(() => _working = true);
    String? problem;
    try {
      problem = await widget.repository.allowRestart(app.packageName);
    } on CleanerException catch (e) {
      problem = e.message;
    }
    await widget.onChanged();
    if (!mounted) return;
    setState(() {
      _working = false;
      _problem = problem;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Dicegah menyala')),
    body: ValueListenableBuilder(
      valueListenable: widget.loads,
      builder: (context, load, _) {
        final apps = load?.prevented ?? const <PreventedApp>[];
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 28).aboveNav(context),
          children: [
            AccessHeadline(
              title: '${apps.length} aplikasi',
              detail:
                  'Autostart, latar belakang, dan prioritasnya dibatasi. '
                  'Notifikasinya bisa terlambat atau tidak masuk. Izinkan '
                  'lagi mengembalikannya seperti semula.',
            ),
            if (_problem case final problem?) ProblemNotice(problem),
            for (final app in apps)
              AccessRow(
                key: ValueKey(app.packageName),
                repository: widget.repository,
                packageName: app.packageName,
                label: app.label,
                detail: '',
                trailing: TextButton(
                  onPressed: _working ? null : () => _allow(app),
                  child: const Text(
                    'Izinkan lagi',
                    style: TextStyle(color: Neon.cyan),
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}
