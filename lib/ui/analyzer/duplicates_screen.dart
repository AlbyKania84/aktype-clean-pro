import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../../util/format.dart';
import '../theme.dart';
import '../widgets.dart';
import 'category_style.dart';
import 'delete_dialogs.dart';
import 'duplicate_card.dart';
import 'duplicate_selection.dart';
import 'shared.dart';

/// File berisi sama persis, disandingkan supaya salinannya bisa dihapus.
/// Menutup dengan nilai benar bila ada yang dihapus.
class DuplicatesScreen extends StatefulWidget {
  const DuplicatesScreen({
    required this.repository,
    required this.fresh,
    required this.cacheOnly,
    required this.onMode,
    required this.onPermissions,
    super.key,
  });

  final CleanerRepository repository;

  /// Salah bila boleh memakai hasil Analisis penyimpanan yang sudah ada.
  final bool fresh;
  final ValueGetter<bool> cacheOnly;
  final Future<void> Function() onMode;
  final Future<void> Function() onPermissions;

  @override
  State<DuplicatesScreen> createState() => _DuplicatesScreenState();
}

class _DuplicatesScreenState extends State<DuplicatesScreen> {
  final _selection = DuplicateSelection();
  late final StreamSubscription<AnalyzeProgress> _subscription;
  late final StreamSubscription<bool> _volumes;
  DuplicateResult? _found;
  DuplicateResult? _shown;
  AnalyzeProgress? _progress;
  String? _error;
  bool _needsPermission = false;
  bool _searching = false;
  bool _working = false;
  bool _changed = false;

  CleanerRepository get _repository => widget.repository;

