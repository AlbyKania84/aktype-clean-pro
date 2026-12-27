import 'package:material_ui/material_ui.dart';

import '../data/cleaner_repository.dart';
import '../util/format.dart';
import 'bars.dart';
import 'breakdown.dart';
import 'paths_section.dart';
import 'theme.dart';
import 'widgets.dart';

/// Rincian lengkap satu pembersihan, juga untuk hasil terakhir yang tersimpan.
class ResultDetailsScreen extends StatefulWidget {
  const ResultDetailsScreen({
    required this.result,
    required this.onOpenApp,
    super.key,
  });

  final CleanResult result;
  final ValueChanged<String> onOpenApp;

  @override
  State<ResultDetailsScreen> createState() => _ResultDetailsScreenState();
}

class _ResultDetailsScreenState extends State<ResultDetailsScreen> {
  late final _changes = changesOf(widget.result);
  final _open = <Change>{};

  @override
  Widget build(BuildContext context) {
    final largest = _changes.fold(
      0,
      (max, c) => c.largest > max ? c.largest : max,
    );
    final rows = <Widget Function()>[
      _header,
      for (final change in _changes) ...[
        () => ChangeRow(
          change: change,
          largest: largest,
          expanded: change.children.isEmpty ? null : _open.contains(change),
          onTap: change.children.isEmpty
              ? null
              : () => setState(
                  () => _open.contains(change)
                      ? _open.remove(change)
                      : _open.add(change),
                ),
        ),
        if (_open.contains(change))
          for (final child in change.children)
            () => ChangeRow(
              change: child,
              largest: change.children
                  .map((c) => c.largest)
                  .reduce((a, b) => a > b ? a : b),
              child: true,
            ),
        if (_open.contains(change))
          if (change.packageName case final name?)
            () => Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(left: 28),
                child: TextButton(
                  onPressed: () => widget.onOpenApp(name),
                  child: const Text(androidCheckLabel),
                ),
              ),
            ),
      ],
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Rincian hasil')),
      body: ListView.builder(
        padding: const EdgeInsets.only(bottom: 32).aboveNav(context),
        itemCount: rows.length,
        itemBuilder: (context, index) => rows[index](),
      ),
    );
  }

  Widget _header() {
    final text = Theme.of(context).textTheme;
    final result = widget.result;
    final space = result.after.freeBytes - result.before.freeBytes;
    final items = freedByItems(_changes);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Proof(result: result),
          const SizedBox(height: 12),
          _total('Ruang kosong bertambah', formatBytes(space)),
          _total('Jumlah semua baris', formatBytes(items)),
          if (totalsDiffer(items, space)) ...[
            const SizedBox(height: 8),
            Text(differenceNote, style: text.bodyMedium),
          ],
          if (result.cacheError != null) ...[
            const SizedBox(height: 8),
            Notice(text: 'Cache belum dibersihkan: ${result.cacheError}'),
          ],
          const SizedBox(height: 16),
          const BarLegend(),
          if (_changes.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text('Tidak ada rincian.', style: text.bodyMedium),
            ),
        ],
      ),
    );
  }

  Widget _total(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(label, style: Theme.of(context).textTheme.bodyLarge),
        ),
        Text(value, style: Theme.of(context).textTheme.titleMedium),
      ],
    ),
  );
}

const differenceNote =
    'Kedua angka berbeda karena aplikasi lain ikut menulis atau menghapus '
    'data saat pembersihan berjalan.';

/// Bukti yang bisa dicek sendiri: waktu, ruang kosong, dan keluaran perintah.
class Proof extends StatelessWidget {
  const Proof({required this.result, super.key});
  final CleanResult result;

  @override
  Widget build(BuildContext context) {
    final body = Theme.of(context).textTheme.bodyMedium;
    final output = result.commandOutput;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Diukur ${formatMoment(result.finishedAtMs)}. Ruang kosong '
          '${formatMegabytes(result.before.freeBytes)} menjadi '
          '${formatMegabytes(result.after.freeBytes)}.',
          style: body,
        ),
        if (result.path case final path?) ...[
          const SizedBox(height: 4),
          Text(
            result.commandMs == null
                ? 'Lewat ${pathName(path)}.'
                : 'Lewat ${pathName(path)}, perintah hapus cache berjalan '
                      '${formatSeconds(result.commandMs!)}.',
            style: body,
          ),
        ],
        const SizedBox(height: 4),
        Text('Cache akan terisi lagi saat aplikasinya dipakai.', style: body),
        if (output != null)
          ExpansionTile(
            title: const Text('Keluaran asli Android'),
            tilePadding: EdgeInsets.zero,
            shape: const Border(),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText('pm trim-caches 999G\n$output', style: body),
              const SizedBox(height: 6),
              Text(
                'Android bisa menulis gagal di sini karena yang diminta 999 GB, '
                'supaya semua cache yang boleh dihapus ikut terhapus.',
                style: body,
              ),
              const SizedBox(height: 8),
            ],
          ),
      ],
    );
  }
}

class BarLegend extends StatelessWidget {
  const BarLegend({super.key});

  @override
  Widget build(BuildContext context) {
    Widget item(Color color, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 18,
          height: 6,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 8),
        Text(label, style: Theme.of(context).textTheme.bodyMedium),
      ],
    );
    return Wrap(
      spacing: 20,
      runSpacing: 4,
      children: [item(Neon.cyan, 'Dibebaskan'), item(Neon.magenta, 'Tersisa')],
    );
  }
}
