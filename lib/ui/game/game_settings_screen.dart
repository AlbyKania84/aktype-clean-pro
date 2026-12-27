import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../theme.dart';
import '../widgets.dart';
import 'game_picker_screen.dart';
import 'game_text.dart';

/// Setelan satu game. Tiap perubahan langsung tersimpan.
class GameSettingsScreen extends StatefulWidget {
  const GameSettingsScreen({
    required this.repository,
    required this.game,
    required this.overlayAllowed,
    super.key,
  });
  final CleanerRepository repository;
  final GameEntry game;
  final bool overlayAllowed;

  @override
  State<GameSettingsScreen> createState() => _GameSettingsScreenState();
}

class _GameSettingsScreenState extends State<GameSettingsScreen>
    with WidgetsBindingObserver {
  late GameSettings _settings = widget.game.settings;
  late bool _overlayAllowed = widget.overlayAllowed;
  List<GameApp> _kept = const [];
  String? _problem;

  CleanerRepository get _repository => widget.repository;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadKept();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Izin tampil diubah di Pengaturan Android, jadi dibaca lagi saat kembali.
  @override
  Future<void> didChangeAppLifecycleState(AppLifecycleState state) async {
    if (state != AppLifecycleState.resumed) return;
    try {
      final overview = await _repository.gameOverview();
      if (mounted) setState(() => _overlayAllowed = overview.overlayAllowed);
    } on CleanerException {
      // Keadaan lama tetap dipakai.
    }
  }

  Future<void> _loadKept() => _guard(() async {
    final kept = await _repository.keptApps();
    if (mounted) {
      setState(() => _kept = kept.where((app) => app.selected).toList());
    }
  });

  Future<void> _guard(Future<void> Function() work) async {
    try {
      await work();
    } on CleanerException catch (e) {
      if (mounted) setState(() => _problem = e.message);
    }
  }

  Future<void> _save({
    GameCategory? category,
    int? scale,
    bool? closeApps,
    bool? performance,
    bool? saverOff,
    bool? overlay,
  }) => _guard(() async {
    final saved = await _repository.saveGameSettings(
      widget.game.packageName,
      GameSettings(
        category: category ?? _settings.category,
        categoryChosen: category != null || _settings.categoryChosen,
        scale: scale ?? _settings.scale,
        scaleChosen: scale != null || _settings.scaleChosen,
        closeApps: closeApps ?? _settings.closeApps,
        performance: performance ?? _settings.performance,
        saverOff: saverOff ?? _settings.saverOff,
        overlay: overlay ?? _settings.overlay,
      ),
    );
    if (mounted) setState(() => _settings = saved);
  });

  Future<void> _setOverlay(bool on) async {
    await _save(overlay: on);
    if (on && !_overlayAllowed) await _repository.openOverlaySettings();
  }

  Future<void> _chooseCategory() async {
    final chosen = await showModalBottomSheet<GameCategory>(
      context: context,
      backgroundColor: Neon.surface,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final category in GameCategory.values)
              ListTile(
                title: Text(category.label),
                subtitle: Text(category.detail),
                selected: category == _settings.category,
                selectedColor: Neon.cyan,
                trailing: category == _settings.category
                    ? const Icon(Icons.check)
                    : null,
                onTap: () => Navigator.of(context).pop(category),
              ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
    if (chosen != null) await _save(category: chosen);
  }

  Future<void> _release(GameApp app) => _guard(() async {
    await _repository.setKept(app.packageName, false);
    await _loadKept();
  });

  Future<void> _addKept() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => GamePickerScreen(
          repository: _repository,
          title: 'Tidak pernah ditutup',
          load: _repository.keptApps,
          save: _repository.setKept,
        ),
      ),
    );
    if (mounted) await _loadKept();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final sharp = _settings.performance;
    return Scaffold(
      appBar: AppBar(title: Text(widget.game.label)),
      body: GameBody(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            if (_problem != null) ...[
              Notice(text: _problem!),
              const SizedBox(height: 12),
            ],
            InkWell(
              onTap: _chooseCategory,
              borderRadius: BorderRadius.circular(12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 52),
                child: Row(
                  children: [
                    Expanded(child: Text('Kategori', style: text.bodyLarge)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _settings.category.label,
                        textAlign: TextAlign.right,
                        style: text.bodyLarge?.copyWith(color: Neon.cyan),
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: Neon.textSoft),
                  ],
                ),
              ),
            ),
            const Divider(color: Neon.line, height: 1),
            const SizedBox(height: 16),
            Text('Ketajaman gambar', style: text.bodyLarge),
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (context, box) {
                final scale = MediaQuery.textScalerOf(context).scale(10) / 10;
                final columns = box.maxWidth / (74 * scale) >= 4 ? 4 : 2;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final step in sharpnessSteps)
                      SizedBox(
                        width: (box.maxWidth - 8 * (columns - 1)) / columns,
                        child: GameChip(
                          label: sharpnessName(step),
                          selected: sharp
                              ? step == _settings.scale
                              : step == 100,
                          onTap: sharp ? () => _save(scale: step) : null,
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 10),
            Text(
              sharp
                  ? sharpnessNote(_settings.scale)
                  : 'Mengubah ketajaman butuh Mode performa Android.',
              style: text.bodyMedium,
            ),
            const SizedBox(height: 14),
            _Switch(
              title: 'Tutup aplikasi latar',
              detail: 'Memberi game lebih banyak RAM',
              value: _settings.closeApps,
              onChanged: (on) => _save(closeApps: on),
            ),
            _Switch(
              title: 'Mode performa Android',
              detail: 'Hanya berpengaruh di game yang mendukung',
              value: _settings.performance,
              onChanged: (on) => _save(performance: on),
            ),
            _Switch(
              title: 'Matikan penghemat baterai',
              detail: 'Menyala lagi setelah selesai main',
              value: _settings.saverOff,
              onChanged: (on) => _save(saverOff: on),
            ),
            _Switch(
              title: 'Tampilkan FPS dan suhu',
              detail: 'Suhu baterai, kecil di pojok layar saat main',
              value: _settings.overlay,
              onChanged: _setOverlay,
            ),
            if (_settings.overlay && !_overlayAllowed) ...[
              Notice(
                text:
                    'Izin tampil di atas aplikasi lain belum diberikan, jadi '
                    'angkanya belum muncul.',
                action: 'Buka izin',
                onTap: _repository.openOverlaySettings,
              ),
              const SizedBox(height: 14),
            ],
            const Divider(color: Neon.line, height: 1),
            const SizedBox(height: 16),
            Text('Tidak pernah ditutup', style: text.bodyLarge),
            const SizedBox(height: 2),
            Text(
              'Agar pesan dan panggilan tetap masuk. Berlaku untuk semua game.',
              style: text.bodyMedium,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final app in _kept)
                  Chip(
                    label: Text(app.label),
                    labelStyle: text.bodyLarge?.copyWith(fontSize: 15),
                    backgroundColor: Color.alphaBlend(
                      Neon.cyan.withValues(alpha: 0.1),
                      Neon.ink,
                    ),
                    side: const BorderSide(color: Neon.cyan),
                    deleteIconColor: Neon.textSoft,
                    deleteButtonTooltipMessage: 'Lepas ${app.label}',
                    onDeleted: app.fixed ? null : () => _release(app),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.add, size: 18, color: Neon.text),
                  label: const Text('Tambah'),
                  labelStyle: text.bodyLarge?.copyWith(fontSize: 15),
                  backgroundColor: Neon.ink,
                  side: const BorderSide(color: Neon.textSoft),
                  onPressed: _addKept,
                ),
              ],
            ),
            const SizedBox(height: 24),
            const Divider(color: Neon.line, height: 1),
            const SizedBox(height: 16),
            Text('Batas Mode Gaming', style: text.bodyLarge),
            const SizedBox(height: 4),
            Text(
              'Mode ini tidak bisa menaikkan kecepatan CPU dan GPU, '
              'menghilangkan batas panas, atau melewati kecepatan layar. '
              'Menutup aplikasi terutama membantu saat RAM hampir habis.',
              style: text.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}

class _Switch extends StatelessWidget {
  const _Switch({
    required this.title,
    required this.detail,
    required this.value,
    required this.onChanged,
  });
  final String title;
  final String detail;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: Neon.line)),
    ),
    child: SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title, style: Theme.of(context).textTheme.bodyLarge),
      subtitle: Text(detail, style: Theme.of(context).textTheme.bodyMedium),
      activeThumbColor: Neon.cyan,
      activeTrackColor: Neon.cyan.withValues(alpha: 0.2),
      inactiveThumbColor: Neon.textSoft,
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ? Neon.cyan : Neon.textSoft,
      ),
      value: value,
      onChanged: onChanged,
    ),
  );
}
