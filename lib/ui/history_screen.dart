import 'package:material_ui/material_ui.dart';

import '../data/cleaner_repository.dart';
import '../util/format.dart';
import 'apps/restore_button.dart';
import 'analyzer/category_style.dart' show groupDigits, placedPath, spaceText;
import 'cleaner_view_model.dart';
import 'history_text.dart';
import 'paths_section.dart';
import 'theme.dart';
import 'widgets.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({required this.model, super.key});
  final CleanerViewModel model;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  CleanerViewModel get _model => widget.model;

  @override
  void initState() {
    super.initState();
    _model.loadHistory();
  }

  Future<void> _clear() async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Neon.surface,
        title: const Text('Hapus semua catatan?'),
        content: const Text(
          'Hanya catatannya yang hilang dan tidak bisa dikembalikan. File dan '
          'aplikasi di HP ini tidak berubah.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: Neon.magenta),
            child: const Text('Hapus catatan'),
          ),
        ],
      ),
    );
    if (approved != true) return;
    final problem = await _model.clearHistory();
    if (problem != null && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(problem)));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _model,
    builder: (context, _) {
      final text = Theme.of(context).textTheme;
      final history = _model.history;
      final entries = history?.entries ?? const <HistorySummary>[];
      final unreadable = history?.unreadable ?? 0;
      return Scaffold(
        appBar: AppBar(
          title: const Text('Riwayat'),
          actions: [
            if (entries.isNotEmpty || unreadable > 0)
              IconButton(
                tooltip: 'Hapus catatan riwayat',
                onPressed: _clear,
                icon: const Icon(Icons.delete_sweep_outlined),
              ),
          ],
        ),
        body: ListView.builder(
          padding: const EdgeInsets.fromLTRB(20, 4, 16, 32).aboveNav(context),
          itemCount: entries.length + 2,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Semua yang pernah dihapus atau dipulihkan aplikasi ini. Catatannya '
                      'hanya tersimpan di HP ini.',
                      style: text.bodyMedium?.copyWith(color: Neon.text),
                    ),
                    if (unreadable > 0) ...[
                      const SizedBox(height: 12),
                      Notice(
                        text: '$unreadable catatan rusak dan tidak terbaca.',
                      ),
                    ],
                    if (history != null && entries.isEmpty) ...[
                      const SizedBox(height: 24),
                      Text('Belum ada', style: text.titleMedium),
                    ],
                  ],
                ),
              );
            }
            if (index == entries.length + 1) {
              if (history == null) return const SizedBox();
              return Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text(
                  'Dicatat sejak versi 1.5.0. Yang disimpan '
                  '${history.maxEntries} catatan terakhir, masing-masing '
                  'sampai ${groupDigits(history.maxFiles)} file.',
                  style: text.bodyMedium,
                ),
              );
            }
            final entry = entries[index - 1];
            return LinkRow(
              title: entry.title,
              detail: [
                formatMoment(entry.startedMs),
                ...entry.lines,
              ].join('\n'),
              value: entry.shownBytes > 0 ? formatBytes(entry.shownBytes) : '',
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => HistoryEntryScreen(
                    repository: _model.repository,
                    id: entry.id,
                  ),
                ),
              ),
            );
          },
        ),
      );
    },
  );
}

class HistoryEntryScreen extends StatefulWidget {
  const HistoryEntryScreen({
    required this.repository,
    required this.id,
    super.key,
  });

  final CleanerRepository repository;
  final int id;

  @override
  State<HistoryEntryScreen> createState() => _HistoryEntryScreenState();
}

