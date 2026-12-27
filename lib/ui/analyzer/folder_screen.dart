import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../../util/format.dart';
import '../bars.dart';
import '../theme.dart';
import '../widgets.dart';
import 'category_style.dart';
import 'delete_dialogs.dart';
import 'deletion_model.dart';
import 'deletion_screen.dart';
import 'folder_browser.dart';
import 'shared.dart';

class FolderScreen extends StatefulWidget {
  const FolderScreen({
    required this.browser,
    required this.title,
    required this.onDeleted,
    required this.cacheOnly,
    required this.onMode,
    super.key,
  });

  final FolderBrowser browser;
  final String title;

  /// Menganalisis ulang setelah ada yang terhapus.
  final Future<void> Function() onDeleted;
  final ValueGetter<bool> cacheOnly;
  final Future<void> Function() onMode;

  @override
  State<FolderScreen> createState() => _FolderScreenState();
}

class _FolderScreenState extends State<FolderScreen> {
  late final StreamSubscription<bool> _volumes;
  bool _working = false;
  bool _leaving = false;

  FolderBrowser get _browser => widget.browser;

  @override
  void initState() {
    super.initState();
    _browser.open(_browser.path);
    _volumes = _browser.repository.volumeChanges.listen((_) {
      if (!_working) unawaited(_leaveIfRemoved());
    });
  }

  @override
  void dispose() {
    unawaited(_volumes.cancel());
    super.dispose();
  }

