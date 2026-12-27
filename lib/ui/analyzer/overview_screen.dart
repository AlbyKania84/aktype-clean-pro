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
import 'duplicates_screen.dart';
import 'folder_browser.dart';
import 'folder_screen.dart';
import 'shared.dart';
import 'storage_bar.dart';
import 'volume_picker.dart';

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
  late final StreamSubscription<bool> _changes;
  List<StorageVolumeInfo> _volumes = const [];
  StorageVolumeInfo? _volume;

  /// Hasil tiap volume, supaya berpindah pilihan tidak memindai ulang.
  final Map<String, StorageOverview> _overviews = {};
  AnalyzeProgress? _progress;
  String? _error;
  bool _busy = false;
  bool _changed = false;

  CleanerRepository get _repository => widget.repository;
  StorageOverview? get _overview => _overviews[_volume?.root];

  @override
  void initState() {
    super.initState();
    _subscription = _repository.analyzeProgress.listen((progress) {
      if (_busy) setState(() => _progress = progress);
    });
    _changes = _repository.volumeChanges.listen(
      (_) => unawaited(_volumesChanged()),
    );
    unawaited(_analyze());
  }

  Future<void> _volumesChanged() async {
    final List<StorageVolumeInfo> now;
    try {
      now = await _repository.volumes();
    } on CleanerException {
      return;
    }
    if (!mounted || now.isEmpty) return;
    final roots = {for (final volume in now) volume.root};
    final removed = _volume;
    setState(() {
      _volumes = now;
      _overviews.removeWhere((root, _) => !roots.contains(root));
    });
    // Selama memindai, sisi Android yang berhenti dan memberi alasannya.
    if (_busy || removed == null || roots.contains(removed.root)) return;
    if (ModalRoute.of(context)?.isCurrent ?? false) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('${removed.label} dilepas.')));
    }
    await _select(now.first);
  }

  Future<void> _select(StorageVolumeInfo volume) async {
    setState(() {
      _volume = volume;
      _error = null;
    });
    if (_overview == null) await _analyze();
  }

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    unawaited(_changes.cancel());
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
      _volumes = await _repository.volumes();
      // Kartu yang tadinya dipilih bisa saja sudah dilepas.
      _volume = _volumes.firstWhere(
        (volume) => volume.root == _volume?.root,
        orElse: () => _volumes.first,
      );
      if (!mounted) return;
      found = await _repository.analyzeStorage(_volume!.root);
      if (found != null) _volumes = await _repository.volumes();
    } on CleanerException catch (e) {
      error = e.message;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
      if (found != null) _overviews[_volume!.root] = found;
    });
    if (found != null || error != null || _overview != null) return;
    // Dibatalkan: kembali ke volume yang sudah punya hasil, bila ada.
    for (final volume in _volumes) {
      if (_overviews.containsKey(volume.root)) {
        return setState(() => _volume = volume);
      }
    }
    _close();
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

  Future<void> _openDuplicates() async {
    final deleted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => DuplicatesScreen(
          repository: _repository,
          fresh: false,
          cacheOnly: widget.cacheOnly,
          onMode: widget.onMode,
          onPermissions: widget.onPermissions,
        ),
      ),
    );
    if (deleted != true || !mounted) return;
    _changed = true;
    _overviews.clear();
    await _analyze();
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
        volume: _volume!,
        category: category,
        start: category == StorageCategory.downloads
            ? _overview!.downloadsPath
            : null,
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
          ? ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (_volumes.length > 1) _picker(),
                Notice(
                  text: 'Gagal: $_error',
                  action: 'Coba lagi',
                  onTap: _analyze,
                ),
              ],
            )
          : _map(_overview!),
    ),
  );

  Widget _picker() => VolumePicker(
    volumes: _volumes,
    selected: _volume?.root,
    onSelect: _select,
  );

  Widget _working() {
    final progress = _progress;
    final apps = progress?.phase == AnalyzePhase.apps && progress!.total > 0;
    return WorkingView(
      title: switch (progress?.phase) {
        null => 'Memulai',
        AnalyzePhase.apps => 'Mengukur aplikasi',
        _ =>
          _volumes.length > 1 && _volume != null
              ? 'Membaca ${_volume!.label}'
              : 'Membaca file',
      },
      detail: progress == null
          ? ''
          : apps
          ? '${progress.done} dari ${progress.total}'
          : '${groupDigits(progress.done)} file ditemukan',
      // Jumlah file tidak diketahui di awal, jadi tanpa persentase.
      value: apps ? progress.done / progress.total : null,
      onCancel: _repository.cancelAnalysis,
    );
  }

  Widget _map(StorageOverview overview) {
    final text = Theme.of(context).textTheme;
    final segments = storageSegments(overview);
    final largest = segments.map((s) => s.bytes).reduce(math.max);
    final used = overview.totalBytes - overview.freeBytes;
    return ListView(
      padding: const EdgeInsets.only(bottom: 32).aboveNav(context),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_volumes.length > 1) ...[
                _picker(),
                const SizedBox(height: 10),
              ],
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
          title: restLabel(overview),
          detail: holdsApps(overview)
              ? 'Android dan bagian yang tidak bisa dirinci'
              : 'Selisih terukur: folder data aplikasi yang ditutup Android dan '
                    'ruang yang dipakai sistem berkas kartu',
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
                  title: 'File duplikat',
                  detail: 'Sandingkan file yang isinya sama persis',
                  value: '',
                  onTap: _openDuplicates,
                ),
                LinkRow(
                  title: 'File terbesar',
                  detail: '${FolderBrowser.largestLimit} teratas',
                  value: '',
                  onTap: () => _browse(
                    FolderBrowser(
                      _repository,
                      volume: _volume!,
                      largestOnly: true,
                    ),
                    'File terbesar',
                  ),
                ),
                LinkRow(
                  title: 'Semua folder',
                  detail: 'Telusuri dari folder paling atas',
                  value: '',
                  onTap: () => _browse(
                    FolderBrowser(_repository, volume: _volume!),
                    'Semua folder',
                  ),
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
          '${restLabel(overview)}.',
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
