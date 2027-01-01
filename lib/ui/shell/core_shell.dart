import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../access/access_screen.dart';
import '../access/access_widgets.dart';
import '../access/running_screen.dart';
import '../../data/cleaner_repository.dart';
import '../../util/format.dart';
import '../about_screen.dart';
import '../appearance.dart';
import '../appearance_screen.dart';
import '../analyzer/duplicates_screen.dart';
import '../analyzer/overview_screen.dart';
import '../apps/apps_manager_screen.dart';
import '../battery/battery_screen.dart';
import '../cleaner_view_model.dart';
import '../core/core_motion.dart';
import '../core/core_painter.dart';
import '../details_screen.dart';
import '../device/device_screen.dart';
import '../game/game_screen.dart';
import '../history_screen.dart';
import '../history_text.dart';
import '../mode_screen.dart';
import '../permissions_screen.dart';
import '../result_details_screen.dart';
import '../support_screen.dart';
import '../terminal/terminal_screen.dart';
import '../theme.dart';
import '../welcome_screen.dart';
import 'feature_grid.dart';
import 'hold_core.dart';
import 'home_panel.dart';
import 'result_panel.dart';
import 'ring_label.dart';

/// Beranda, Proses, dan Hasil berbagi satu cincin agar animasinya menyambung.
class CoreShell extends StatefulWidget {
  const CoreShell({required this.model, required this.appearance, super.key});
  final CleanerViewModel model;
  final Appearance appearance;

  @override
  State<CoreShell> createState() => _CoreShellState();
}

