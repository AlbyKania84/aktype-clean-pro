import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../about_screen.dart';
import '../analyzer/duplicates_screen.dart';
import '../analyzer/overview_screen.dart';
import '../apps/apps_manager_screen.dart';
import '../cleaner_view_model.dart';
import '../core/core_motion.dart';
import '../core/core_painter.dart';
import '../details_screen.dart';
import '../history_screen.dart';
import '../mode_screen.dart';
import '../permissions_screen.dart';
import '../result_details_screen.dart';
import '../support_screen.dart';
import '../theme.dart';
import '../welcome_screen.dart';
import 'home_panel.dart';
import 'result_panel.dart';
import 'ring_label.dart';

/// Beranda, Proses, dan Hasil berbagi satu cincin agar animasinya menyambung.
class CoreShell extends StatefulWidget {
  const CoreShell({required this.model, super.key});
  final CleanerViewModel model;

  @override
  State<CoreShell> createState() => _CoreShellState();
}

class _CoreShellState extends State<CoreShell>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final CoreMotion _motion = CoreMotion(this);
  bool _showingAfter = true;
  bool _replayed = false;

  CleanerViewModel get _model => widget.model;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _model.addListener(_followScan);
    _begin();
  }

  Future<void> _begin() async {
    await _model.load();
    if (!mounted) return;
    if (_model.welcomeSeen) return _model.start();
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
    if (state == AppLifecycleState.resumed) _model.refreshPermissions();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _model.removeListener(_followScan);
    _motion.dispose();
    super.dispose();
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

  Future<void> _scanFirst() async {
    final ready = await _model.scanForReview();
    if (ready && mounted) await _openDetails();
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

  Future<void> _openHistory() => Navigator.of(
    context,
  ).push<void>(MaterialPageRoute(builder: (_) => HistoryScreen(model: _model)));

  Future<void> _openAbout() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) =>
          AboutScreen(version: _model.version, onSupport: _openSupport),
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
      listenable: _model,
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
    final full = math.min(box.maxWidth * 0.33, box.maxHeight * 0.19);
    final radius = full * scale.dx;
    final coreHeight = full * 2.75 * scale.dy;
    final center = Offset(
      box.maxWidth / 2,
      safe.top + barHeight + coreHeight / 2,
    );
    return Stack(
      children: [
        Positioned.fill(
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
        SafeArea(
          child: Column(
            children: [
              SizedBox(height: barHeight, child: _bar(context)),
              SizedBox(
                height: coreHeight,
                child: Center(
                  child: RingLabel(model: _model, width: radius * 1.35),
                ),
              ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 320),
                  child: KeyedSubtree(
                    key: ValueKey(_model.stage),
                    child:
                        _model.stage == Stage.result ||
                            _model.stage == Stage.home
                        ? _panel()
                        : Align(
                            alignment: Alignment.bottomCenter,
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                              child: _panel(),
                            ),
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _bar(BuildContext context) {
    final home = _model.stage == Stage.home;
    return Padding(
      padding: const EdgeInsets.only(left: 20, right: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Aktype Clean Pro',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          if (home) _menu(),
        ],
      ),
    );
  }

  Widget _menu() {
    final last = _model.lastResult;
    final incomplete =
        _model.permissions != null && !_model.permissionsComplete;
    return PopupMenuButton<VoidCallback>(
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
        _menuItem(
          Icons.donut_small_outlined,
          'Analisis penyimpanan',
          _openAnalyzer,
        ),
        _menuItem(Icons.file_copy_outlined, 'File duplikat', _openDuplicates),
        _menuItem(Icons.apps, 'Manajer aplikasi', _openApps),
        _menuItem(
          Icons.fact_check_outlined,
          'Hasil terakhir',
          last == null ? null : () => _openResult(last),
        ),
        _menuItem(Icons.rule, 'Yang dihapus dan tidak', _openWelcome),
        _menuItem(Icons.favorite_border, 'Dukung pengembang', _openSupport),
        _menuItem(Icons.info_outline, 'Tentang aplikasi', _openAbout),
      ],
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
      onPermissions: _openPermissions,
      onClean: _clean,
      onScan: _scanFirst,
      onMode: _openMode,
      onHistory: _openHistory,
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
