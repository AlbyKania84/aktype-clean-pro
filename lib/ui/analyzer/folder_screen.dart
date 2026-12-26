import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../../util/format.dart';
import '../bars.dart';
import '../theme.dart';
import '../widgets.dart';
import 'category_style.dart';
import 'delete_dialogs.dart';
import 'folder_browser.dart';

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
  bool _working = false;

  FolderBrowser get _browser => widget.browser;

  @override
  void initState() {
    super.initState();
    _browser.open(_browser.path);
  }

  Future<void> _delete() async {
    setState(() => _working = true);
    try {
      final plan = await _browser.plan();
      if (!mounted) return;
      final approved = await confirmDelete(context, plan);
      if (!approved || !mounted) return;
      final report = await _browser.delete(plan);
      if (!mounted) return;
      if (report.deletedCount + report.trashedCount + report.failed.length >
          0) {
        await widget.onDeleted();
        await _browser.reload();
      }
      if (mounted) await showDeleteReport(context, report);
    } on CleanerException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Gagal: ${e.message}')));
      }
    } finally {
      if (mounted) setState(() => _working = false);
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
    return ListView.builder(
      key: PageStorageKey(_browser.path),
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: items.length,
      itemBuilder: (context, index) => _item(items[index], largest),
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
          : const SizedBox(
              width: 48,
              child: Icon(Icons.folder_outlined, color: Neon.textSoft),
            ),
      bar: NeonBar(value: item.bytes, largest: largest, colors: [color, color]),
      trailing: item.isFolder
          ? const Icon(Icons.chevron_right, color: Neon.textSoft)
          : const SizedBox(),
      onTap: !item.isFolder
          ? toggle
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

  Widget _selectionBar() => DecoratedBox(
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
                    '${countFiles(_browser.selectedFiles)} dipilih, '
                    '${formatBytes(_browser.selectedBytes)}',
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                ),
                TextButton(
                  onPressed: _working ? null : _browser.clearSelection,
                  child: const Text('Batal pilih'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            if (widget.cacheOnly()) ...[
              Notice(
                text: 'Mode Hanya cache: file hanya bisa dilihat.',
                action: 'Ubah mode',
                onTap: () async {
                  await widget.onMode();
                  if (mounted) setState(() {});
                },
              ),
              const SizedBox(height: 10),
            ],
            NeonButton(
              label: _working ? 'Memproses…' : 'Tinjau penghapusan',
              onPressed: _working || widget.cacheOnly() ? null : _delete,
            ),
          ],
        ),
      ),
    ),
  );
}
