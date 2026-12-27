import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../device/device_text.dart';
import '../theme.dart';
import '../widgets.dart';
import 'fps_look_screen.dart';
import 'game_picker_screen.dart';
import 'game_report_screen.dart';
import 'game_ring.dart';
import 'game_settings_screen.dart';
import 'game_text.dart';

/// Memilih game, menyiapkan HP, dan mengakhiri sesi.
class GameScreen extends StatefulWidget {
  const GameScreen({
    required this.repository,
    required this.onPermissions,
    this.finished,
    super.key,
  });
  final CleanerRepository repository;
  final Future<void> Function() onPermissions;

  /// Sesi yang baru berakhir saat layar ini belum terbuka.
  final GameStatus? finished;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with WidgetsBindingObserver {
  GameOverview? _overview;
  GameStatus? _status;
  GameCheck? _check;
  String? _problem;
  bool _routeFailed = false;
  String? _current;
  bool _starting = false;

  /// Gamenya langsung dibuka lagi begitu HP siap.
  bool _resuming = false;
  double _dragged = 0;
  StreamSubscription<GameStatus>? _events;

  CleanerRepository get _repository => widget.repository;
  List<GameEntry> get _games => _overview?.games ?? const [];

  bool get _busy =>
      _starting || (_status != null && _status!.phase != GamePhase.idle);

  int get _index {
    final found = _games.indexWhere((g) => g.packageName == _current);
    return found < 0 ? 0 : found;
  }

  GameEntry? get _game => _games.isEmpty ? null : _games[_index];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _events = _repository.gameStatus().listen(_follow, onError: (Object _) {});
    _begin();
  }

