import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../theme.dart';
import '../widgets.dart';
import 'app_dialogs.dart';

/// Tombol di Riwayat. Hanya muncul bila memang masih ada yang bisa dipulihkan.
class RestoreButton extends StatefulWidget {
  const RestoreButton({
    required this.repository,
    required this.packages,
    super.key,
  });

  final CleanerRepository repository;
  final Set<String> packages;

  @override
  State<RestoreButton> createState() => _RestoreButtonState();
}

class _RestoreButtonState extends State<RestoreButton> {
  List<String> _restorable = const [];
  bool _working = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    try {
      final found = await widget.repository.managedApps();
      if (!mounted) return;
      setState(
        () => _restorable = [
          for (final app in found.apps)
            if (!app.installed && widget.packages.contains(app.packageName))
              app.packageName,
        ],
      );
    } on CleanerException {
      // Tanpa daftar tidak ada yang bisa ditawarkan.
    }
  }

  Future<void> _restore() async {
    setState(() => _working = true);
    try {
      final report = await widget.repository.restoreApps(_restorable);
      await _check();
      if (mounted) await showAppReport(context, report, restored: true);
    } on CleanerException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Gagal: ${e.message}')));
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) => _restorable.isEmpty
      ? const SizedBox()
      : Padding(
          padding: const EdgeInsets.only(top: 20),
          child: NeonButton(
            label: _working
                ? 'Memproses…'
                : 'Pulihkan ${_restorable.length} aplikasi',
            color: Neon.cyan,
            onPressed: _working ? null : _restore,
          ),
        );
}
