import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../../util/format.dart';
import '../bars.dart';
import '../theme.dart';
import '../widgets.dart';
import 'apps_screen.dart';
import 'category_style.dart';
import 'folder_browser.dart';
import 'folder_screen.dart';
import 'storage_bar.dart';

/// Peta seluruh penyimpanan. Menutup dengan nilai benar bila ada yang dihapus.
class OverviewScreen extends StatefulWidget {
  const OverviewScreen({
    required this.repository,
    required this.onPermissions,
    required this.cacheOnly,
    required this.onMode,
    super.key,
  });

  final CleanerRepository repository;
  final ValueGetter<bool> cacheOnly;
  final Future<void> Function() onMode;
  final Future<void> Function() onPermissions;

  @override
  State<OverviewScreen> createState() => _OverviewScreenState();
}

class _OverviewScreenState extends State<OverviewScreen> {
  late final StreamSubscription<AnalyzeProgress> _subscription;
  StorageOverview? _overview;
  AnalyzeProgress? _progress;
  String? _error;
  bool _busy = false;
  bool _changed = false;

  CleanerRepository get _repository => widget.repository;

  @override
  void initState() {
    super.initState();
    _subscription = _repository.analyzeProgress.listen((progress) {
      if (_busy) setState(() => _progress = progress);
    });
    unawaited(_analyze());
  }

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    if (_busy) unawaited(_repository.cancelAnalysis());
    super.dispose();
  }

  Future<void> _analyze() async {
    setState(() {
      _busy = true;
      _progress = null;
      _error = null;
    });
    StorageOverview? found;
    String? error;
    try {
      found = await _repository.analyzeStorage();
    } on CleanerException catch (e) {
      error = e.message;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
      if (found != null) _overview = found;
    });
    // Dibatalkan sebelum ada hasil: tidak ada yang bisa ditampilkan.
    if (found == null && error == null && _overview == null) _close();
  }

  void _close() => Navigator.of(context).pop(_changed);

  Future<void> _browse(FolderBrowser browser, String title) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => FolderScreen(
          browser: browser,
          title: title,
          cacheOnly: widget.cacheOnly,
          onMode: widget.onMode,
          onDeleted: () async {
            _changed = true;
            await _analyze();
          },
        ),
      ),
    );
    browser.dispose();
  }

  void _openCategory(StorageCategory category) {
    if (category == StorageCategory.apps) {
      Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => AppsScreen(repository: _repository)),
      );
      return;
    }
    _browse(
      FolderBrowser(
        _repository,
        category: category,
        start: category == StorageCategory.downloads
            ? '$storageRoot/Download'
            : storageRoot,
      ),
      category.label,
    );
  }

  @override
  Widget build(BuildContext context) => PopScope<bool>(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _close();
    },
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Analisis penyimpanan'),
        actions: [
          IconButton(
            tooltip: 'Analisis ulang',
            onPressed: _busy ? null : _analyze,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _busy
          ? _working()
          : _overview == null
          ? Padding(
              padding: const EdgeInsets.all(20),
              child: Notice(
                text: 'Gagal: $_error',
                action: 'Coba lagi',
                onTap: _analyze,
              ),
            )
          : _map(_overview!),
    ),
  );

  Widget _working() {
    final progress = _progress;
    final text = Theme.of(context).textTheme;
    final apps = progress?.phase == AnalyzePhase.apps && progress!.total > 0;
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            switch (progress?.phase) {
              null => 'Memulai',
              AnalyzePhase.apps => 'Mengukur aplikasi',
              _ => 'Membaca file',
            },
            style: text.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            progress == null
                ? ''
                : apps
                ? '${progress.done} dari ${progress.total}'
                : '${groupDigits(progress.done)} file ditemukan',
            style: text.bodyMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          // Jumlah file tidak diketahui di awal, jadi tanpa persentase.
          LinearProgressIndicator(
            value: apps ? progress.done / progress.total : null,
            color: Neon.cyan,
            backgroundColor: Neon.line,
            borderRadius: BorderRadius.circular(3),
          ),
          const SizedBox(height: 28),
          NeonButton(
            label: 'Batalkan',
            color: Neon.blue,
            onPressed: _repository.cancelAnalysis,
          ),
        ],
      ),
    );
  }

  Widget _map(StorageOverview overview) {
    final text = Theme.of(context).textTheme;
    final segments = storageSegments(overview);
    final largest = segments.map((s) => s.bytes).reduce(math.max);
    final used = overview.totalBytes - overview.freeBytes;
    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_error != null) Notice(text: 'Gagal: $_error'),
              Text('${formatBytes(used)} terpakai', style: text.headlineSmall),
              Text(
                '${formatBytes(overview.freeBytes)} kosong dari '
                '${formatBytes(overview.totalBytes)}',
                style: text.bodyMedium,
              ),
              const SizedBox(height: 16),
              StorageBar(segments: segments),
              if (!overview.appsMeasured || !overview.filesMeasured) ...[
                const SizedBox(height: 16),
                Notice(
                  text: 'Sebagian belum terukur karena izinnya belum aktif.',
                  action: 'Atur izin',
                  onTap: () async {
                    await widget.onPermissions();
                    if (mounted) await _analyze();
                  },
                ),
              ],
            ],
          ),
        ),
        for (final total in overview.categories)
          _row(
            title: total.category.label,
            detail: total.category == StorageCategory.apps
                ? '${total.count} aplikasi, termasuk data dan cache'
                : countFiles(total.count),
            bytes: total.bytes,
            largest: largest,
            color: total.category.color,
            measured: total.category == StorageCategory.apps
                ? overview.appsMeasured
                : overview.filesMeasured,
            onTap: total.count == 0
                ? null
                : () => _openCategory(total.category),
          ),
        _row(
          title: 'Sistem dan lainnya',
          detail: 'Android dan bagian yang tidak bisa dirinci',
          bytes: overview.systemBytes,
          largest: largest,
          color: systemColor,
        ),
        _row(
          title: 'Kosong',
          bytes: overview.freeBytes,
          largest: largest,
          color: Neon.textSoft,
        ),
        if (overview.filesMeasured)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 12, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinkRow(
                  title: 'File terbesar',
                  detail: '${FolderBrowser.largestLimit} teratas',
                  value: '',
                  onTap: () => _browse(
                    FolderBrowser(_repository, largestOnly: true),
                    'File terbesar',
                  ),
                ),
                LinkRow(
                  title: 'Semua folder',
                  detail: 'Telusuri dari folder paling atas',
                  value: '',
                  onTap: () =>
                      _browse(FolderBrowser(_repository), 'Semua folder'),
                ),
                const SizedBox(height: 12),
                Text(_notes(overview), style: text.bodyMedium),
              ],
            ),
          ),
      ],
    );
  }

  String _notes(StorageOverview overview) => [
    'Semua isi folder Download dihitung sebagai Unduhan, termasuk foto dan '
        'video di dalamnya.',
    if (overview.unreadableFolders > 0)
      '${overview.unreadableFolders} folder tidak bisa dibaca dan masuk ke '
          'Sistem dan lainnya.',
    'Dibaca dalam '
        '${(overview.durationMs / 1000).toStringAsFixed(1).replaceAll('.', ',')}'
        ' detik.',
  ].join('\n');

  Widget _row({
    required String title,
    required int bytes,
    required int largest,
    required Color color,
    String? detail,
    bool measured = true,
    VoidCallback? onTap,
  }) => BreakdownRow(
    title: title,
    detail: measured ? detail : 'Belum terukur',
    value: measured ? formatBytes(bytes) : '–',
    leading: Padding(
      padding: const EdgeInsets.only(left: 12, right: 8),
      child: DecoratedBox(
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        child: const SizedBox.square(dimension: 10),
      ),
    ),
    bar: NeonBar(value: bytes, largest: largest, colors: [color, color]),
    trailing: onTap == null
        ? const SizedBox()
        : const Icon(Icons.chevron_right, color: Neon.textSoft),
    onTap: onTap,
  );
}
