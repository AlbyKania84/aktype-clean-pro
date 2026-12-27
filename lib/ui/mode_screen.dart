import 'package:material_ui/material_ui.dart';

import '../data/cleaner_repository.dart';
import 'cleaner_view_model.dart';
import 'theme.dart';
import 'widgets.dart';

class ModeScreen extends StatefulWidget {
  const ModeScreen({required this.model, super.key});
  final CleanerViewModel model;

  @override
  State<ModeScreen> createState() => _ModeScreenState();
}

class _ModeScreenState extends State<ModeScreen> {
  late CleanMode _choice = widget.model.mode;
  bool _understood = false;
  String? _problem;

  Future<void> _activate() async {
    final problem = await widget.model.setMode(
      _choice,
      understood: _understood,
    );
    if (!mounted) return;
    if (problem == null) return Navigator.of(context).pop();
    setState(() => _problem = problem);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final full = _choice == CleanMode.full;
    final changed = _choice != widget.model.mode;
    return Scaffold(
      appBar: AppBar(title: const Text('Mode pembersihan')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32).aboveNav(context),
        children: [
          _card(
            CleanMode.cacheOnly,
            Icons.lock_outline,
            'Hanya cache',
            'Hanya cache aplikasi yang bisa dihapus. File dan daftar aplikasi '
                'bisa dilihat, tetapi tombol hapusnya dimatikan.',
          ),
          const SizedBox(height: 12),
          _card(
            CleanMode.full,
            Icons.lock_open,
            'Lengkap',
            'Cache, file sisa, folder kosong, serta file dan aplikasi yang '
                'Anda pilih. Tidak ada yang tercentang otomatis.',
          ),
          if (changed && full) ...[
            const SizedBox(height: 24),
            Text('Sebelum mengaktifkan', style: text.titleMedium),
            const SizedBox(height: 6),
            Text(
              'Hanya foto, video, dan audio yang terdaftar di galeri masuk '
              'sampah Android. File lain yang Anda pilih dihapus permanen. '
              'Aplikasi yang Anda hapus kehilangan datanya.',
              style: text.bodyMedium?.copyWith(color: Neon.text),
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              value: _understood,
              onChanged: (value) =>
                  setState(() => _understood = value ?? false),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(
                'Saya paham dan sudah mencadangkan file penting',
                style: text.bodyLarge,
              ),
            ),
          ],
          if (_problem != null) ...[
            const SizedBox(height: 16),
            Notice(text: _problem!),
          ],
          if (changed) ...[
            const SizedBox(height: 20),
            NeonButton(
              label: full
                  ? 'Aktifkan mode Lengkap'
                  : 'Aktifkan mode Hanya cache',
              color: full ? Neon.magenta : Neon.cyan,
              onPressed: full && !_understood ? null : _activate,
            ),
          ],
        ],
      ),
    );
  }

  Widget _card(CleanMode mode, IconData icon, String title, String detail) {
    final text = Theme.of(context).textTheme;
    final chosen = _choice == mode;
    final color = mode == CleanMode.full ? Neon.magenta : Neon.cyan;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: chosen,
      child: Material(
        color: Neon.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: chosen ? color : Neon.line, width: 1.6),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => setState(() {
            _choice = mode;
            _understood = false;
            _problem = null;
          }),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: chosen ? color : Neon.textSoft),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: text.titleMedium),
                      if (widget.model.mode == mode)
                        Text(
                          'Sedang dipakai',
                          style: text.bodyMedium?.copyWith(color: color),
                        ),
                      const SizedBox(height: 4),
                      Text(detail, style: text.bodyMedium),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  chosen
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: chosen ? color : Neon.textSoft,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
