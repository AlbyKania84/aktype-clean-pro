import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../theme.dart';
import '../widgets.dart';
import 'game_text.dart';

const _spots = {
  FpsSpot.topLeft: 'Kiri atas',
  FpsSpot.topCenter: 'Tengah atas',
  FpsSpot.topRight: 'Kanan atas',
  FpsSpot.bottomLeft: 'Kiri bawah',
  FpsSpot.bottomRight: 'Kanan bawah',
  FpsSpot.dragged: 'Hasil geser',
};

/// Ukuran, transparansi, isi, dan posisi angka FPS di atas game.
class FpsLookScreen extends StatefulWidget {
  const FpsLookScreen({
    required this.repository,
    required this.game,
    required this.onSettings,
    super.key,
  });
  final CleanerRepository repository;
  final GameEntry game;
  final ValueChanged<GameSettings> onSettings;

  @override
  State<FpsLookScreen> createState() => _FpsLookScreenState();
}

class _FpsLookScreenState extends State<FpsLookScreen>
    with WidgetsBindingObserver {
  late GameSettings _settings = widget.game.settings;
  FpsLook? _look;
  Uint8List? _picture;
  bool _allowed = true;
  String? _problem;
  int _asked = 0;

  CleanerRepository get _repository => widget.repository;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Izin dan hasil geseran bisa berubah selama aplikasi ini tidak di depan.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _guard(Future<void> Function() work) async {
    try {
      await work();
    } on CleanerException catch (e) {
      if (mounted) setState(() => _problem = e.message);
    }
  }

  Future<void> _load() => _guard(() async {
    final look = await _repository.fpsLook();
    final overview = await _repository.gameOverview();
    if (!mounted) return;
    setState(() => _allowed = overview.overlayAllowed);
    _show(look);
  });

  void _show(FpsLook look) {
    if (!mounted) return;
    setState(() => _look = look);
    final turn = ++_asked;
    unawaited(
      _guard(() async {
        final picture = await _repository.fpsPreview(look, 60, 360);
        // Hanya contoh terbaru yang dipakai.
        if (mounted && turn == _asked) setState(() => _picture = picture);
      }),
    );
  }

  Future<void> _save(FpsLook look) =>
      _guard(() async => _show(await _repository.saveFpsLook(look)));

  Future<void> _toggle(bool on) => _guard(() async {
    final saved = await _repository.saveGameSettings(
      widget.game.packageName,
      GameSettings(
        category: _settings.category,
        categoryChosen: _settings.categoryChosen,
        scale: _settings.scale,
        scaleChosen: _settings.scaleChosen,
        closeApps: _settings.closeApps,
        performance: _settings.performance,
        saverOff: _settings.saverOff,
        overlay: on,
      ),
    );
    if (!mounted) return;
    setState(() => _settings = saved);
    widget.onSettings(saved);
    if (on && !_allowed) await _repository.openOverlaySettings();
  });

  FpsLook _with(
    FpsLook look, {
    int? size,
    int? opacity,
    bool? temperature,
    bool? locked,
    FpsSpot? portrait,
    FpsSpot? landscape,
  }) => FpsLook(
    size: size ?? look.size,
    opacity: opacity ?? look.opacity,
    temperature: temperature ?? look.temperature,
    locked: locked ?? look.locked,
    portrait: portrait ?? look.portrait,
    landscape: landscape ?? look.landscape,
    portraitX: look.portraitX,
    portraitY: look.portraitY,
    landscapeX: look.landscapeX,
    landscapeY: look.landscapeY,
  );

  /// Hasil geseran hanya ada untuk arah layar yang pernah digeser.
  FpsLook _at(FpsLook look, FpsSpot spot) => spot != FpsSpot.dragged
      ? _with(look, portrait: spot, landscape: spot)
      : _with(
          look,
          portrait: look.portraitX == null ? null : spot,
          landscape: look.landscapeX == null ? null : spot,
        );

  @override
  Widget build(BuildContext context) {
    final look = _look;
    return Scaffold(
      appBar: AppBar(title: const Text('Tampilan FPS')),
      body: GameBody(
        behindBar: true,
        child: look == null
            ? Center(
                child: _problem == null
                    ? const CircularProgressIndicator()
                    : Padding(
                        padding: const EdgeInsets.all(20),
                        child: Notice(text: _problem!),
                      ),
              )
            : _content(context, look),
      ),
    );
  }

  Widget _content(BuildContext context, FpsLook look) {
    final text = Theme.of(context).textTheme;
    final moved = look.portraitX != null || look.landscapeX != null;
    final dragged =
        look.portrait == FpsSpot.dragged || look.landscape == FpsSpot.dragged;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32).aboveNav(context),
      children: [
        if (_problem != null) ...[
          Notice(text: _problem!),
          const SizedBox(height: 12),
        ],
        _Example(look: look, picture: _picture),
        const SizedBox(height: 6),
        Text(
          'Contoh di layar mendatar, bukan hasil ukur.',
          style: text.bodyMedium,
        ),
        const SizedBox(height: 12),
        GameSwitch(
          title: 'Tampilkan saat main',
          detail:
              'Untuk ${widget.game.label}. FPS tetap diukur untuk laporan '
              'walau ini dimatikan.',
          value: _settings.overlay,
          onChanged: _toggle,
        ),
        if (_settings.overlay && !_allowed) ...[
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
        const SizedBox(height: 14),
        Text(
          'Pengaturan di bawah ini berlaku untuk semua game.',
          style: text.bodyMedium,
        ),
        const SizedBox(height: 14),
        Text('Ukuran', style: text.bodyLarge),
        const SizedBox(height: 10),
        _Choices(
          labels: const ['Kecil', 'Sedang', 'Besar'],
          chosen: look.size,
          onChosen: (size) => _save(_with(look, size: size)),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(child: Text('Transparansi', style: text.bodyLarge)),
            Text(
              '${100 - look.opacity}%',
              style: text.bodyLarge?.copyWith(color: Neon.cyan),
            ),
          ],
        ),
        Slider(
          value: (100 - look.opacity).toDouble(),
          min: 20,
          max: 70,
          divisions: 10,
          activeColor: Neon.cyan,
          inactiveColor: Neon.line,
          semanticFormatterCallback: (value) =>
              'Transparansi ${value.round()}%',
          onChanged: (value) =>
              _show(_with(look, opacity: 100 - value.round())),
          onChangeEnd: (value) =>
              _save(_with(look, opacity: 100 - value.round())),
        ),
        const SizedBox(height: 10),
        Text('Yang ditampilkan', style: text.bodyLarge),
        const SizedBox(height: 10),
        _Choices(
          labels: const ['FPS saja', 'FPS dan suhu'],
          chosen: look.temperature ? 1 : 0,
          onChosen: (index) => _save(_with(look, temperature: index == 1)),
        ),
        const SizedBox(height: 18),
        Text('Posisi', style: text.bodyLarge),
        const SizedBox(height: 2),
        Text(
          look.locked
              ? 'Posisinya terkunci, jadi hanya bisa dipindah dari sini.'
              : 'Bisa juga digeser langsung di dalam game. Posisi tegak dan '
                    'mendatar diingat terpisah.',
          style: text.bodyMedium,
        ),
        const SizedBox(height: 10),
        _Choices(
          labels: _spots.values.toList(),
          chosen: dragged ? FpsSpot.dragged.index : look.landscape.index,
          enabled: (index) => index != FpsSpot.dragged.index || moved,
          onChosen: (index) => _save(_at(look, FpsSpot.values[index])),
        ),
        const SizedBox(height: 14),
        GameSwitch(
          title: 'Kunci posisi',
          detail: look.locked
              ? 'Semua sentuhan tembus ke game.'
              : 'Sentuhan tepat di angkanya tidak sampai ke game. Kunci '
                    'setelah posisinya pas.',
          value: look.locked,
          onChanged: (on) => _save(_with(look, locked: on)),
        ),
        const Divider(color: Neon.line, height: 1),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () =>
              _guard(() async => _show(await _repository.resetFpsLook())),
          child: const Text('Kembalikan ke awal'),
        ),
      ],
    );
  }
}

