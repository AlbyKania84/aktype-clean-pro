import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/cleaner_repository.dart';
import '../util/format.dart';
import 'analyzer/shared.dart';
import 'bars.dart';
import 'breakdown.dart';
import 'cleaner_view_model.dart';
import 'theme.dart';
import 'widgets.dart';

/// Mengembalikan `true` bila pengguna menyetujui pilihan dan mulai membersihkan.
class DetailsScreen extends StatefulWidget {
  const DetailsScreen({required this.model, this.filesOnly = false, super.key});
  final CleanerViewModel model;

  /// Dibuka dari File sisa: cache tidak ditampilkan dan tidak ikut dihapus.
  final bool filesOnly;

  @override
  State<DetailsScreen> createState() => _DetailsScreenState();
}

class _DetailsScreenState extends State<DetailsScreen> {
  static const _previewCount = 6;
  static const _fileColors = [Neon.violet, Neon.blue];

  bool _showAllApps = false;

  /// Nama paket, kategori, dan path folder yang sedang dibuka.
  final _open = <Object>{};

  CleanerViewModel get model => widget.model;

  void _toggle(Object key) =>
      setState(() => _open.contains(key) ? _open.remove(key) : _open.add(key));

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: model,
      builder: (context, _) {
        final rows = _rows(model.scan);
        return Scaffold(
          appBar: AppBar(
            title: Text(widget.filesOnly ? 'File sisa' : 'Rincian'),
          ),
          body: ListView.builder(
            padding: const EdgeInsets.only(bottom: 24),
            itemCount: rows.length,
            itemBuilder: (context, index) => rows[index](),
          ),
          bottomNavigationBar: _footer(context),
        );
      },
    );
  }

  /// Daftar rata supaya hanya baris yang terlihat yang dibangun.
  List<Widget Function()> _rows(ScanResult? scan) {
    if (scan == null) return [if (!widget.filesOnly) _cacheHeader];
    final apps = _showAllApps ? scan.apps : scan.apps.take(_previewCount);
    final largestApp = scan.apps.isEmpty ? 0 : scan.apps.first.cacheBytes;
    final groups = {
      for (final kind in kindLabels.keys)
        kind: groupByFolder(scan.files.where((file) => file.kind == kind)),
    };
    final totals = groups.map(
      (kind, folders) =>
          MapEntry(kind, folders.fold<int>(0, (sum, f) => sum + f.bytes)),
    );
    final kinds = kindLabels.keys.toList()
      ..sort((a, b) => totals[b]!.compareTo(totals[a]!));
    final largestKind = totals[kinds.first]!;
    return [
      if (!widget.filesOnly) ...[
        _cacheHeader,
        for (final app in apps) ..._appRows(app, largestApp, scan),
        if (scan.apps.length > _previewCount) () => _moreApps(scan.apps.length),
      ],
      if (scan.files.isNotEmpty && !model.cacheOnly) ...[
        if (!widget.filesOnly)
          () => const Divider(color: Neon.line, height: 24),
        () => _selectAll(scan.files),
      ],
      for (final kind in kinds)
        ..._kindRows(kind, groups[kind]!, totals[kind]!, largestKind, scan),
    ];
  }

  /// Cache tidak ikut, karena punya centangnya sendiri.
  Widget _selectAll(List<JunkFile> files) {
    final all = files.every((f) => model.selectedPaths.contains(f.path));
    return SelectAllRow(
      detail:
          '${files.length} file atau folder sisa, '
          '${formatBytes(files.fold(0, (sum, f) => sum + f.bytes))}',
      all: all,
      onTap: () => model.toggleFiles(files, !all),
    );
  }

  Widget _cacheHeader() {
    final scan = model.scan;
    final measured = scan?.cacheMeasured ?? false;
    final stuck = scan?.stuckCacheBytes ?? 0;
    return CheckboxListTile(
      value: model.includeCache,
      onChanged: (value) => model.setIncludeCache(value ?? false),
      controlAffinity: ListTileControlAffinity.leading,
      title: Text(
        'Cache aplikasi',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      subtitle: Text(
        measured
            ? 'Android menghapus cache semua aplikasi sekaligus. '
                  'Akun dan data aplikasi tidak terhapus.'
                  '${stuck >= 1000 * 1000 ? ' ${formatBytes(stuck)} lagi tidak bisa dihapus Android dan tidak dihitung.' : ''}'
            : 'Aktifkan akses penggunaan agar ukurannya terbaca.',
      ),
      secondary: Text(
        measured ? formatBytes(model.cacheBytes) : '–',
        style: Theme.of(context).textTheme.titleMedium,
      ),
    );
  }

  List<Widget Function()> _appRows(AppCache app, int largest, ScanResult scan) {
    final open = _open.contains(app.packageName);
    final inside = math.max(
      app.internalBytes,
      app.folders.fold(0, (max, f) => math.max(max, f.bytes)),
    );
    return [
      () => BreakdownRow(
        title: app.label,
        value: formatBytes(app.cacheBytes),
        bar: NeonBar(value: app.cacheBytes, largest: largest),
        expanded: open,
        onTap: () => _toggle(app.packageName),
      ),
      if (open) ...[
        () => BreakdownRow(
          child: true,
          title: 'Cache internal',
          detail: 'Isinya tidak bisa dibaca tanpa root',
          value: formatBytes(app.internalBytes),
          bar: NeonBar(value: app.internalBytes, largest: inside, height: 4),
        ),
        for (final folder in app.folders)
          () => BreakdownRow(
            child: true,
            title: folderTitle(folder.path),
            detail: '${shortPath(folder.path)}\n${folder.fileCount} file',
            value: formatBytes(folder.bytes),
            bar: NeonBar(value: folder.bytes, largest: inside, height: 4),
          ),
        () => _appNote(app, scan),
      ],
    ];
  }

  Widget _appNote(AppCache app, ScanResult scan) {
    final notes = [
      if (!scan.foldersMeasured)
        'Siapkan jalur pembersih di Izin untuk melihat folder cache eksternal.'
      else if (app.folders.isEmpty)
        'Tidak ada folder cache eksternal.',
      if (app.stuckBytes >= 1000 * 1000)
        '${formatBytes(app.stuckBytes)} di antaranya tidak bisa dihapus Android.',
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(40, 0, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final note in notes)
            Text(note, style: Theme.of(context).textTheme.bodyMedium),
          TextButton(
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            onPressed: () => model.openAppInfo(app.packageName),
            child: const Text(androidCheckLabel),
          ),
        ],
      ),
    );
  }

  Widget _moreApps(int count) => Align(
    alignment: Alignment.centerLeft,
    child: Padding(
      padding: const EdgeInsets.only(left: 8),
      child: TextButton(
        onPressed: () => setState(() => _showAllApps = !_showAllApps),
        child: Text(
          _showAllApps
              ? 'Tampilkan yang terbesar saja'
              : 'Tampilkan semua $count aplikasi',
        ),
      ),
    ),
  );

  List<Widget Function()> _kindRows(
    JunkKind kind,
    List<FolderGroup> folders,
    int total,
    int largest,
    ScanResult scan,
  ) {
    final (title, detail) = kindLabels[kind]!;
    final measured = kind == JunkKind.orphan || kind == JunkKind.orphanMedia
        ? scan.orphansMeasured
        : scan.filesMeasured;
    final alone = standsAlone(kind);
    final countsFolders = kind == JunkKind.emptyFolder;
    final files = [for (final folder in folders) ...folder.files];
    final open = _open.contains(kind);
    return [
      () => const Divider(color: Neon.line, height: 24),
      () => BreakdownRow(
        leading: _check(files),
        title: title,
        detail: !measured
            ? model.orphansWaiting && scan.filesMeasured
                  ? 'Belum terukur, jalur pembersih belum tersambung'
                  : 'Belum terukur, izinnya belum aktif'
            : (files.isEmpty ? 'Tidak ada' : detail),
        value: !measured
            ? '–'
            : countsFolders
            ? '${files.fold(0, (sum, f) => sum + (f.innerCount ?? 1))} folder'
            : formatBytes(total),
        bar: countsFolders
            ? const SizedBox()
            : NeonBar(value: total, largest: largest, colors: _fileColors),
        expanded: files.isEmpty ? null : open,
        onTap: files.isEmpty ? null : () => _toggle(kind),
      ),
      if (open)
        for (final folder in folders) ...[
          () => BreakdownRow(
            child: true,
            leading: _check(folder.files),
            title: shortPath(folder.path),
            detail: alone
                ? innerText(folder.files.single)
                : '${folder.files.length} file',
            value: countsFolders ? '' : formatBytes(folder.bytes),
            bar: countsFolders
                ? const SizedBox()
                : NeonBar(
                    value: folder.bytes,
                    largest: folders.first.bytes,
                    colors: _fileColors,
                    height: 4,
                  ),
            expanded: alone ? null : _open.contains(folder.path),
            onTap: alone ? null : () => _toggle(folder.path),
          ),
          if (!alone && _open.contains(folder.path))
            for (final file in folder.files) () => _fileRow(file),
        ],
    ];
  }

  /// Centang tiga keadaan untuk sekumpulan file.
  Widget _check(List<JunkFile> files) {
    final chosen = files
        .where((file) => model.selectedPaths.contains(file.path))
        .length;
    return Checkbox(
      tristate: true,
      value: files.isEmpty || chosen == 0
          ? false
          : (chosen == files.length ? true : null),
      onChanged: files.isEmpty || model.cacheOnly
          ? null
          : (_) => model.toggleFiles(files, chosen < files.length),
    );
  }

  Widget _fileRow(JunkFile file) => CheckboxListTile(
    dense: true,
    contentPadding: const EdgeInsets.only(left: 56, right: 52),
    value: model.selectedPaths.contains(file.path),
    onChanged: model.cacheOnly
        ? null
        : (value) => model.toggleFiles([file], value ?? false),
    controlAffinity: ListTileControlAffinity.leading,
    title: Text(file.name, maxLines: 2, overflow: TextOverflow.ellipsis),
    subtitle: file.note == null
        ? null
        : Text([?file.title, file.note!].join('\n')),
    secondary: Text(formatBytes(file.bytes)),
  );

  Widget _footer(BuildContext context) {
    final count = model.selectedPaths.length;
    final bytes = model.selectedBytes;
    final media = model.selectedFiles
        .where((file) => file.kind != JunkKind.emptyFolder)
        .fold(0, (sum, file) => sum + (file.innerCount ?? 0));
    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (model.cacheOnly && (model.scan?.files.isNotEmpty ?? false))
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                'Mode Hanya cache: file sisa hanya bisa dilihat.',
                style: Theme.of(context).textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
            ),
          if (media > 0) ...[
            Notice(
              text:
                  'Termasuk $media foto, video, atau audio di folder aplikasi '
                  'yang dicopot.',
            ),
            const SizedBox(height: 12),
          ],
          if (count > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                '$count file atau folder sisa akan dihapus permanen.',
                style: Theme.of(context).textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
            ),
          NeonButton(
            label: widget.filesOnly
                ? (count > 0 ? 'Hapus $count yang dipilih' : 'Hapus')
                : bytes > 0
                ? 'Bersihkan ${formatBytes(bytes)}'
                : 'Bersihkan',
            onPressed: model.hasSelection && !model.scanning
                ? () => Navigator.of(context).pop(true)
                : null,
          ),
        ],
      ),
    );
  }
}