  Future<void> _begin() async {
    await _load();
    final finished = widget.finished;
    if (finished != null && mounted) _showEnd(finished);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _events?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_busy) _load();
  }

  void _follow(GameStatus next) {
    final before = _status?.phase ?? GamePhase.idle;
    setState(() {
      _status = next;
      if (next.phase != GamePhase.idle) {
        _starting = false;
        _current = next.packageName;
      }
    });
    if (next.phase == GamePhase.ready && _resuming) {
      _resuming = false;
      unawaited(_repository.openGame());
    }
    if (next.phase != GamePhase.idle || before == GamePhase.idle) return;
    _resuming = false;
    _load();
    // Sudah ditampilkan di sini, jadi Beranda tidak membukanya lagi.
    unawaited(_repository.finishedGame().then((_) {}, onError: (Object _) {}));
    _showEnd(next);
  }

  void _showEnd(GameStatus end) {
    setState(() {
      _problem = end.problem;
      _routeFailed = end.routeFailed;
    });
    final report = end.report;
    if (report != null) {
      _openReport(report, stillRunning: end.gameRunning ?? true);
    }
  }

  Future<void> _load() async {
    try {
      final overview = await _repository.gameOverview();
      if (!mounted) return;
      setState(() => _overview = overview);
      await _measure();
    } on CleanerException catch (e) {
      if (mounted) setState(() => _problem = e.message);
    }
  }

  Future<void> _measure() async {
    final game = _game;
    if (game == null) return;
    setState(() => _check = null);
    try {
      final check = await _repository.gameCheck(game.packageName);
      if (mounted && _game?.packageName == game.packageName) {
        setState(() => _check = check);
      }
    } on CleanerException {
      // Barisnya tetap menulis bahwa keadaannya belum terbaca.
    }
  }

  void _show(int index) {
    if (_busy || _games.isEmpty) return;
    setState(() {
      _current = _games[index % _games.length].packageName;
      _problem = null;
    });
    _measure();
  }

  Future<void> _start({required bool withMode, bool resume = false}) async {
    final game = _game;
    if (game == null || _busy) return;
    final overview = _overview!;
    if (!overview.usageAccess || !overview.shellReady) {
      return _openPermissions();
    }
    setState(() {
      _starting = true;
      _resuming = resume;
      _problem = null;
      _routeFailed = false;
    });
    String? problem;
    try {
      problem = await _repository.startGame(
        game.packageName,
        withMode: withMode,
        resume: resume,
      );
    } on CleanerException catch (e) {
      problem = e.message;
    }
    if (!mounted || problem == null) return;
    setState(() {
      _starting = false;
      _resuming = false;
      _problem = problem;
    });
  }

  Future<void> _openPermissions() async {
    await widget.onPermissions();
    if (mounted) await _load();
  }

  Future<void> _restore() async {
    final problem = await _repository.retryGameRestore();
    if (!mounted) return;
    setState(() => _problem = problem);
    await _load();
  }

  Future<void> _pick() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => GamePickerScreen(
          repository: _repository,
          title: 'Pilih game',
          load: _repository.gameChoices,
          save: _repository.setGame,
        ),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _openSettings() async {
    final game = _game;
    if (game == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => GameSettingsScreen(
          repository: _repository,
          game: game,
          overlayAllowed: _overview!.overlayAllowed,
        ),
      ),
    );
    if (mounted) await _load();
  }

  /// Bisa dibuka selagi game berjalan; perubahannya langsung berlaku.
  Future<void> _openLook(GameEntry game) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => FpsLookScreen(
          repository: _repository,
          game: game,
          onSettings: (_) {},
        ),
      ),
    );
    if (!mounted) return;
    try {
      final overview = await _repository.gameOverview();
      if (mounted) setState(() => _overview = overview);
    } on CleanerException {
      // Baris lamanya tetap ditampilkan.
    }
  }

  Future<void> _openReport(
    String packageName, {
    bool stillRunning = false,
  }) async {
    final game = _games.where((g) => g.packageName == packageName).firstOrNull;
    final next = await Navigator.of(context).push<NextGame>(
      MaterialPageRoute(
        builder: (_) => GameReportScreen(
          repository: _repository,
          packageName: packageName,
          label: game?.label ?? packageName,
          stillRunning: stillRunning,
        ),
      ),
    );
    if (!mounted || next == null) return;
    setState(() => _current = packageName);
    await _start(withMode: next.withMode, resume: next.resume);
  }

  @override
  Widget build(BuildContext context) {
    final overview = _overview;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mode Gaming'),
        actions: [
          if (_games.isNotEmpty) ...[
            IconButton(
              tooltip: 'Ubah daftar game',
              onPressed: _busy ? null : _pick,
              icon: const Icon(Icons.add),
            ),
            IconButton(
              tooltip: 'Pengaturan game',
              onPressed: _busy ? null : _openSettings,
              icon: const Icon(Icons.tune),
            ),
          ],
        ],
      ),
      body: GameBody(
        child: overview == null
            ? Center(
                child: _problem == null
                    ? const CircularProgressIndicator()
                    : Padding(
                        padding: const EdgeInsets.all(20),
                        child: Notice(text: _problem!),
                      ),
              )
            : _games.isEmpty
            ? _empty(context)
            : _ready(context, overview, _game!),
      ),
    );
  }

  Widget _empty(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
    children: [
      const Icon(Icons.sports_esports_outlined, size: 64, color: Neon.violet),
      const SizedBox(height: 16),
      Text(
        'Belum ada game',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      const SizedBox(height: 8),
      Text(
        'Pilih game yang ingin disiapkan. Mode Gaming menutup aplikasi yang '
        'diam di latar belakang, dan notifikasi tetap masuk.',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyMedium,
      ),
      const SizedBox(height: 28),
      NeonButton(label: 'Pilih game', color: Neon.cyan, onPressed: _pick),
    ],
  );

  Widget _ready(BuildContext context, GameOverview overview, GameEntry game) {
    final status = _status;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            children: [
              if (overview.restoreProblem != null) ...[
                Notice(
                  text:
                      'Setelan HP dari sesi sebelumnya belum kembali: '
                      '${overview.restoreProblem}',
                  action: 'Coba lagi',
                  onTap: _busy ? null : _restore,
                ),
                const SizedBox(height: 12),
              ],
              if (!overview.usageAccess || !overview.shellReady) ...[
                Notice(
                  text: !overview.usageAccess
                      ? 'Akses penggunaan dibutuhkan untuk tahu kapan game '
                            'sedang dibuka.'
                      : 'Jalur pembersih dibutuhkan untuk menutup aplikasi dan '
                            'membaca FPS.',
                  action: 'Buka izin',
                  onTap: _openPermissions,
                ),
                const SizedBox(height: 12),
              ],
              if (_problem != null && _problem != overview.restoreProblem) ...[
                Notice(
                  text: _problem!,
                  action: _routeFailed ? 'Atur jalur' : null,
                  onTap: _routeFailed ? _openPermissions : null,
                ),
                const SizedBox(height: 12),
              ],
              _ring(game, status),
              const SizedBox(height: 12),
              _categories(game),
              ..._rows(game, status),
              FpsLookRow(
                on: game.settings.overlay,
                allowed: overview.overlayAllowed,
                onTap: () => _openLook(game),
              ),
              if (game.lastPlayedMs != null && !_busy)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: TextButton(
                    onPressed: () => _openReport(game.packageName),
                    child: const Text('Laporan terakhir'),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: _action(game, status),
        ),
      ],
    );
  }

  Widget _ring(GameEntry game, GameStatus? status) {
    final phase = status?.phase ?? GamePhase.idle;
    final many = _games.length > 1;
    final text = Theme.of(context).textTheme;
    return Row(
      children: [
        if (many)
          IconButton(
            tooltip: 'Game sebelumnya',
            onPressed: _busy ? null : () => _show(_index - 1),
            icon: const Icon(Icons.chevron_left),
          ),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 292),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragStart: (_) => _dragged = 0,
                onHorizontalDragUpdate: (drag) => _dragged += drag.delta.dx,
                onHorizontalDragEnd: (_) {
                  // Gerakan kecil bukan geseran.
                  if (many && _dragged.abs() > 40) {
                    _show(_index + (_dragged < 0 ? 1 : -1));
                  }
                },
                child: GameRing(
                  progress: switch (phase) {
                    GamePhase.setting => 1 / 3,
                    GamePhase.measuring => 2 / 3,
                    GamePhase.ready || GamePhase.playing => 1,
                    _ => 0,
                  },
                  busy:
                      _busy &&
                      phase != GamePhase.ready &&
                      phase != GamePhase.playing,
                  done: phase == GamePhase.ready || phase == GamePhase.playing,
                  child: Semantics(
                    liveRegion: true,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          game.label,
                          textAlign: TextAlign.center,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          textScaler: MediaQuery.textScalerOf(context)
                              .clamp(maxScaleFactor: 1.2),
                          style: const TextStyle(
                            fontFamily: Neon.display,
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            height: 1.15,
                            color: Neon.text,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          switch (phase) {
                            GamePhase.idle =>
                              _starting
                                  ? 'Menyiapkan HP'
                                  : lastPlayedText(game.lastPlayedMs),
                            GamePhase.connecting => 'Menyambungkan jalur',
                            GamePhase.ready => 'Siap dimainkan',
                            GamePhase.playing => 'Sedang dimainkan',
                            GamePhase.restoring => 'Mengembalikan setelan',
                            _ => 'Menyiapkan HP',
                          },
                          textAlign: TextAlign.center,
                          textScaler: MediaQuery.textScalerOf(context)
                              .clamp(maxScaleFactor: 1.2),
                          style: text.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (many)
          IconButton(
            tooltip: 'Game berikutnya',
            onPressed: _busy ? null : () => _show(_index + 1),
            icon: const Icon(Icons.chevron_right),
          ),
      ],
    );
  }

  /// Hanya kategori yang berisi game. Mengetuknya membuka game pertamanya.
  Widget _categories(GameEntry game) {
    final filled = [
      for (final category in GameCategory.values)
        if (category != GameCategory.none &&
            _games.any((g) => g.settings.category == category))
          category,
    ];
    if (filled.isEmpty) return const SizedBox(height: 4);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: box.maxWidth),
            child: IntrinsicWidth(
              child: Row(
                spacing: 10,
                children: [
                  for (final category in filled)
                    Expanded(
                      child: GameChip(
                        label: category.label,
                        selected: category == game.settings.category,
                        onTap: _busy
                            ? null
                            : () => _show(
                                _games.indexWhere(
                                  (g) => g.settings.category == category,
                                ),
                              ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _rows(GameEntry game, GameStatus? status) {
    final phase = status?.phase ?? GamePhase.idle;
    final check = _check;
    if (status == null || phase == GamePhase.idle) {
      final apps = check?.backgroundApps;
      String? read(String? value) =>
          check == null ? 'Membaca…' : value ?? 'Dibaca saat disiapkan';
      return [
        InfoLine(
          label: 'Aplikasi di latar belakang',
          value: read(apps == null ? null : '$apps aplikasi'),
        ),
        InfoLine(
          label: 'Mode game Android',
          value: read(
            check?.performance == null
                ? null
                : check!.performance!
                ? 'Performa'
                : 'Standar',
          ),
        ),
        InfoLine(
          label: 'RAM kosong',
          value: read(check == null ? null : '${gigabytes(check.freeRam)} GB'),
        ),
        const InfoLine(label: 'Notifikasi', value: 'Tetap masuk'),
      ];
    }
    final changed = status.withMode;
    final waiting = phase == GamePhase.connecting;
    final closed = status.closedApps;
    return [
      InfoLine(
        label: 'Aplikasi di latar belakang',
        value: !changed || !game.settings.closeApps
            ? 'Tidak diubah'
            : waiting
            ? 'Menunggu'
            : closed != null
            ? '$closed ditutup'
            : phase == GamePhase.closing
            ? 'Menutup…'
            : 'Tidak ditutup',
      ),
      InfoLine(
        label: 'Mode game Android',
        value: changed && (waiting || phase == GamePhase.closing)
            ? 'Menunggu'
            : phase == GamePhase.setting
            ? 'Mengatur…'
            : modeResultText(status.mode, status.scale),
      ),
      InfoLine(
        label: 'RAM kosong',
        value: phase == GamePhase.measuring
            ? 'Mengukur…'
            : !changed
            ? 'Tidak diubah'
            : waiting
            ? 'Menunggu'
            : ramChange(status.ramBefore, status.ramAfter),
      ),
      const InfoLine(label: 'Notifikasi', value: 'Tetap masuk'),
    ];
  }

  Widget _action(GameEntry game, GameStatus? status) {
    final phase = status?.phase ?? GamePhase.idle;
    if (phase == GamePhase.ready || phase == GamePhase.playing) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          NeonButton(
            label: phase == GamePhase.ready
                ? 'Buka ${game.label}'
                : 'Kembali ke ${game.label}',
            color: Neon.cyan,
            onPressed: _repository.openGame,
          ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: _repository.endGame,
            child: Text(
              phase == GamePhase.ready ? 'Batal, kembalikan' : 'Selesai main',
            ),
          ),
        ],
      );
    }
    return NeonButton(
      label: phase == GamePhase.restoring
          ? 'Mengembalikan…'
          : phase == GamePhase.connecting
          ? 'Menyambungkan…'
          : _busy
          ? 'Menyiapkan…'
          : 'Siapkan dan main',
      color: Neon.cyan,
      onPressed: _busy ? null : () => _start(withMode: true),
    );
  }
}