/// Setengah terang dan setengah gelap, supaya keterbacaannya terlihat.
class _Example extends StatelessWidget {
  const _Example({required this.look, required this.picture});
  final FpsLook look;
  final Uint8List? picture;

  @override
  Widget build(BuildContext context) {
    final (x, y) = switch (look.landscape) {
      FpsSpot.topLeft => (0.0, 0.0),
      FpsSpot.topCenter => (0.5, 0.0),
      FpsSpot.topRight => (1.0, 0.0),
      FpsSpot.bottomLeft => (0.0, 1.0),
      FpsSpot.bottomRight => (1.0, 1.0),
      FpsSpot.dragged => (look.landscapeX ?? 0.0, look.landscapeY ?? 0.0),
    };
    return Semantics(
      image: true,
      label: 'Contoh tampilan FPS',
      child: AspectRatio(
        aspectRatio: 2,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Neon.line),
            gradient: const LinearGradient(
              colors: [
                Color(0xFFCFE3EE),
                Color(0xFFCFE3EE),
                Color(0xFF12161F),
                Color(0xFF12161F),
              ],
              stops: [0, 0.5, 0.5, 1],
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          alignment: Alignment(x * 2 - 1, y * 2 - 1),
          child: picture == null
              ? null
              : Image.memory(
                  picture!,
                  scale: MediaQuery.devicePixelRatioOf(context),
                  gaplessPlayback: true,
                  excludeFromSemantics: true,
                ),
        ),
      ),
    );
  }
}

class _Choices extends StatelessWidget {
  const _Choices({
    required this.labels,
    required this.chosen,
    required this.onChosen,
    this.enabled,
  });
  final List<String> labels;
  final int chosen;
  final ValueChanged<int> onChosen;
  final bool Function(int index)? enabled;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scale = MediaQuery.textScalerOf(context).scale(10) / 10;
      final most = labels.length == 2 ? 2 : 3;
      final fits = (box.maxWidth / (112 * scale)).floor().clamp(1, most);
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (index, label) in labels.indexed)
            SizedBox(
              width: (box.maxWidth - 8 * (fits - 1)) / fits,
              child: GameChip(
                label: label,
                selected: index == chosen,
                onTap: enabled?.call(index) ?? true
                    ? () => onChosen(index)
                    : null,
              ),
            ),
        ],
      );
    },
  );
}