class _CoreShellState extends State<CoreShell>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final CoreMotion _motion = CoreMotion(this);
  final _scroll = ScrollController();
  late final _changes = Listenable.merge([_model, widget.appearance]);
  double _coreHeight = 0;
  bool _showingAfter = true;
  bool _replayed = false;

  CleanerViewModel get _model => widget.model;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _model.addListener(_followScan);
    _scroll.addListener(_followScroll);
    _begin();
  }

  Future<void> _begin() async {
    await _model.load();
    if (!mounted) return;
    if (_model.welcomeSeen) {
      unawaited(_showFinishedGame());
      return _model.start();
    }
    final ready = _model.refreshPermissions(rescanOnChange: false);
    await _openWelcome(ready: ready);
  }

  Future<void> _openWelcome({Future<void>? ready}) async {
    final scan = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => WelcomeScreen(mode: _model.mode)),
    );
    await _model.closeWelcome();
    await ready;
    if (!mounted) return;
    if (scan ?? false) {
      if (_model.permissionsComplete) return _scanFirst();
      await _openPermissions();
    }
    if (mounted && _model.scan == null) await _model.rescan();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion.setReduced(MediaQuery.disableAnimationsOf(context));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    _model.refreshPermissions();
    unawaited(_showFinishedGame());
  }

  bool _gamesOpen = false;

  /// Hasil main langsung tampil walau layar Mode Gaming sudah tertutup. Selama
  /// layar itu terbuka, hasilnya ditampilkan di sana.
  Future<void> _showFinishedGame() async {
    if (_gamesOpen) return;
    final GameStatus? finished;
    try {
      finished = await _model.repository.finishedGame();
    } on CleanerException {
      return;
    }
    if (finished == null || !mounted || _gamesOpen) return;
    await _openGames(finished);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _model.removeListener(_followScan);
    _scroll.dispose();
    _motion.dispose();
    super.dispose();
  }

  void _followScroll() => _motion.setVisible(_scroll.offset < _coreHeight);

  /// Proses dan hasil memakai cincin di atas, jadi Beranda digulir ke sana dulu.
  Future<void> _toTop() async {
    if (!_scroll.hasClients || _scroll.offset <= 0) return;
    if (MediaQuery.disableAnimationsOf(context)) return _scroll.jumpTo(0);
    await _scroll.animateTo(
      0,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
    );
  }

  bool? _calm;

  /// Warna Beranda mengikuti hasil pindai: tenang bila memang sudah lega.
  void _followScan() {
    final apps = _model.appProgress;
    _motion.setScanning(
      _model.stage == Stage.scanning,
      apps == null || apps.total == 0 ? 0 : apps.done / apps.total,
    );
    if (_model.stage != Stage.home || _model.scanning || _model.scan == null) {
      return;
    }
    if (_calm == _model.isCalm) return;
    _calm = _model.isCalm;
    _motion.settle(calm: _model.isCalm);
  }

  Future<void> _openDetails() async {
    final approved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => DetailsScreen(model: _model)),
    );
    if (approved != true || !mounted) return;
    await _model.approveReview();
    if (mounted) await _clean();
  }

  /// Pemindaian otomatis tidak boleh menyalakan ADB, jadi sisa aplikasi bisa belum terbaca.
  Future<void> _openFiles() async {
    if (_model.orphansWaiting) {
      await _toTop();
      if (!await _model.scanForReview() || !mounted) return;
    }
    await _reviewFiles();
  }

  Future<void> _reviewFiles() => _model.filesOnly(() async {
    final approved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => DetailsScreen(model: _model, filesOnly: true),
      ),
    );
    if (approved != true || !mounted) return;
    _model.approveFiles();
    await _clean();
  });

  Future<void> _scanFirst() async {
    await _toTop();
    final ready = await _model.scanForReview();
    if (ready && mounted) await _openDetails();
  }

  /// Menarik Beranda ke bawah. Permintaan pengguna, jadi boleh menyalakan ADB.
  Future<void> _pull() async {
    await _toTop();
    await _model.scanForReview();
  }

  String? _blocked() {
    if (_model.scanning) return 'Tunggu sampai selesai memindai';
    final scan = _model.scan;
    if (scan == null) return 'Tarik ke bawah untuk memindai lagi';
    if (!_model.nothingToClean) return null;
    if (!_model.includeCache) return 'Pilih dulu di Cache aplikasi';
    return _model.waitingBytes > 0
        ? 'Cache sudah bersih. Pilih File sisa di bawah'
        : 'Tidak ada yang perlu dibersihkan';
  }

  Future<void> _confirmClean() async {
    // Rincian dan Izin sudah menunggu persetujuan sendiri.
    if (_model.gate == CleanGate.ready) {
      final sure = await askFirst(
        context,
        title: 'Bersihkan sekarang?',
        detail: _model.selectedBytes > 0
            ? '${formatBytes(_model.selectedBytes)} akan dihapus.'
            : 'Cache aplikasi akan dihapus.',
        action: 'Bersihkan',
      );
      if (!sure || !mounted || _blocked() != null) return;
    }
    await _clean();
  }

  Future<void> _openResult(CleanResult result) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) =>
          ResultDetailsScreen(result: result, onOpenApp: _model.openAppInfo),
    ),
  );

  Future<void> _openAnalyzer() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => OverviewScreen(
          repository: _model.repository,
          onPermissions: _openPermissions,
          cacheOnly: () => _model.cacheOnly,
          onMode: _openMode,
        ),
      ),
    );
    await _afterDeleting(changed);
  }

  Future<void> _openDuplicates() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => DuplicatesScreen(
          repository: _model.repository,
          fresh: true,
          cacheOnly: () => _model.cacheOnly,
          onMode: _openMode,
          onPermissions: _openPermissions,
        ),
      ),
    );
    await _afterDeleting(changed);
  }

  Future<void> _openApps() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AppsManagerScreen(
          repository: _model.repository,
          cacheOnly: () => _model.cacheOnly,
          onMode: _openMode,
          onPermissions: _openPermissions,
        ),
      ),
    );
    await _afterDeleting(changed);
  }

  /// Ruang kosong dan file sisa di Beranda bisa berubah setelah menghapus.
  Future<void> _afterDeleting(bool? changed) async {
    if (mounted) await _model.loadHistory();
    if ((changed ?? false) && mounted) await _model.rescan();
  }

  Future<void> _openSupport() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => SupportScreen(repository: _model.repository),
    ),
  );

  Future<void> _openMode() async {
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => ModeScreen(model: _model)));
    _followScan();
  }

  Future<void> _openGames([GameStatus? finished]) async {
    _gamesOpen = true;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => GameScreen(
          repository: _model.repository,
          onPermissions: _openPermissions,
          finished: finished,
        ),
      ),
    );
    _gamesOpen = false;
  }

  Future<void> _openAccess() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => AccessScreen(repository: _model.repository),
    ),
  );

  Future<void> _openRunning() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => RunningScreen(repository: _model.repository),
    ),
  );

  Future<void> _openBattery() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => BatteryScreen(repository: _model.repository),
    ),
  );

  Future<void> _openDevice() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => DeviceScreen(repository: _model.repository),
    ),
  );

  Future<void> _openTerminal() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => TerminalScreen(
        repository: _model.repository,
        onPermissions: _openPermissions,
      ),
    ),
  );

  Future<void> _openHistory() => Navigator.of(
    context,
  ).push<void>(MaterialPageRoute(builder: (_) => HistoryScreen(model: _model)));

  Future<void> _openAbout() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => AboutScreen(
        version: _model.version,
        onSupport: _openSupport,
        repository: _model.repository,
      ),
    ),
  );

  Future<void> _openAppearance() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => AppearanceScreen(appearance: widget.appearance),
    ),
  );

  Future<void> _openPermissions() => Navigator.of(context).push<void>(
    MaterialPageRoute(builder: (_) => PermissionsScreen(model: _model)),
  );

  Future<void> _clean() async {
    switch (_model.gate) {
      case CleanGate.needsReview:
        return _openDetails();
      case CleanGate.needsPath:
        return _openPermissions();
      case CleanGate.ready:
        break;
    }
    await _toTop();
    if (!mounted) return;
    _calm = null;
    _motion.suck();
    final cleaned = await _model.clean();
    if (!mounted) return;
    _showingAfter = true;
    _replayed = false;
    if (_model.succeeded) {
      await _motion.succeed();
    } else {
      _motion.stop();
    }
    if (cleaned && mounted) _model.showResult();
  }

  void _showAfter(bool after) {
    setState(() {
      _showingAfter = after;
      _replayed = true;
    });
    after && _model.succeeded ? _motion.replay() : _motion.settle(calm: false);
  }

  Future<void> _finish() => _model.finish();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _changes,
      builder: (context, _) => PopScope(
        canPop: _model.stage == Stage.home,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _model.stage == Stage.result) _finish();
        },
        child: Scaffold(body: LayoutBuilder(builder: _layout)),
      ),
    );
  }

  Widget _layout(BuildContext context, BoxConstraints box) {
    final safe = MediaQuery.paddingOf(context);
    const barHeight = 56.0;
    return TweenAnimationBuilder<Offset>(
      // dx ukuran cincin, dy tinggi ruangnya. Cincin mengecil saat bekerja agar
      // pusarannya punya ruang, dan di Hasil agar rincian mendapat tempat.
      tween: Tween(
        end: switch (_model.stage) {
          Stage.result => const Offset(0.72, 0.72),
          Stage.working => const Offset(0.72, 1.25),
          _ => const Offset(1, 1),
        },
      ),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 700),
      curve: Curves.easeInOutCubic,
      builder: (context, scale, _) =>
          _scene(context, box, safe, barHeight, scale),
    );
  }

  Widget _scene(
    BuildContext context,
    BoxConstraints box,
    EdgeInsets safe,
    double barHeight,
    Offset scale,
  ) {
    _motion.effect = widget.appearance.effect;
    final viewport = box.maxHeight - safe.vertical - barHeight;
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final room = viewport - HomePanel.reservedHeight(_model, textScale);
    final full = math.min(
      math.min(box.maxWidth * 0.33, box.maxHeight * 0.19),
      math.max(72, room / 2.75),
    );
    final radius = full * scale.dx;
    final coreHeight = _coreHeight = full * 2.75 * scale.dy;
    final home = _model.stage == Stage.home;
    final center = Offset(
      box.maxWidth / 2,
      safe.top + barHeight + coreHeight / 2,
    );
    return Stack(
      children: [
        Positioned.fill(
          child: AnimatedBuilder(
            animation: _scroll,
            builder: (_, ring) =>
                Transform.translate(offset: Offset(0, -_scrolled), child: ring),
            child: RepaintBoundary(
              child: CustomPaint(
                painter: CorePainter(
                  motion: _motion,
                  center: center,
                  radius: radius,
                ),
              ),
            ),
          ),
        ),
        // Judulnya ikut tergulir, jadi isinya boleh lewat di balik bilah status.
        SafeArea(
          top: false,
          bottom: false,
          child: Column(
            children: [
              Expanded(
                child: ScrollConfiguration(
                  behavior: ScrollConfiguration.of(context)
                      .copyWith(overscroll: false),
                  child: RefreshIndicator(
                    color: Neon.cyan,
                    backgroundColor: Neon.surface,
                    edgeOffset: safe.top,
                    // Kemajuannya tampil di Inti, jadi tandanya segera hilang.
                    onRefresh: () async => unawaited(_pull()),
                    notificationPredicate: (note) => home && note.depth == 0,
                    child: SingleChildScrollView(
                      controller: _scroll,
                      physics: home
                          ? const AlwaysScrollableScrollPhysics()
                          : const NeverScrollableScrollPhysics(),
                      child: Column(
                        children: [
                          SizedBox(height: safe.top),
                          SizedBox(height: barHeight, child: _title(context)),
                          SizedBox(
                            height: coreHeight,
                            child: HoldCore(
                              radius: radius,
                              enabled: home,
                              blocked: _blocked,
                              plain: _motion.plain,
                              purpose: _model.gate == CleanGate.needsPath
                                  ? 'membuka Izin'
                                  : 'membersihkan',
                              onProgress: _motion.setPress,
                              onHeld: () {
                                _motion.explode();
                                unawaited(_clean());
                              },
                              onConfirm: _confirmClean,
                              onRescan: _pull,
                              builder: (context, hint, asked) =>
                                  AnimatedBuilder(
                                    animation: _motion.pressing,
                                    builder: (_, label) => Transform.scale(
                                      scale: _motion.labelScale,
                                      child: label,
                                    ),
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: RingLabel(
                                        model: _model,
                                        width: radius * 1.35,
                                        hint: hint,
                                        asked: asked,
                                      ),
                                    ),
                                  ),
                            ),
                          ),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 320),
                            layoutBuilder: (current, previous) => Stack(
                              alignment: Alignment.topCenter,
                              children: [...previous, ?current],
                            ),
                            child: KeyedSubtree(
                              key: ValueKey(_model.stage),
                              child: home
                                  ? _panel()
                                  : SizedBox(
                                      height: math.max(
                                        0,
                                        viewport - coreHeight,
                                      ),
                                      child: _model.stage == Stage.result
                                          ? _panel()
                                          : Align(
                                              alignment: Alignment.bottomCenter,
                                              child: _panel(),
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
            ],
          ),
        ),
        if (home)
          Positioned(
            top: safe.top + (barHeight - 48) / 2,
            right: safe.right + 8,
            child: _menu(),
          ),
      ],
    );
  }

  double get _scrolled =>
      _model.stage == Stage.home && _scroll.hasClients ? _scroll.offset : 0;

  List<Feature> _features() {
    final scan = _model.scan;
    final entries = _model.history?.entries ?? const [];
    final entry = entries.isEmpty ? null : entries.first;
    final last = _model.lastResult;
    final chosen = _model.selectedPaths.length;
    final files = scan?.files.length ?? 0;
    return [
      Feature(
        icon: Icons.folder_delete_outlined,
        color: Neon.magenta,
        title: 'File sisa',
        detail: scan == null || !scan.filesMeasured
            ? 'Belum terukur'
            : files == 0
            ? 'Tidak ada'
            : chosen > 0
            ? '$chosen dari $files dipilih'
            : '$files ditemukan, ${formatBytes(_model.filesBytes)}',
        onTap: scan == null ? null : _openFiles,
        locked: _model.cacheOnly,
      ),
      Feature(
        icon: Icons.apps,
        color: Neon.cyan,
        title: 'Manajer aplikasi',
        detail: 'Hapus dan pulihkan aplikasi',
        onTap: _openApps,
        locked: _model.cacheOnly,
      ),
      Feature(
        icon: Icons.file_copy_outlined,
        color: Neon.violet,
        title: 'File duplikat',
        detail: 'Cari file yang isinya sama',
        onTap: _openDuplicates,
        locked: _model.cacheOnly,
      ),
      Feature(
        icon: Icons.donut_small_outlined,
        color: Neon.orange,
        title: 'Analisis penyimpanan',
        detail: 'Telusuri isi memori dan kartu SD',
        onTap: _openAnalyzer,
        locked: _model.cacheOnly,
      ),
      Feature(
        icon: Icons.tune,
        color: Neon.magenta,
        title: 'Izin aplikasi',
        detail: 'Autostart, jaringan, dan kunci',
        onTap: _openAccess,
      ),
      Feature(
        icon: Icons.monitor_heart_outlined,
        color: Neon.orange,
        title: 'Aplikasi berjalan',
        detail: 'RAM, CPU, dan layanan',
        onTap: _openRunning,
      ),
      Feature(
        icon: Icons.memory,
        color: Neon.cyan,
        title: 'Info HP',
        detail: 'CPU, RAM, baterai, dan layar',
        onTap: _openDevice,
      ),
      Feature(
        icon: Icons.battery_charging_full,
        color: Neon.blue,
        title: 'Info baterai',
        detail: 'Arus dan kesehatan',
        onTap: _openBattery,
      ),
      Feature(
        icon: Icons.sports_esports_outlined,
        color: Neon.violet,
        title: 'Mode Gaming',
        detail: 'Siapkan HP dan ukur FPS',
        onTap: _openGames,
      ),
      Feature(
        icon: Icons.terminal,
        color: Neon.cyan,
        title: 'Terminal ADB',
        detail: 'Jalankan perintah sendiri',
        onTap: _openTerminal,
      ),
      Feature(
        icon: Icons.history,
        color: Neon.blue,
        title: 'Riwayat',
        detail: entry == null
            ? 'Belum ada catatan'
            : [
                formatMoment(entry.startedMs),
                if (entry.interrupted) 'terputus',
                if (entry.shownBytes > 0) formatBytes(entry.shownBytes),
              ].join(', '),
        onTap: _openHistory,
      ),
      Feature(
        icon: _model.cacheOnly ? Icons.shield_outlined : Icons.lock_open,
        color: _model.cacheOnly ? Neon.cyan : Neon.orange,
        title: 'Mode pembersihan',
        detail: modeName(_model.mode),
        onTap: _openMode,
      ),
      Feature(
        icon: Icons.fact_check_outlined,
        color: Neon.cyan,
        title: 'Hasil terakhir',
        detail: last == null
            ? 'Belum ada hasil'
            : formatMoment(last.finishedAtMs),
        onTap: last == null ? null : () => _openResult(last),
      ),
    ];
  }

  /// Sisi kanannya dikosongkan untuk tombol menu yang tetap di tempat.
  Widget _title(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 20, right: 64),
    child: Align(
      alignment: Alignment.centerLeft,
      child: Text(
        'Aktype Clean Pro',
        style: Theme.of(context).textTheme.titleMedium,
      ),
    ),
  );

  Widget _menu() {
    final incomplete =
        _model.permissions != null && !_model.permissionsComplete;
    final button = PopupMenuButton<VoidCallback>(
      tooltip: incomplete ? 'Menu, ada izin yang belum aktif' : 'Menu',
      color: Neon.surface,
      icon: Badge(
        isLabelVisible: incomplete,
        backgroundColor: Neon.orange,
        smallSize: 9,
        child: const Icon(Icons.more_vert),
      ),
      onSelected: (open) => open(),
      itemBuilder: (_) => [
        _menuItem(
          Icons.verified_user_outlined,
          incomplete ? 'Izin (belum lengkap)' : 'Izin',
          _openPermissions,
        ),
        _menuItem(Icons.palette_outlined, 'Tampilan', _openAppearance),
        _menuItem(Icons.rule, 'Yang dihapus dan tidak disentuh', _openWelcome),
        _menuItem(Icons.favorite_border, 'Dukung pengembang', _openSupport),
        _menuItem(Icons.info_outline, 'Tentang aplikasi', _openAbout),
      ],
    );
    // Alasnya menjaga titik tiganya terbaca di atas kartu.
    return Material(
      color: Neon.ink.withValues(alpha: 0.72),
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: SizedBox.square(dimension: 48, child: button),
    );
  }

  /// Ikonnya hanya hiasan; pembaca layar cukup membaca teksnya.
  PopupMenuItem<VoidCallback> _menuItem(
    IconData icon,
    String label,
    VoidCallback? open,
  ) => PopupMenuItem(
    value: open,
    enabled: open != null,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          ExcludeSemantics(
            child: Icon(
              icon,
              size: 24,
              color: open == null ? Neon.textSoft : Neon.cyan,
            ),
          ),
          const SizedBox(width: 14),
          Flexible(child: Text(label)),
        ],
      ),
    ),
  );

  Widget _panel() => switch (_model.stage) {
    Stage.home => HomePanel(
      model: _model,
      onDetails: _openDetails,
      onFiles: _openFiles,
      onPermissions: _openPermissions,
      features: _features(),
    ),
    Stage.scanning || Stage.working => Padding(
      padding: const EdgeInsets.only(bottom: 28),
      child: Text(
        _model.stage == Stage.scanning
            ? 'Hanya memindai. Belum ada yang dihapus.'
            : 'Biarkan aplikasi ini terbuka sampai selesai.',
        style: Theme.of(context).textTheme.bodyMedium,
        textAlign: TextAlign.center,
      ),
    ),
    Stage.result => ResultPanel(
      model: _model,
      showingAfter: _showingAfter,
      replayed: _replayed,
      onShowAfter: _showAfter,
      onDone: _finish,
      onDetails: () => _openResult(_model.result!),
    ),
  };
}
