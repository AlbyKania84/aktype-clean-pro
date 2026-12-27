import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../data/cleaner_repository.dart';
import '../../util/format.dart';
import '../bars.dart';
import '../breakdown.dart';
import '../cleaner_view_model.dart';
import '../result_details_screen.dart';
import '../theme.dart';
import '../widgets.dart';

class ResultPanel extends StatelessWidget {
  const ResultPanel({
    required this.model,
    required this.showingAfter,
    required this.replayed,
    required this.onShowAfter,
    required this.onDone,
    required this.onDetails,
    super.key,
  });

  final CleanerViewModel model;
  final bool showingAfter;

  /// Benar setelah pengguna memutar ulang lewat Sebelum/Sesudah.
  final bool replayed;
  final ValueChanged<bool> onShowAfter;
  final VoidCallback onDone;
  final VoidCallback onDetails;

  static const _previewCount = 4;

  @override
  Widget build(BuildContext context) {
    final result = model.result!;
    final body = Theme.of(context).textTheme.bodyMedium;
    final changes = changesOf(result);
    final largest = changes.fold(0, (max, c) => math.max(max, c.largest));
    final byItems = freedByItems(changes);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(top: 4, bottom: 12),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _FreeSpace(
                            label: 'Kosong sebelum',
                            bytes: result.before.freeBytes,
                            color: Neon.magenta,
                            active: !showingAfter,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _FreeSpace(
                            label: 'Kosong sekarang',
                            bytes: result.after.freeBytes,
                            color: Neon.cyan,
                            active: showingAfter,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _toggle(),
                    const SizedBox(height: 12),
                    if (replayed) ...[
                      Text(
                        'Ini putar ulang hasil tadi, bukan pembersihan baru.',
                        style: body?.copyWith(color: Neon.text),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 4),
                    ],
                    for (final line in _summary(result))
                      Text(line, style: body),
                    Proof(result: result),
                    if (changes.isNotEmpty &&
                        totalsDiffer(byItems, model.freedBytes)) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Jumlah per baris ${formatBytes(byItems)}. '
                        '$differenceNote',
                        style: body,
                        textAlign: TextAlign.center,
                      ),
                    ],
                    if (result.cacheError != null) ...[
                      const SizedBox(height: 6),
                      Notice(
                        text: 'Cache belum dibersihkan: ${result.cacheError}',
                      ),
                    ],
                    if (result.failed.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      _FailedList(result.failed),
                    ],
                  ],
                ),
              ),
              if (changes.isNotEmpty) ...[
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 14, 20, 0),
                  child: BarLegend(),
                ),
                for (final change in changes.take(_previewCount))
                  ChangeRow(
                    change: change,
                    largest: largest,
                    showAfter: showingAfter,
                    onTap: onDetails,
                    trailing: const Icon(
                      Icons.chevron_right,
                      color: Neon.textSoft,
                    ),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: TextButton(
                      onPressed: onDetails,
                      child: const Text('Lihat rincian folder'),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: NeonButton(
            label: 'Selesai',
            color: Neon.cyan,
            onPressed: onDone,
          ),
        ),
      ],
    );
  }

  Widget _toggle() => SegmentedButton<bool>(
    showSelectedIcon: false,
    style: SegmentedButton.styleFrom(
      minimumSize: const Size(0, 48),
      foregroundColor: Neon.textSoft,
      selectedForegroundColor: Neon.text,
      selectedBackgroundColor: (showingAfter ? Neon.cyan : Neon.magenta)
          .withValues(alpha: 0.18),
      side: const BorderSide(color: Neon.line),
    ),
    segments: const [
      ButtonSegment(value: false, label: Text('Sebelum')),
      ButtonSegment(value: true, label: Text('Sesudah')),
    ],
    selected: {showingAfter},
    onSelectionChanged: (selection) => onShowAfter(selection.first),
  );

  static List<String> _summary(CleanResult result) {
    final before = result.cacheBefore;
    final after = result.cacheAfter;
    return [
      if (result.apps.isNotEmpty && before != null && after != null)
        'Cache ${formatBytes(before)}, tersisa ${formatBytes(after)}',
      if (result.deletedCount > 0)
        '${result.deletedCount} file atau folder sisa dihapus',
    ];
  }
}

class _FreeSpace extends StatelessWidget {
  const _FreeSpace({
    required this.label,
    required this.bytes,
    required this.color,
    required this.active,
  });

  final String label;
  final int bytes;
  final Color color;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
      decoration: BoxDecoration(
        color: Neon.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: active ? color : Neon.line, width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: text.bodyMedium),
          const SizedBox(height: 2),
          FittedBox(child: Text(formatBytes(bytes), style: text.headlineSmall)),
        ],
      ),
    );
  }
}

class _FailedList extends StatelessWidget {
  const _FailedList(this.items);
  final List<FailedItem> items;

  @override
  Widget build(BuildContext context) {
    return ExpansionTile(
      title: Text('${items.length} tidak terhapus'),
      iconColor: Neon.orange,
      collapsedIconColor: Neon.orange,
      shape: const Border(),
      children: [
        for (final item in items)
          ListTile(
            dense: true,
            title: Text(item.path.split('/').last),
            subtitle: Text(item.reason),
          ),
      ],
    );
  }
}
