import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../theme.dart';
import '../widgets.dart';
import 'app_detail_screen.dart';
import 'app_dialogs.dart';
import 'app_text.dart';
import 'app_widgets.dart';
import 'trouble_screen.dart';

/// Menghapus aplikasi untuk pengguna ini dan memulihkan aplikasi bawaan.
/// Menutup dengan nilai benar bila ada yang berubah.
class AppsManagerScreen extends StatefulWidget {
  const AppsManagerScreen({
    required this.repository,
    required this.cacheOnly,
    required this.onMode,
    required this.onPermissions,
    super.key,
  });

  final CleanerRepository repository;
  final ValueGetter<bool> cacheOnly;
  final Future<void> Function() onMode;
  final Future<void> Function() onPermissions;

  @override
  State<AppsManagerScreen> createState() => _AppsManagerScreenState();
}

class _AppsManagerScreenState extends State<AppsManagerScreen> {
  final _search = TextEditingController();
  final _chosen = <String>{};
  late final StreamSubscription<AnalyzeProgress> _subscription;
  ManagedApps? _found;
  CleanerException? _error;
  bool _shellReady = true;
  bool _installed = true;
  AppOrigin _origin = AppOrigin.all;
  AppRisk? _risk;
  bool _working = false;
  AnalyzeProgress? _progress;
  bool _changed = false;

  CleanerRepository get _repository => widget.repository;
  List<ManagedApp> get _apps => _found?.apps ?? const [];
  List<ManagedApp> get _removed =>
      _apps.where((app) => !app.installed).toList();