class _HistoryEntryScreenState extends State<HistoryEntryScreen> {
  late final _entry = widget.repository.historyEntry(widget.id);
  bool _showRest = false;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Rincian riwayat')),
    body: FutureBuilder(
      future: _entry,
      builder: (context, found) {
        if (found.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final entry = found.data;
        if (entry == null) {
          return const Padding(
            padding: EdgeInsets.all(20),
            child: Notice(text: 'Catatan ini tidak bisa dibaca.'),
          );
        }
        final rows = _rows(entry);
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 32).aboveNav(context),
          itemCount: rows.length,
          itemBuilder: (context, index) => rows[index](),
        );
      },
    ),
  );

  List<Widget Function()> _rows(HistoryEntry entry) {
    if (entry.summary.aboutApps) return _appRows(entry);
    final apps = [
      for (final app in entry.apps) (app: app, change: appChange(app)),
    ]..sort((a, b) => _freed(b.app).compareTo(_freed(a.app)));
    final shrunk = apps.where((row) => row.change.shrunk);
    final rest = apps.where((row) => !row.change.shrunk).toList();
    return [
      () => _header(entry.summary),
      if (entry.files.isNotEmpty) () => _section('File'),
      for (final file in entry.files)
        () => _row(
          placedPath(file.path, file.volume),
          [
            fileOutcome(file),
            if (file.keptPath case final kept?)
              'Salinan di ${placedPath(kept, file.keptVolume)}',
          ].join('\n'),
          switch (file.outcome) {
            FileOutcome.deleted => Neon.orange,
            FileOutcome.trashed => Neon.cyan,
            _ => Neon.textSoft,
          },
          value: formatBytes(file.bytes),
        ),
      if (entry.omittedFiles > 0)
        () => _section(
          'dan ${groupDigits(entry.omittedFiles)} file lain yang hanya '
          'dihitung jumlahnya',
        ),
      if (shrunk.isNotEmpty) () => _section('Cache yang berkurang'),
      for (final row in shrunk)
        () => _row(row.app.label, row.change.text, Neon.cyan),
      if (rest.isNotEmpty)
        () => Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            onPressed: () => setState(() => _showRest = !_showRest),
            child: Text(
              '${_showRest ? 'Sembunyikan' : 'Tampilkan'} ${rest.length} '
              'aplikasi yang cachenya '
              '${entry.summary.cacheMeasured ? 'tidak berkurang' : 'tidak terukur'}',
            ),
          ),
        ),
      if (_showRest)
        for (final row in rest)
          () => _row(row.app.label, row.change.text, Neon.textSoft),
    ];
  }

  List<Widget Function()> _appRows(HistoryEntry entry) {
    final labels = {for (final app in entry.apps) app.packageName: app.label};
    return [
      () => _header(entry.summary),
      () => _section('Aplikasi'),
      for (final app in entry.files)
        () => _row(
          labels[app.path] ?? app.path,
          '${app.path}\n${appOutcome(app)}',
          switch (app.outcome) {
            FileOutcome.deleted => Neon.orange,
            FileOutcome.restored => Neon.cyan,
            _ => Neon.textSoft,
          },
        ),
      if (entry.summary.source == HistorySource.appsRemoved)
        () => RestoreButton(
          repository: widget.repository,
          packages: {
            for (final app in entry.files)
              if (app.outcome != FileOutcome.failed) app.path,
          },
        ),
    ];
  }

  static int _freed(HistoryApp app) =>
      app.afterBytes == null ? 0 : app.beforeBytes - app.afterBytes!;

  Widget _header(HistorySummary summary) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(summary.title, style: text.headlineSmall),
        const SizedBox(height: 4),
        Text(
          [
            formatMoment(summary.startedMs),
            'Mode ${modeName(summary.mode)}',
            if (summary.path case final path?) 'Lewat ${pathName(path)}',
            for (final space in summary.spaces) spaceText(space),
          ].join('\n'),
          style: text.bodyMedium,
        ),
        const SizedBox(height: 10),
        if (summary.interrupted)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Notice(text: 'Terputus, hasil tidak lengkap'),
          ),
        for (final line in summary.lines.skip(summary.interrupted ? 1 : 0))
          Text(line, style: text.bodyMedium?.copyWith(color: Neon.text)),
        if (summary.cacheError case final error?) ...[
          const SizedBox(height: 8),
          Notice(text: 'Cache belum dibersihkan: $error'),
        ],
      ],
    );
  }

  Widget _section(String title) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 4),
    child: Text(title, style: Theme.of(context).textTheme.titleMedium),
  );

  Widget _row(String title, String detail, Color color, {String? value}) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: text.bodyLarge),
                Text(detail, style: text.bodyMedium?.copyWith(color: color)),
              ],
            ),
          ),
          if (value != null) ...[
            const SizedBox(width: 12),
            Text(value, style: text.titleMedium),
          ],
        ],
      ),
    );
  }
}