  /// Isi kartu yang sudah dilepas tidak ditampilkan lagi.
  Future<void> _leaveIfRemoved() async {
    final volume = _browser.volume;
    final List<StorageVolumeInfo> now;
    try {
      now = await _browser.repository.volumes();
    } on CleanerException {
      return;
    }
    if (!mounted || now.any((other) => other.root == volume.root)) return;
    // Pelepasan kartu dikabarkan beberapa kali; layar ini hanya ditutup sekali.
    final here = ModalRoute.of(context);
    if (_leaving || _working || here == null || !here.isActive) return;
    _leaving = true;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('${volume.label} dilepas.')));
    Navigator.of(context)
      ..popUntil((route) => route == here)
      ..pop();
  }

  Future<void> _delete() async {
    setState(() => _working = true);
    try {
      final plan = await _browser.plan();
      if (!mounted) return;
      final approved = await confirmDelete(context, plan);
      if (!approved || !mounted) return;
      final model = DeletionModel(plan, _browser.repository.deleteProgress);
      var seen = false;
      final DeleteReport report;
      final Future<void> closed;
      try {
        final running = _browser.delete(plan);
        closed = Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) =>
                DeletionScreen(model: model, onSeen: () => seen = true),
          ),
        );
        report = await running;
        model.finish(report);
      } on CleanerException {
        model.fail();
        rethrow;
      } finally {
        model.close();
      }
      if (!mounted) return;
      if (report.deletedCount + report.trashedCount + report.failed.length >
          0) {
        await widget.onDeleted();
        await _browser.reload();
      }
      await closed;
      if (mounted && !seen) await showDeleteReport(context, report);
    } on CleanerException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Gagal: ${e.message}')));
      }
    } finally {
      if (mounted) {
        setState(() => _working = false);
        unawaited(_leaveIfRemoved());
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _browser,
    builder: (context, _) => PopScope(
      canPop: _browser.atStart && !_working,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_working) _browser.up();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.title),
          actions: [
            PopupMenuButton<ItemOrder>(
              tooltip: 'Urutkan',
              color: Neon.surface,
              icon: const Icon(Icons.sort),
              initialValue: _browser.order,
              onSelected: _browser.setOrder,
              itemBuilder: (_) => const [
                PopupMenuItem(value: ItemOrder.size, child: Text('Terbesar')),
                PopupMenuItem(value: ItemOrder.date, child: Text('Terbaru')),
              ],
            ),
          ],
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!_browser.largestOnly) _trail(),
            if (_browser.volume.readOnly)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: Notice(text: readOnlyText(_browser.volume)),
              ),
            Expanded(
              child: AbsorbPointer(absorbing: _working, child: _list()),
            ),
            if (_browser.selected.isNotEmpty) _selectionBar(),
          ],
        ),
      ),
    ),
  );

  Widget _trail() {
    final trail = _browser.trail;
    return Align(
      alignment: Alignment.centerLeft,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        reverse: true,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            for (final (index, crumb) in trail.indexed) ...[
              if (index > 0)
                const Icon(Icons.chevron_right, size: 18, color: Neon.textSoft),
              TextButton(
                onPressed: index == trail.length - 1 || _working
                    ? null
                    : () => _browser.open(crumb.path),
                style: TextButton.styleFrom(
                  foregroundColor: Neon.cyan,
                  disabledForegroundColor: Neon.text,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                child: Text(crumb.name),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _list() {
    final error = _browser.error;
    if (error != null) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Notice(text: 'Gagal: $error'),
      );
    }
    final items = _browser.items;
    if (items == null) return const Center(child: CircularProgressIndicator());
    if (items.isEmpty) {
      return Center(
        child: Text(
          'Folder ini kosong.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      );
    }
    final largest = _browser.largest;
    final choices = _browser.choices;
    final top = choices.isEmpty ? 0 : 1;
    return ListView.builder(
      key: PageStorageKey(_browser.path),
      padding: const EdgeInsets.only(bottom: 24).aboveNav(context),
      itemCount: items.length + top,
      itemBuilder: (context, index) => index < top
          ? SelectAllRow(
              detail:
                  '${countFiles(choices.fold(0, (n, i) => n + i.fileCount))}, '
                  '${formatBytes(choices.fold(0, (n, i) => n + i.bytes))}',
              all: _browser.allSelected,
              onTap: _browser.toggleAll,
            )
          : _item(items[index - top], largest),
    );
  }

  Widget _item(StorageItem item, int largest) {
    final color = _browser.category?.color ?? Neon.cyan;
    final covered = _browser.coveredByFolder(item);
    void toggle() => _browser.toggle(item);
    return BreakdownRow(
      key: ValueKey(item.path),
      title: item.name,
      detail: _detail(item),
      value: item.readable ? formatBytes(item.bytes) : '–',
      leading: item.selectable
          ? Checkbox(
              value: _browser.isSelected(item),
              onChanged: covered ? null : (_) => toggle(),
              semanticLabel: 'Pilih ${item.name}',
            )
          : SizedBox(
              width: 48,
              child: Icon(
                item.isFolder
                    ? Icons.folder_outlined
                    : Icons.insert_drive_file_outlined,
                color: Neon.textSoft,
              ),
            ),
      bar: NeonBar(value: item.bytes, largest: largest, colors: [color, color]),
      trailing: item.isFolder
          ? const Icon(Icons.chevron_right, color: Neon.textSoft)
          : const SizedBox(),
      onTap: !item.isFolder
          ? (item.selectable ? toggle : null)
          : item.readable
          ? () => _browser.open(item.path)
          : null,
    );
  }

  String _detail(StorageItem item) {
    if (!item.readable) return 'Tidak bisa dibaca';
    if (item.isFolder) return countFiles(item.fileCount);
    final date = formatMoment(item.modifiedMs);
    if (!_browser.largestOnly) return date;
    return '${shortPath(item.path.substring(0, item.path.lastIndexOf('/')))}'
        '\n$date';
  }

  Widget _selectionBar() => SelectionBar(
    files: _browser.selectedFiles,
    bytes: _browser.selectedBytes,
    busyLabel: _working ? 'Memproses…' : null,
    cacheOnly: widget.cacheOnly(),
    onClear: _browser.clearSelection,
    onMode: () async {
      await widget.onMode();
      if (mounted) setState(() {});
    },
    onReview: _delete,
  );
}