  @override
  void initState() {
    super.initState();
    _subscription = _repository.analyzeProgress.listen((progress) {
      if (_searching || _working) setState(() => _progress = progress);
    });
    _volumes = _repository.volumeChanges.listen((_) {
      if (!_searching && !_working) unawaited(_dropRemoved());
    });
    unawaited(_search(fresh: widget.fresh));
  }

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    unawaited(_volumes.cancel());
    if (_searching) unawaited(_repository.cancelAnalysis());
    _selection.dispose();
    super.dispose();
  }

  Future<void> _search({required bool fresh}) async {
    setState(() {
      _searching = true;
      _progress = null;
      _error = null;
      _needsPermission = false;
    });
    DuplicateResult? found;
    String? error;
    var allowed = true;
    try {
      allowed = (await _repository.permissions()).allFiles;
      if (allowed && mounted) {
        found = await _repository.findDuplicates(fresh: fresh);
      }
    } on CleanerException catch (e) {
      error = e.message;
    }
    if (!mounted) return;
    setState(() {
      _searching = false;
      _error = error;
      _needsPermission = !allowed;
      if (found != null) {
        _found = found;
        _shown = found;
        _selection.groups = found.groups;
      }
    });
    // Dibatalkan sebelum ada hasil: tidak ada yang bisa ditampilkan.
    if (found == null && error == null && allowed && _found == null) _close();
  }

  /// Salinan di kartu yang dilepas tidak ditampilkan lagi.
  Future<void> _dropRemoved() async {
    final before = _shown;
    if (before == null) return;
    final DuplicateResult now;
    try {
      now = await _repository.currentDuplicates();
    } on CleanerException {
      return;
    }
    if (!mounted || now.volumes.length == before.volumes.length) return;
    final left = {for (final volume in now.volumes) volume.root};
    final removed = before.volumes.where((v) => !left.contains(v.root));
    setState(() {
      _shown = now;
      _selection.groups = now.groups;
    });
    _say('${removed.map((v) => v.label).join(', ')} dilepas.');
  }

  void _close() => Navigator.of(context).pop(_changed);

  void _say(String message) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(message)));

  bool _mayDelete(DuplicateCopy copy) =>
      !(volumeOf(_shown!.volumes, copy.path)?.readOnly ?? false);

  Future<void> _toggle(DuplicateGroup group, DuplicateCopy copy) async {
    final volume = volumeOf(_shown!.volumes, copy.path);
    if (volume != null && volume.readOnly) return _say(readOnlyText(volume));
    if (_selection.toggle(group, copy)) return;
    final approved = await confirmLastCopy(context, group);
    // Daftarnya bisa berganti selama ditanyakan.
    if (approved && mounted && _selection.groups.contains(group)) {
      _selection.takeAll(group);
    }
  }

  Future<void> _open(DuplicateCopy copy) async {
    try {
      final problem = await _repository.openFile(copy.path);
      if (problem != null && mounted) _say(problem);
    } on CleanerException catch (e) {
      if (mounted) _say(e.message);
    }
  }

  Future<void> _delete() async {
    setState(() {
      _working = true;
      _progress = null;
    });
    try {
      final plan = await _repository.planDuplicates(
        _selection.paths,
        emptied: _selection.emptied,
      );
      if (!mounted) return;
      final approved = await confirmDuplicates(context, plan);
      if (!approved || !mounted) return;
      if (!await confirmGone(context, plan) || !mounted) return;
      final report = await _repository.runDuplicates(plan.id);
      if (!mounted) return;
      if (report.deletedCount + report.trashedCount > 0) _changed = true;
      final now = await _repository.currentDuplicates();
      if (!mounted) return;
      setState(() {
        _shown = now;
        _selection.groups = now.groups;
      });
      await showDeleteReport(context, report);
    } on CleanerException catch (e) {
      if (mounted) _say('Gagal: ${e.message}');
    } finally {
      if (mounted) {
        setState(() => _working = false);
        unawaited(_dropRemoved());
      }
    }
  }

  Future<void> _mode() async {
    await widget.onMode();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => PopScope<bool>(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && !_working) _close();
    },
    child: Scaffold(
      appBar: AppBar(
        title: const Text('File duplikat'),
        actions: [
          IconButton(
            tooltip: 'Pindai ulang',
            onPressed: _searching || _working
                ? null
                : () => _search(fresh: true),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _searching
          ? _searchingView()
          : ListenableBuilder(
              listenable: _selection,
              builder: (context, _) => Column(
                children: [
                  Expanded(
                    child: AbsorbPointer(absorbing: _working, child: _list()),
                  ),
                  if (_selection.count > 0)
                    SelectionBar(
                      files: _selection.count,
                      bytes: _selection.bytes,
                      busyLabel: _working ? _busyLabel() : null,
                      cacheOnly: widget.cacheOnly(),
                      onClear: _selection.clear,
                      onMode: _mode,
                      onReview: _delete,
                    ),
                ],
              ),
            ),
    ),
  );

  Widget _searchingView() {
    final progress = _progress;
    final counted = progress != null && progress.total > 0;
    return WorkingView(
      title: switch (progress?.phase) {
        AnalyzePhase.sample => 'Mencari kandidat',
        AnalyzePhase.compare => 'Membandingkan isi file',
        null => 'Memulai',
        _ => 'Membaca file',
      },
      detail: switch (progress?.phase) {
        AnalyzePhase.sample =>
          '${groupDigits(progress!.done)} dari '
              '${groupDigits(progress.total)} file berukuran sama',
        AnalyzePhase.compare =>
          '${formatBytes(progress!.done)} dari ${formatBytes(progress.total)}',
        null => '',
        _ => '${groupDigits(progress!.done)} file ditemukan',
      },
      value: counted ? progress.done / progress.total : null,
      onCancel: _repository.cancelAnalysis,
    );
  }

  String _busyLabel() {
    final progress = _progress;
    if (progress?.phase != AnalyzePhase.verify || progress!.total == 0) {
      return 'Memproses…';
    }
    return 'Memeriksa isi ${progress.done * 100 ~/ progress.total}%';
  }

  Widget _list() {
    final groups = _selection.groups;
    final extra = (_shown?.totalGroups ?? 0) - groups.length;
    return LayoutBuilder(
      builder: (context, box) {
        // Dua kolom hanya bila tiap salinan masih terbaca.
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final columns = (box.maxWidth - 76) / 2 / scale >= 128 ? 2 : 1;
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 28).aboveNav(context),
          itemCount: groups.length + 2,
          itemBuilder: (context, index) {
            if (index == 0) return _header();
            if (index == groups.length + 1) {
              return extra <= 0
                  ? const SizedBox()
                  : Text(
                      '${groupDigits(extra)} kelompok yang lebih kecil belum '
                      'ditampilkan. Hapus sebagian, lalu daftar ini terisi '
                      'lagi.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    );
            }
            final group = groups[index - 1];
            return DuplicateCard(
              key: ValueKey(group.copies.first.path),
              group: group,
              columns: columns,
              repository: _repository,
              volumes: _shown!.volumes,
              isChosen: _selection.isChosen,
              emptied: _selection.isEmptied(group),
              onToggle: (copy) => _toggle(group, copy),
              onOpen: _open,
            );
          },
        );
      },
    );
  }

  /// Hanya kelompok yang tampil, dan satu salinan tiap kelompok tetap disimpan.
  Widget _selectAll() {
    final spare = _selection.spare(_mayDelete);
    if (spare.isEmpty) return const SizedBox();
    final all = _selection.allSpare(_mayDelete);
    return Transform.translate(
      // Sejajar dengan tulisan di atasnya, sentuhannya tetap lebar.
      offset: const Offset(-20, 0),
      child: SelectAllRow(
        detail:
            '${countFiles(spare.length)}, '
            '${formatBytes(spare.values.fold(0, (a, b) => a + b))}. '
            'Satu salinan tiap kelompok disimpan.',
        all: all,
        onTap: () =>
            all ? _selection.clear() : _selection.chooseSpare(_mayDelete),
      ),
    );
  }

  Widget _header() {
    final text = Theme.of(context).textTheme;
    final found = _found;
    final shown = _shown;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_needsPermission)
            Notice(
              text: 'Izin Akses semua file belum aktif.',
              action: 'Atur izin',
              onTap: () async {
                await widget.onPermissions();
                if (mounted) await _search(fresh: true);
              },
            ),
          if (_error != null)
            Notice(
              text: 'Gagal: $_error',
              action: 'Coba lagi',
              onTap: () => _search(fresh: true),
            ),
          if (found != null && shown != null) ...[
            if (shown.totalGroups == 0)
              Text('Tidak ada file duplikat', style: text.headlineSmall)
            else ...[
              Text(
                'Bisa dihemat ${formatBytes(shown.savableBytes)}',
                style: text.headlineSmall,
              ),
              Text(
                '${groupDigits(shown.totalGroups)} kelompok berisi sama '
                'persis. Pilih salinan yang ingin dihapus.',
                style: text.bodyMedium?.copyWith(color: Neon.text),
              ),
            ],
            if (shown.groups.isNotEmpty) _selectAll(),
            const SizedBox(height: 6),
            Text(
              '${countFiles(found.filesRead)} diperiksa dalam '
              '${formatSeconds(found.durationMs)}.'
              '${found.unreadable > 0 ? ' ${countFiles(found.unreadable)} dilewati karena berubah atau tidak bisa dibaca.' : ''}',
              style: text.bodyMedium,
            ),
            if (widget.cacheOnly() && shown.totalGroups > 0) ...[
              const SizedBox(height: 12),
              ModeNotice(onMode: _mode),
            ],
          ],
        ],
      ),
    );
  }
}