  @override
  void initState() {
    super.initState();
    _subscription = _repository.analyzeProgress.listen((progress) {
      if (_working && progress.phase == AnalyzePhase.manage) {
        setState(() => _progress = progress);
      }
    });
    _search.addListener(() => setState(() {}));
    unawaited(_load());
  }

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    ManagedApps? found;
    CleanerException? error;
    var ready = _shellReady;
    try {
      ready = (await _repository.permissions()).shellReady;
      found = await _repository.managedApps();
    } on CleanerException catch (e) {
      error = e;
    }
    if (!mounted) return;
    setState(() {
      _shellReady = ready;
      _error = error;
      // Daftar lama tidak dipertahankan, karena bisa sudah tidak benar.
      _found = found;
      if (found != null) {
        final selectable = {
          for (final app in found.apps)
            if (_selectable(app)) app.packageName,
        };
        _chosen.retainAll(selectable);
      }
    });
  }

  bool _selectable(ManagedApp app) =>
      app.installed == _installed && (!_installed || app.locked == null);

  void _tab(bool installed) => setState(() {
    _installed = installed;
    _chosen.clear();
    _origin = AppOrigin.all;
    _risk = null;
  });

  void _toggle(ManagedApp app) => setState(() {
    if (!_chosen.remove(app.packageName)) _chosen.add(app.packageName);
  });

  void _say(String message) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _run() async {
    final apps = _apps
        .where((app) => _chosen.contains(app.packageName))
        .toList();
    final restoring = !_installed;
    AppConsent? consent;
    if (!restoring) {
      consent = await confirmRemoval(context, apps);
      if (consent == null || !mounted) return;
    }
    setState(() {
      _working = true;
      _progress = null;
    });
    try {
      final report = restoring
          ? await _repository.restoreApps([
              for (final app in apps) app.packageName,
            ])
          : await _repository.removeApps(consent!.packages, consent.consented);
      if (report.items.any((item) => item.done)) _changed = true;
      await _load();
      if (!mounted) return;
      setState(_chosen.clear);
      await showAppReport(
        context,
        report,
        restored: restoring,
        system: {
          for (final app in apps)
            if (app.system) app.packageName,
        },
      );
    } on CleanerException catch (e) {
      if (mounted) _say('Gagal: ${e.message}');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _mode() async {
    await widget.onMode();
    if (mounted) setState(() {});
  }

  Future<void> _permissions() async {
    await widget.onPermissions();
    if (mounted) await _load();
  }

  void _open(ManagedApp app) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => AppDetailScreen(
        app: app,
        listDate: _found!.listDate,
        repository: _repository,
      ),
    ),
  );

  Future<void> _copyError() async {
    final error = _error!;
    await Clipboard.setData(
      ClipboardData(text: [error.message, ?error.detail].join('\n')),
    );
    if (mounted) _say('Detail disalin');
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: exportRemoved(_removed)));
    if (mounted) _say('Daftar disalin. Simpan di tempat lain.');
  }

  @override
  Widget build(BuildContext context) => PopScope<bool>(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && !_working) Navigator.of(context).pop(_changed);
    },
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Manajer aplikasi'),
        actions: [
          IconButton(
            tooltip: 'Bila HP bermasalah',
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(builder: (_) => const TroubleScreen()),
            ),
            icon: const Icon(Icons.help_outline),
          ),
        ],
      ),
      body: _found == null && _error == null
          ? const Center(
              child: CircularProgressIndicator(semanticsLabel: 'Memuat'),
            )
          : AbsorbPointer(absorbing: _working, child: _body()),
    ),
  );

  Widget _body() {
    final shown = filterApps(
      _apps,
      installed: _installed,
      query: _search.text,
      origin: _origin,
      risk: _risk,
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<bool>(
                style: SegmentedButton.styleFrom(
                  selectedBackgroundColor: Neon.cyan,
                  selectedForegroundColor: Neon.ink,
                ),
                showSelectedIcon: false,
                segments: [
                  const ButtonSegment(value: true, label: Text('Terpasang')),
                  ButtonSegment(
                    value: false,
                    label: Text(
                      _found == null
                          ? 'Sudah dihapus'
                          : 'Sudah dihapus (${_removed.length})',
                    ),
                  ),
                ],
                selected: {_installed},
                onSelectionChanged: (choice) => _tab(choice.single),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _search,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  labelText: 'Cari nama atau paket',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Kosongkan pencarian',
                          onPressed: _search.clear,
                          icon: const Icon(Icons.close),
                        ),
                  isDense: true,
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        if (_error case final error?)
          Expanded(child: _failure(error))
        else
          Expanded(
            child: ListView.builder(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(
                8,
                0,
                16,
                28,
              ).aboveNav(context),
              itemCount: shown.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) return _header(shown.length);
                final app = shown[index - 1];
                return AppRow(
                  key: ValueKey(app.packageName),
                  app: app,
                  repository: _repository,
                  chosen: _chosen.contains(app.packageName),
                  onToggle: _selectable(app) ? () => _toggle(app) : null,
                  onOpen: () => _open(app),
                );
              },
            ),
          ),
        // Selama keyboard terbuka, bilahnya akan menutupi hasil pencarian.
        if (_chosen.isNotEmpty && MediaQuery.viewInsetsOf(context).bottom == 0)
          _bar(),
      ],
    );
  }

  Widget _failure(CleanerException error) => ListView(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 28).aboveNav(context),
    children: [
      Notice(
        text:
            '${error.message}. Membaca daftar tidak menghapus apa pun. Bila terjadi '
            'lagi, salin detailnya untuk dilaporkan.',
      ),
      const SizedBox(height: 16),
      NeonButton(label: 'Coba lagi', color: Neon.cyan, onPressed: _load),
      const SizedBox(height: 8),
      TextButton.icon(
        onPressed: _copyError,
        icon: const Icon(Icons.copy, size: 20),
        label: const Text('Salin detail'),
      ),
    ],
  );

  /// Satu baris yang bisa digeser, supaya daftarnya mendapat tempat.
  Widget _chips(List<Widget> chips) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(spacing: 8, children: chips),
  );

  static BorderSide _chipSide(bool selected) =>
      BorderSide(color: selected ? Neon.cyan : Neon.line, width: 1.4);

  Widget _header(int count) {
    final text = Theme.of(context).textTheme;
    final found = _found;
    // Tiap bagian dibacakan sendiri supaya tombolnya tidak menyatu.
    return Semantics(
      explicitChildNodes: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 0, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!_shellReady) ...[
              Notice(
                text:
                    'Menghapus dan memulihkan perlu Shizuku, ADB bawaan, atau '
                    'root.',
                action: 'Atur izin',
                onTap: _permissions,
              ),
              const SizedBox(height: 8),
            ],
            if (_installed && widget.cacheOnly()) ...[
              Notice(
                text: 'Mode Hanya cache: aplikasi tidak bisa dihapus.',
                action: 'Ubah mode',
                onTap: _mode,
              ),
              const SizedBox(height: 8),
            ],
            if (found != null && found.listSize == 0) ...[
              const Notice(
                text:
                    'Daftar keamanan tidak terbaca, jadi semua aplikasi bawaan '
                    'ditandai Belum dikenal.',
              ),
              const SizedBox(height: 8),
            ],
            if (_installed) ...[
              _chips([
                for (final origin in AppOrigin.values)
                  ChoiceChip(
                    selectedColor: Neon.cyan.withValues(alpha: 0.22),
                    side: _chipSide(_origin == origin),
                    checkmarkColor: Neon.cyan,
                    labelStyle: text.bodyMedium?.copyWith(color: Neon.text),
                    label: Text(origin.label),
                    selected: _origin == origin,
                    onSelected: (_) => setState(() => _origin = origin),
                  ),
              ]),
              _chips([
                for (final risk in AppRisk.values)
                  FilterChip(
                    selectedColor: Neon.cyan.withValues(alpha: 0.22),
                    side: _chipSide(_risk == risk),
                    labelStyle: text.bodyMedium?.copyWith(color: Neon.text),
                    avatar: Icon(risk.icon, color: risk.color, size: 18),
                    showCheckmark: false,
                    label: Text(risk.label),
                    selected: _risk == risk,
                    onSelected: (on) =>
                        setState(() => _risk = on ? risk : null),
                  ),
              ]),
            ] else ...[
              Text(
                'Aplikasi bawaan yang tidak terpasang untuk pengguna ini, '
                'termasuk yang dihapus lewat aplikasi lain atau memang tidak '
                'dipasang pabrik.',
                style: text.bodyMedium,
              ),
              if (_removed.isNotEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _copy,
                    icon: const Icon(Icons.copy, size: 20),
                    label: const Text('Salin daftar'),
                  ),
                ),
            ],
            const SizedBox(height: 8),
            Text(
              count == 0
                  ? _search.text.isEmpty && _risk == null
                        ? 'Tidak ada aplikasi di sini'
                        : 'Tidak ada aplikasi yang cocok'
                  : '$count aplikasi',
              style: text.titleMedium,
            ),
            if (_installed && found != null && found.listSize > 0)
              Text(
                'Tingkat risiko dari daftar UAD-NG, '
                '${listDateText(found.listDate)}. Belum tentu cocok untuk semua '
                'HP.',
                style: text.bodyMedium,
              ),
          ],
        ),
      ),
    );
  }

  Widget _bar() {
    final progress = _progress;
    final blocked = !_shellReady || (_installed && widget.cacheOnly());
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Neon.surface,
        border: Border(top: BorderSide(color: Neon.line)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_chosen.length} aplikasi dipilih',
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                  ),
                  TextButton(
                    onPressed: _working ? null : () => setState(_chosen.clear),
                    child: const Text('Batal pilih'),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              if (blocked) ...[
                Text(
                  _shellReady
                      ? 'Aktifkan mode Lengkap untuk menghapus aplikasi.'
                      : 'Atur izin dulu.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 8),
              ],
              NeonButton(
                label: _working
                    ? progress == null
                          ? 'Memproses…'
                          : 'Memproses ${progress.done + 1} dari '
                                '${progress.total}'
                    : _installed
                    ? 'Tinjau penghapusan'
                    : 'Pulihkan',
                color: _installed ? Neon.magenta : Neon.cyan,
                onPressed: _working || blocked ? null : _run,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
